#!/usr/bin/env bash
set -u
BIN="/bin/ss"
INTERP=""
if [ -x "$BIN" ] && command -v readelf >/dev/null 2>&1; then
  INTERP=$(readelf -l "$BIN" 2>/dev/null | awk -F'[][]' '/Requesting program interpreter/ {print $2; exit}')
fi
echo "[*] Binario objetivo: $BIN"
[ -n "$INTERP" ] && echo "[*] Intérprete ELF: $INTERP"
if [ -x "$BIN" ] && { [ -z "$INTERP" ] || [ -e "$INTERP" ]; }; then
  "$BIN" -w -a 2>/dev/null || true
else
  echo "[!] No ejecutable o falta el intérprete ($INTERP); leyendo /proc/net/*:"
  cat /proc/net/tcp /proc/net/tcp6 2>/dev/null || true
  cat /proc/net/udp /proc/net/udp6 2>/dev/null || true
  cat /proc/net/raw /proc/net/raw6 2>/dev/null || true
fi
chmod +x extract_ioc_hits.sh
./extract_ioc_hits.sh ioc_ips.txt /var/log/nginx/access.log 10 404
./extract_ioc_hits.sh ioc_ips.txt /var/log/nginx/access.log 10 5xx
 (e.g., 403, 404, or any 5xx)
./extract_ioc_hits.sh ioc_ips.txt /var/log/nginx/access.log 15 403,404,5xx
set -euo pipefail
IOC_FILE="${1:-ioc_ips.txt}"
LOG_FILE="${2:-/var/log/nginx/access.log}"
TOP_N="${3:-10}"
STATUS_FILTER="${4:-}"
EXPORT_FORMAT="${5:-}"
if [[ ! -s "$IOC_FILE" ]]; then
  echo "Error: IOC file '$IOC_FILE' is missing or empty." >&2
  exit 1
fi
if [[ ! -r "$LOG_FILE" ]]; then
  echo "Error: Log file '$LOG_FILE' is missing or not readable." >&2
  exit 1
fi
case "$EXPORT_FORMAT" in
  "" | "csv" | "json") ;;
  *)
    echo "Error: Unsupported export format '$EXPORT_FORMAT'. Use 'csv' or 'json'." >&2
    exit 1
    ;;
esac
PARSED_HITS="$(
  grep -nFf "$IOC_FILE" "$LOG_FILE" | awk -F':' '
  {
    line_no = $1
    rest = substr($0, index($0, ":") + 1)
    # Standard Nginx combined/common format:
    # f[1] = client IP, f[7] = requested path/URI, f[9] = HTTP status
    n = split(rest, f, " ")
    client_ip = (n >= 1) ? f[1] : "-"
    path      = (n >= 7) ? f[7] : "-"
    status    = (n >= 9) ? f[9] : "-"

    printf "%s\t%s\t%s\t%s\n", line_no, client_ip, status, path
  }'
)"
if [[ -n "$STATUS_FILTER" && -n "$PARSED_HITS" ]]; then
  PARSED_HITS="$(
    printf "%s\n" "$PARSED_HITS" | awk -F'\t' -v filter="$STATUS_FILTER" '
    BEGIN {
      n = split(filter, tokens, ",")
      for (i = 1; i <= n; i++) {
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", tokens[i])
        if (tokens[i] ~ /^[0-9]xx$/) {
          prefixes[substr(tokens[i], 1, 1)] = 1
        } else if (tokens[i] != "") {
          exact[tokens[i]] = 1
        }
      }
    }
    {
      st = $3
      p = substr(st, 1, 1)
      if ((st in exact) || (p in prefixes)) {
        print $0
      }
    }'
  )"
fi
if [[ -z "$PARSED_HITS" ]]; then
  if [[ "$EXPORT_FORMAT" == "json" ]]; then
    printf '{"ioc_file":"%s","log_file":"%s","status_filter":"%s","total_hits":0,"hits":[],"summary":{"by_ip":[],"by_status":[],"top_paths":[]}}\n' \
      "$IOC_FILE" "$LOG_FILE" "$STATUS_FILTER"
    exit 0
  elif [[ "$EXPORT_FORMAT" == "csv" ]]; then
    printf "section,key1,key2,count\n"
    exit 0
  fi

  if [[ -n "$STATUS_FILTER" ]]; then
    echo "No IOC matches found in '$LOG_FILE' matching status filter '$STATUS_FILTER'."
  else
    echo "No IOC matches found in '$LOG_FILE'."
  fi
  exit 0
fi
if [[ "$EXPORT_FORMAT" == "csv" ]]; then
  printf "section,line,client_ip,status,path,count\n"
  printf "%s\n" "$PARSED_HITS" | awk -F'\t' '
  function csv_esc(s) {
    gsub(/"/, "\"\"", s)
    return "\"" s "\""
  }
  {
    printf "hit,%s,%s,%s,%s,\n", $1, csv_esc($2), csv_esc($3), csv_esc($4)
    ip_counts[$2]++
    status_counts[$3]++
    path_counts[$4]++
  }
  END {
    for (ip in ip_counts) {
      printf "by_ip,,%s,,,%d\n", csv_esc(ip), ip_counts[ip]
    }
    for (st in status_counts) {
      printf "by_status,,,%s,,%d\n", csv_esc(st), status_counts[st]
    }
    for (p in path_counts) {
      printf "by_path,,,,%s,%d\n", csv_esc(p), path_counts[p]
    }
  }'
  exit 0
fi
if [[ "$EXPORT_FORMAT" == "json" ]]; then
  printf "%s\n" "$PARSED_HITS" | awk -F'\t' -v top_n="$TOP_N" -v ioc="$IOC_FILE" -v log="$LOG_FILE" -v filter="$STATUS_FILTER" '
  function j_esc(s,    out) {
    out = s
    gsub(/\\/, "\\\\", out)
    gsub(/"/, "\\\"", out)
    gsub(/\r/, "\\r", out)
    gsub(/\n/, "\\n", out)
    gsub(/\t/, "\\t", out)
    return "\"" out "\""
  }
  {
    n_hits++
    h_line[n_hits]   = $1 + 0
    h_ip[n_hits]     = $2
    h_status[n_hits] = $3
    h_path[n_hits]   = $4
    ip_c[$2]++
    st_c[$3]++
    p_c[$4]++
  }
  END {
    printf "{\"ioc_file\":%s,\"log_file\":%s,\"status_filter\":%s,\"total_hits\":%d,",
      j_esc(ioc), j_esc(log), j_esc(filter), n_hits
    printf "\"hits\":["
    for (i = 1; i <= n_hits; i++) {
      if (i > 1) printf ","
      printf "{\"line\":%d,\"client_ip\":%s,\"status\":%s,\"path\":%s}",
        h_line[i], j_esc(h_ip[i]), j_esc(h_status[i]), j_esc(h_path[i])
    }
    printf "],\"summary\":{"

    printf "\"by_ip\":["
    first = 1
    for (ip in ip_c) {
      if (!first) printf ","
      first = 0
      printf "{\"client_ip\":%s,\"count\":%d}", j_esc(ip), ip_c[ip]
    }
    printf "],\"by_status\":["
    first = 1
    for (st in st_c) {
      if (!first) printf ","
      first = 0
      printf "{\"status\":%s,\"count\":%d}", j_esc(st), st_c[st]
    }
    printf "],\"top_paths\":["
    # Sort top paths descending in awk using simple selection over keys
    n_paths = 0
    for (p in p_c) {
      n_paths++
      p_keys[n_paths] = p
      p_vals[n_paths] = p_c[p]
    }
    for (i = 1; i <= n_paths; i++) {
      for (j = i + 1; j <= n_paths; j++) {
        if (p_vals[j] > p_vals[i]) {
          tmp_v = p_vals[i]; p_vals[i] = p_vals[j]; p_vals[j] = tmp_v
          tmp_k = p_keys[i]; p_keys[i] = p_keys[j]; p_keys[j] = tmp_k
        }
      }
    }
    limit = (n_paths < top_n + 0) ? n_paths : (top_n + 0)
    for (i = 1; i <= limit; i++) {
      if (i > 1) printf ","
      printf "{\"path\":%s,\"count\":%d}", j_esc(p_keys[i]), p_vals[i]
    }
    printf "]}}\n"
  }'
  exit 0
fi
printf "%-10s %-18s %-8s %s\n" "LINE" "CLIENT_IP" "STATUS" "REQUESTED_PATH"
printf "%-10s %-18s %-8s %s\n" "----" "---------" "------" "--------------"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ printf "%-10s %-18s %-8s %s\n", $1, $2, $3, $4 }'
echo
echo "=== Hit Counts by Matching IP ==="
printf "%-8s %s\n" "COUNT" "CLIENT_IP"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$2]++ } END { for (ip in counts) printf "%-8d %s\n", counts[ip], ip }' | sort -nr
echo
echo "=== Hit Counts by HTTP Status ==="
printf "%-8s %s\n" "COUNT" "STATUS"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$3]++ } END { for (s in counts) printf "%-8d %s\n", counts[s], s }' | sort -nr
echo
echo "=== Top ${TOP_N} Requested Paths ==="
printf "%-8s %s\n" "COUNT" "PATH"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$4]++ } END { for (p in counts) printf "%-8d %s\n", counts[p], p }' | sort -nr | head -n "$TOP_N"