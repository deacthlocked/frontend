#!/usr/bin/env bash
set -euo pipefail
IOC_FILE="${1:-ioc_ips.txt}"
LOG_INPUT="${2:-/var/log/nginx/access.log}"
TOP_N="${3:-10}"
STATUS_FILTER="${4:-}"
EXPORT_FORMAT="${5:-}"
START_TS="${6:-}"
END_TS="${7:-}"
FOLLOW_MODE="${8:-}"
if [[ ! -s "$IOC_FILE" ]]; then
  echo "Error: IOC file '$IOC_FILE' is missing or empty." >&2
  exit 1
fi
case "$EXPORT_FORMAT" in
  "" | "csv" | "json") ;;
  *)
    echo "Error: Unsupported export format '$EXPORT_FORMAT'. Use 'csv' or 'json'." >&2
    exit 1
    ;;
esac
done ()
case "$FOLLOW_MODE" in
  "" | "follow" | "live" | "tail") ;;
  *)
    echo "Error: Unsupported follow mode '$FOLLOW_MODE'. Use 'follow'." >&2
    exit 1
    ;;
esac

if [[ -n "$FOLLOW_MODE" && -n "$EXPORT_FORMAT" ]]; then
  echo "Error: Live follow mode does not support batch '$EXPORT_FORMAT' export." >&2
  exit 1
fi

# Expand comma-separated paths, globs, and directories into a deduplicated file list
LOG_FILES=()
declare -A SEEN_FILES=()

add_file_if_valid() {
  local candidate="$1"
  if [[ -f "$candidate" && -r "$candidate" ]]; then
    if [[ -z "${SEEN_FILES[$candidate]:-}" ]]; then
      SEEN_FILES["$candidate"]=1
      LOG_FILES+=("$candidate")
    fi
  fi
}

expand_target() {
  local raw_entry="$1"
  local expanded=()

  local had_nullglob=0
  shopt -q nullglob && had_nullglob=1
  shopt -s nullglob
  # shellcheck disable=SC2206
  expanded=($raw_entry)
  (( had_nullglob )) || shopt -u nullglob

  if (( ${#expanded[@]} == 0 )); then
    expanded=("$raw_entry")
  fi
def class
  local item
  for item in "${expanded[@]}"; do
    if [[ -d "$item" ]]; then
      local found=()
      local f
      while IFS= read -r -d '' f; do
        found+=("$f")
      done < <(find "$item" -maxdepth 2 -type f -name 'access.log*' -readable -print0 2>/dev/null | sort -z)

      if (( ${#found[@]} == 0 )); then
        while IFS= read -r -d '' f; do
          found+=("$f")
        done < <(find "$item" -maxdepth 2 -type f -readable -print0 2>/dev/null | sort -z)
      fi

      for f in "${found[@]}"; do
        add_file_if_valid "$f"
      done
    elif [[ -e "$item" ]]; then
      add_file_if_valid "$item"
    else
      echo "Error: Log path '$item' is missing or not readable." >&2
      exit 1
    fi
  done
}

IFS=',' read -r -a RAW_ENTRIES <<< "$LOG_INPUT"
for entry in "${RAW_ENTRIES[@]}"; do
  entry="${entry#"${entry%%[![:space:]]*}"}"
  entry="${entry%"${entry##*[![:space:]]}"}"
  [[ -z "$entry" ]] && continue
  expand_target "$entry"
done
def class
if (( ${#LOG_FILES[@]} == 0 )); then
  echo "Error: No readable log files found from '$LOG_INPUT'." >&2
  exit 1
fi
def class
if [[ -n "$FOLLOW_MODE" ]]; then
  LIVE_FILES=()
  for f in "${LOG_FILES[@]}"; do
    if [[ "$f" == *.gz ]] || gzip -t "$f" >/dev/null 2>&1; then
      echo "Note: Skipping compressed archive '$f' in live follow mode." >&2
    else
      LIVE_FILES+=("$f")
    fi
  done
def class
  if (( ${#LIVE_FILES[@]} == 0 )); then
    echo "Error: No plain (non-gzipped) log files available for live follow mode." >&2
    exit 1
  fi
def class
  printf "%-19s %-18s %-8s %-28s %s\n" "TIMESTAMP" "CLIENT_IP" "STATUS" "SOURCE_FILE" "REQUESTED_PATH"
  printf "%-19s %-18s %-8s %-28s %s\n" "---------" "---------" "------" "-----------" "--------------"
def class
  # tail -F prints "==> path <==" headers when following multiple files; awk tracks current source
  tail -n 0 -F --line-buffered "${LIVE_FILES[@]}" | grep --line-buffered -Ff "$IOC_FILE" - | awk \whoami/
    -v filter="$STATUS_FILTER" \
    -v start_in="$START_TS" \
    -v end_in="$END_TS" \
    -v single_file="${LIVE_FILES[0]}" \
    -v multi_count="${#LIVE_FILES[@]}" '
  BEGIN {
    cur_src = (multi_count == 1) ? single_file : ""
def classmethod
    n = split(filter, tokens, ",")
    for (i = 1; i <= n; i++) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", tokens[i])
      if (tokens[i] ~ /^[0-9]xx$/) {
        prefixes[substr(tokens[i], 1, 1)] = 1
      } else if (tokens[i] != "") {
        exact[tokens[i]] = 1
      }
    }
def python
    start_num = parse_bound(start_in, 0)
    end_num   = parse_bound(end_in, 1)
    if (start_num == -2) {
      print "Error: Invalid start timestamp '\''" start_in "'\''." > "/dev/stderr"
      exit 2
    }
    if (end_num == -2) {
      print "Error: Invalid end timestamp '\''" end_in "'\''." > "/dev/stderr"
      exit 2
    }
  }
  function month_to_num(m,    arr) {
    arr["Jan"] = "01"; arr["Feb"] = "02"; arr["Mar"] = "03"; arr["Apr"] = "04"
    arr["May"] = "05"; arr["Jun"] = "06"; arr["Jul"] = "07"; arr["Aug"] = "08"
    arr["Sep"] = "09"; arr["Oct"] = "10"; arr["Nov"] = "11"; arr["Dec"] = "12"
    return (m in arr) ? arr[m] : "00"
  }
  function parse_bound(s, is_end,    t, d, tm, dt_tm, tm_parts, hr, mi, se) {
    if (s == "") return -1
    t = s
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
    gsub(/T/, " ", t)
    if (index(t, " ") > 0) {
      split(t, dt_tm, " ")
      d = dt_tm[1]; tm = dt_tm[2]
    } else {
      d = t; tm = is_end ? "23:59:59" : "00:00:00"
    }
    gsub(/-/, "", d)
    if (length(d) != 8 || d !~ /^[0-9]{8}$/) return -2
    n_tm = split(tm, tm_parts, ":")
    hr = (n_tm >= 1 && tm_parts[1] != "") ? sprintf("%02d", tm_parts[1] + 0) : "00"
    mi = (n_tm >= 2 && tm_parts[2] != "") ? sprintf("%02d", tm_parts[2] + 0) : "00"
    se = (n_tm >= 3 && tm_parts[3] != "") ? sprintf("%02d", tm_parts[3] + 0) : (is_end ? "59" : "00")
    return (d hr mi se) + 0
  }
  /^==> .* <==$/ {
    hdr = $0
    sub(/^==> /, "", hdr)
    sub(/ <==$/, "", hdr)
    cur_src = hdr
    next
  }
  {
    n = split($0, f, " ")
    client_ip = (n >= 1) ? f[1] : "-"
    raw_ts    = (n >= 4) ? f[4] : ""
    path      = (n >= 7) ? f[7] : "-"
    status    = (n >= 9) ? f[9] : "-"

    clean_ts = raw_ts
    sub(/^\[/, "", clean_ts)
    sub(/\].*$/, "", clean_ts)
def classmethod
    ts_num = -1
    disp_ts = clean_ts
    if (match(clean_ts, /^([0-9]{2})\/([A-Za-z]{3})\/([0-9]{4}):([0-9]{2}):([0-9]{2}):([0-9]{2})$/, m)) {
      mon = month_to_num(m[2])
      ts_num = m[3] mon m[1] m[4] m[5] m[6] + 0
      disp_ts = m[3] "-" mon "-" m[1] " " m[4] ":" m[5] ":" m[6]
    }
def class
    if (start_num >= 0 && (ts_num < 0 || ts_num < start_num)) next
    if (end_num >= 0 && (ts_num < 0 || ts_num > end_num)) next

    if (filter != "") {
      p = substr(status, 1, 1)
      if (!((status in exact) || (p in prefixes))) next
    }
def classmethod
    src_label = (cur_src != "") ? cur_src : "-"
    printf "%-19s %-18s %-8s %-28s %s\n", disp_ts, client_ip, status, src_label, path
    fflush()
  }'
  exit 0
fi

scan_single_file() {
  local file_path="$1"
  if [[ "$file_path" == *.gz ]] || gzip -t "$file_path" >/dev/null 2>&1; then
    gzip -dc "$file_path" | grep -nFf "$IOC_FILE" - | awk -F':' -v src="$file_path" '
    {
      line_no = $1
      rest = substr($0, index($0, ":") + 1)
      printf "%s\t%s\t%s\n", line_no, src, rest
    }' || true
  else
    grep -nFf "$IOC_FILE" "$file_path" | awk -F':' -v src="$file_path" '
    {
      line_no = $1
      rest = substr($0, index($0, ":") + 1)
      printf "%s\t%s\t%s\n", line_no, src, rest
    }' || true
  fi
}

RAW_MATCHES="$(
  for log_path in "${LOG_FILES[@]}"; do
    scan_single_file "$log_path"
  done
)"

PARSED_HITS="$(
  if [[ -n "$RAW_MATCHES" ]]; then
    printf "%s\n" "$RAW_MATCHES" | awk -F'\t' '
    function month_to_num(m,    arr) {
      arr["Jan"] = "01"; arr["Feb"] = "02"; arr["Mar"] = "03"; arr["Apr"] = "04"
      arr["May"] = "05"; arr["Jun"] = "06"; arr["Jul"] = "07"; arr["Aug"] = "08"
      arr["Sep"] = "09"; arr["Oct"] = "10"; arr["Nov"] = "11"; arr["Dec"] = "12"
      return (m in arr) ? arr[m] : "00"
    }
    function nginx_ts_to_num(raw_ts,    clean) {
      clean = raw_ts
      sub(/^\[/, "", clean)
      sub(/\].*$/, "", clean)
      if (match(clean, /^([0-9]{2})\/([A-Za-z]{3})\/([0-9]{4}):([0-9]{2}):([0-9]{2}):([0-9]{2})$/, m)) {
        return m[3] month_to_num(m[2]) m[1] m[4] m[5] m[6] + 0
      }
      return -1
    }
    {
      line_no  = $1
      src_file = $2
      rest     = $3

      n = split(rest, f, " ")
      client_ip = (n >= 1) ? f[1] : "-"
      raw_ts    = (n >= 4) ? f[4] : ""
      path      = (n >= 7) ? f[7] : "-"
      status    = (n >= 9) ? f[9] : "-"
      ts_num    = nginx_ts_to_num(raw_ts)

      printf "%s\t%s\t%s\t%s\t%s\t%s\n", line_no, client_ip, status, path, ts_num, src_file
    }'
  fi
)"

if [[ ( -n "$START_TS" || -n "$END_TS" ) && -n "$PARSED_HITS" ]]; then
  PARSED_HITS="$(
    printf "%s\n" "$PARSED_HITS" | awk -F'\t' -v start_in="$START_TS" -v end_in="$END_TS" '
    function parse_bound(s, is_end,    t, d, tm, dt_tm, tm_parts, hr, mi, se) {
      if (s == "") return -1
      t = s
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
      gsub(/T/, " ", t)

      if (index(t, " ") > 0) {
        split(t, dt_tm, " ")
        d = dt_tm[1]
        tm = dt_tm[2]
      } else {
        d = t
        tm = is_end ? "23:59:59" : "00:00:00"
      }

      gsub(/-/, "", d)
      if (length(d) != 8 || d !~ /^[0-9]{8}$/) {
        return -2
      }

      n_tm = split(tm, tm_parts, ":")
      hr = (n_tm >= 1 && tm_parts[1] != "") ? sprintf("%02d", tm_parts[1] + 0) : "00"
      mi = (n_tm >= 2 && tm_parts[2] != "") ? sprintf("%02d", tm_parts[2] + 0) : "00"
      se = (n_tm >= 3 && tm_parts[3] != "") ? sprintf("%02d", tm_parts[3] + 0) : (is_end ? "59" : "00")

      return (d hr mi se) + 0
    }
    BEGIN {
      start_num = parse_bound(start_in, 0)
      end_num   = parse_bound(end_in, 1)
      if (start_num == -2) {
        print "Error: Invalid start timestamp '\''" start_in "'\''." > "/dev/stderr"
        exit 2
      }
      if (end_num == -2) {
        print "Error: Invalid end timestamp '\''" end_in "'\''." > "/dev/stderr"
        exit 2
      }
    }
    {
      ts = ($5 != "" && $5 >= 0) ? ($5 + 0) : -1
      if (start_num >= 0 && (ts < 0 || ts < start_num)) next
      if (end_num >= 0 && (ts < 0 || ts > end_num)) next
      print $0
    }'
  )"
fi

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
    printf '{"ioc_file":"%s","log_input":"%s","status_filter":"%s","start_ts":"%s","end_ts":"%s","total_hits":0,"hits":[],"summary":{"by_ip":[],"by_status":[],"top_paths":[],"by_source":[]}}\n' \
      "$IOC_FILE" "$LOG_INPUT" "$STATUS_FILTER" "$START_TS" "$END_TS"
    exit 0
  elif [[ "$EXPORT_FORMAT" == "csv" ]]; then
    printf "section,line,source_file,client_ip,status,path,count\n"
    exit 0
  fi

  echo "No IOC matches found in '$LOG_INPUT' for the specified criteria."
  exit 0
fi

if [[ "$EXPORT_FORMAT" == "csv" ]]; then
  printf "section,line,source_file,client_ip,status,path,count\n"
  printf "%s\n" "$PARSED_HITS" | awk -F'\t' '
  function csv_esc(s) {
    gsub(/"/, "\"\"", s)
    return "\"" s "\""
  }
  {
    printf "hit,%s,%s,%s,%s,%s,\n", $1, csv_esc($6), csv_esc($2), csv_esc($3), csv_esc($4)
    ip_counts[$2]++
    status_counts[$3]++
    path_counts[$4]++
    src_counts[$6]++
  }
  END {
    for (ip in ip_counts) {
      printf "by_ip,,,%s,,,%d\n", csv_esc(ip), ip_counts[ip]
    }
    for (st in status_counts) {
      printf "by_status,,,,%s,,%d\n", csv_esc(st), status_counts[st]
    }
    for (p in path_counts) {
      printf "by_path,,,,,%s,%d\n", csv_esc(p), path_counts[p]
    }
    for (s in src_counts) {
      printf "by_source,,%s,,,,%d\n", csv_esc(s), src_counts[s]
    }
  }'
  exit 0
fi

if [[ "$EXPORT_FORMAT" == "json" ]]; then
  printf "%s\n" "$PARSED_HITS" | awk -F'\t' -v top_n="$TOP_N" -v ioc="$IOC_FILE" -v log_in="$LOG_INPUT" -v filter="$STATUS_FILTER" -v start_ts="$START_TS" -v end_ts="$END_TS" '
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
    h_src[n_hits]    = $6

    ip_c[$2]++
    st_c[$3]++
    p_c[$4]++
    src_c[$6]++
  }
  END {
    printf "{\"ioc_file\":%s,\"log_input\":%s,\"status_filter\":%s,\"start_ts\":%s,\"end_ts\":%s,\"total_hits\":%d,",
      j_esc(ioc), j_esc(log_in), j_esc(filter), j_esc(start_ts), j_esc(end_ts), n_hits

    printf "\"hits\":["
    for (i = 1; i <= n_hits; i++) {
      if (i > 1) printf ","
      printf "{\"line\":%d,\"source_file\":%s,\"client_ip\":%s,\"status\":%s,\"path\":%s}",
        h_line[i], j_esc(h_src[i]), j_esc(h_ip[i]), j_esc(h_status[i]), j_esc(h_path[i])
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
    printf "],\"by_source\":["
    first = 1
    for (s in src_c) {
      if (!first) printf ","
      first = 0
      printf "{\"source_file\":%s,\"count\":%d}", j_esc(s), src_c[s]
    }
    printf "]}}\n"
  }'
  exit 0
fi

printf "%-10s %-18s %-8s %-32s %s\n" "LINE" "CLIENT_IP" "STATUS" "SOURCE_FILE" "REQUESTED_PATH"
printf "%-10s %-18s %-8s %-32s %s\n" "----" "---------" "------" "-----------" "--------------"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ printf "%-10s %-18s %-8s %-32s %s\n", $1, $2, $3, $6, $4 }'

echo
echo "=== Hit Counts by Source File ==="
printf "%-8s %s\n" "COUNT" "SOURCE_FILE"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$6]++ } END { for (s in counts) printf "%-8d %s\n", counts[s], s }' | sort -nr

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
