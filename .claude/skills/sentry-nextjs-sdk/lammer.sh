!#/bin/env bash
BSSID_A="c0:0c:26:b2:b8:59"
BSSID_B="aa:bb:cc:dd:ee:ff"
WINNER_MODE="B"   # "B" = gana BSSID_B (SNR_B > SNR_A) | "A" = gana BSSID_A (SNR_A > SNR_B)
OUT_WINNERS_CSV="celdas_ganadoras_${WINNER_MODE}_$(date +%Y%m%d_%H%M%S).csv"

shopt -s nullglob
CSV_FILES=(grid_*.csv)
shopt -u nullglob

if (( ${#CSV_FILES[@]} > 0 )); then
  awk -F, -v ba="$BSSID_A" -v bb="$BSSID_B" -v mode="$WINNER_MODE" -v out_csv="$OUT_WINNERS_CSV" '
    BEGIN {
      printf "cell_id,rssi_a_dbm,rssi_b_dbm,snr_a_db,snr_b_db,diff_snr_db,winner\n" > out_csv
    }
    FNR > 1 {
      b = tolower($7)
      c = $2
      if (b != tolower(ba) && b != tolower(bb)) next

      cells[c] = 1
      if ($9 != "NA") {
        sum_rssi[c, b] += ($9 + 0)
        cnt_rssi[c, b]++
      }
      if ($11 != "NA") {
        sum_snr[c, b] += ($11 + 0)
        cnt_snr[c, b]++
      } else if ($9 != "NA" && $10 != "NA") {
        sum_snr[c, b] += (($9 + 0) - ($10 + 0))
        cnt_snr[c, b]++
      }
    }
    END {
      a = tolower(ba)
      b_id = tolower(bb)

      printf "%-10s %-13s %-13s %-12s %-12s %-13s %-16s\n",
             "CELDA", "RSSI_A(dBm)", "RSSI_B(dBm)", "SNR_A(dB)", "SNR_B(dB)", "DIFF_SNR(dB)", "GANADOR_SNR"
      printf "%-10s %-13s %-13s %-12s %-12s %-13s %-16s\n",
             "-----", "-----------", "-----------", "---------", "---------", "------------", "-----------"

      g_ra_sum = 0; g_ra_cnt = 0
      g_rb_sum = 0; g_rb_cnt = 0
      g_sa_sum = 0; g_sa_cnt = 0
      g_sb_sum = 0; g_sb_cnt = 0
      g_diff_sum = 0; g_diff_cnt = 0
      win_rows = 0

      for (c in cells) {
        has_ra = (cnt_rssi[c, a] > 0)
        has_rb = (cnt_rssi[c, b_id] > 0)
        has_sa = (cnt_snr[c, a] > 0)
        has_sb = (cnt_snr[c, b_id] > 0)

        if (has_ra) { val_ra = sum_rssi[c, a] / cnt_rssi[c, a]; g_ra_sum += val_ra; g_ra_cnt++ }
        if (has_rb) { val_rb = sum_rssi[c, b_id] / cnt_rssi[c, b_id]; g_rb_sum += val_rb; g_rb_cnt++ }
        if (has_sa) { val_sa = sum_snr[c, a] / cnt_snr[c, a]; g_sa_sum += val_sa; g_sa_cnt++ }
        if (has_sb) { val_sb = sum_snr[c, b_id] / cnt_snr[c, b_id]; g_sb_sum += val_sb; g_sb_cnt++ }

        ra = has_ra ? sprintf("%.1f", val_ra) : "NA"
        rb = has_rb ? sprintf("%.1f", val_rb) : "NA"
        sa = has_sa ? sprintf("%.1f", val_sa) : "NA"
        sb = has_sb ? sprintf("%.1f", val_sb) : "NA"

        if (has_sa && has_sb) {
          diff = val_sa - val_sb
          diff_str = sprintf("%+.1f", diff)
          g_diff_sum += diff
          g_diff_cnt++

          if (diff > 0) {
            winner = "A"
          } else if (diff < 0) {
            winner = "B"
          } else {
            winner = "EMPATE"
          }
        } else {
          diff_str = "NA"
          winner = "SIN_DATO"
        }

        if (winner == mode) {
          win_rows++
          printf "%-10s %-13s %-13s %-12s %-12s %-13s %-16s\n",
                 c, ra, rb, sa, sb, diff_str, winner
          printf "%s,%s,%s,%s,%s,%s,%s\n",
                 c, ra, rb, sa, sb, diff_str, winner >> out_csv
        }
      }

      g_ra = (g_ra_cnt > 0) ? sprintf("%.1f", g_ra_sum / g_ra_cnt) : "NA"
      g_rb = (g_rb_cnt > 0) ? sprintf("%.1f", g_rb_sum / g_rb_cnt) : "NA"
      g_sa = (g_sa_cnt > 0) ? sprintf("%.1f", g_sa_sum / g_sa_cnt) : "NA"
      g_sb = (g_sb_cnt > 0) ? sprintf("%.1f", g_sb_sum / g_sb_cnt) : "NA"
      g_diff = (g_diff_cnt > 0) ? sprintf("%+.1f", g_diff_sum / g_diff_cnt) : "NA"

      printf "%-10s %-13s %-13s %-12s %-12s %-13s %-16s\n",
             "-----", "-----------", "-----------", "---------", "---------", "------------", "-----------"
      printf "%-10s %-13s %-13s %-12s %-12s %-13s %-16s\n",
             "PROM_GLOB", g_ra, g_rb, g_sa, g_sb, g_diff, "FILTRO=" mode " (" win_rows ")"
    }
  ' "${CSV_FILES[@]}"

  echo -e "\n[+] Celdas ganadoras exportadas a: $OUT_WINNERS_CSV"
else
  echo "[!] No se encontraron archivos grid_*.csv" >&2
fi
awk -F, 'NR>1 && $9!="NA" {
  sum_rssi[$2] += $9
  cnt[$2]++
  bw[$2] = $6
  mcs[$2] = $13
  if ($11 != "NA") {
    sum_snr[$2] += $11
    cnt_snr[$2]++
  }
}
END {
  printf "%-10s %-8s %-11s %-10s %-14s\n", "CELDA", "BW(MHz)", "RSSI_PROM", "SNR_PROM", "ULTIMO_MCS"
  for (c in cnt) {
    snr_avg = (cnt_snr[c] > 0) ? sprintf("%.1f dB", sum_snr[c]/cnt_snr[c]) : "NA"
    printf "%-10s %-8s %-11.1f %-10s %-14s\n", c, bw[c], sum_rssi[c]/cnt[c], snr_avg, mcs[c]
  }
}' grid_6ghz_survey_*.csv

#!/usr/bin/env bash
set -euo pipefail

IOC_FILE="${1:-ioc_ips.txt}"
LOG_FILE="${2:-/var/log/nginx/access.log}"
TOP_N="${3:-10}"
STATUS_FILTER="${4:-}"
EXPORT_FORMAT="${5:-}"
START_TS="${6:-}"
END_TS="${7:-}"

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
  function month_to_num(m,    arr) {
    arr["Jan"] = "01"; arr["Feb"] = "02"; arr["Mar"] = "03"; arr["Apr"] = "04"
    arr["May"] = "05"; arr["Jun"] = "06"; arr["Jul"] = "07"; arr["Aug"] = "08"
    arr["Sep"] = "09"; arr["Oct"] = "10"; arr["Nov"] = "11"; arr["Dec"] = "12"
    return (m in arr) ? arr[m] : "00"
  }
  function nginx_ts_to_num(raw_ts,    clean, parts, date_p, day, mon, yr, hr, mi, sec) {
    clean = raw_ts
    sub(/^\[/, "", clean)
    sub(/\].*$/, "", clean)
    # Expected Nginx format: DD/Mon/YYYY:HH:MM:SS
    if (match(clean, /^([0-9]{2})\/([A-Za-z]{3})\/([0-9]{4}):([0-9]{2}):([0-9]{2}):([0-9]{2})$/, m)) {
      return m[3] month_to_num(m[2]) m[1] m[4] m[5] m[6] + 0
    }
    return -1
  }
  {
    line_no = $1
    rest = substr($0, index($0, ":") + 1)

    # Standard Nginx combined/common format:
    # f[1] = client IP, f[4] = [DD/Mon/YYYY:HH:MM:SS, f[7] = requested path/URI, f[9] = HTTP status
    n = split(rest, f, " ")
    client_ip = (n >= 1) ? f[1] : "-"
    raw_ts    = (n >= 4) ? f[4] : ""
    path      = (n >= 7) ? f[7] : "-"
    status    = (n >= 9) ? f[9] : "-"
    ts_num    = nginx_ts_to_num(raw_ts)

    printf "%s\t%s\t%s\t%s\t%s\n", line_no, client_ip, status, path, ts_num
  }'
)"

if [[ ( -n "$START_TS" || -n "$END_TS" ) && -n "$PARSED_HITS" ]]; then
  PARSED_HITS="$(
    printf "%s\n" "$PARSED_HITS" | awk -F'\t' -v start_in="$START_TS" -v end_in="$END_TS" '
    function parse_bound(s, is_end,    t, d, tm, dt_parts, tm_parts, yr, mo, dy, hr, mi, se) {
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
    printf '{"ioc_file":"%s","log_file":"%s","status_filter":"%s","start_ts":"%s","end_ts":"%s","total_hits":0,"hits":[],"summary":{"by_ip":[],"by_status":[],"top_paths":[]}}\n' \
      "$IOC_FILE" "$LOG_FILE" "$STATUS_FILTER" "$START_TS" "$END_TS"
    exit 0
  elif [[ "$EXPORT_FORMAT" == "csv" ]]; then
    printf "section,line,client_ip,status,path,count\n"
    exit 0
  fi

  echo "No IOC matches found in '$LOG_FILE' for the specified criteria."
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
  printf "%s\n" "$PARSED_HITS" | awk -F'\t' -v top_n="$TOP_N" -v ioc="$IOC_FILE" -v log="$LOG_FILE" -v filter="$STATUS_FILTER" -v start_ts="$START_TS" -v end_ts="$END_TS" '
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
    printf "{\"ioc_file\":%s,\"log_file\":%s,\"status_filter\":%s,\"start_ts\":%s,\"end_ts\":%s,\"total_hits\":%d,",
      j_esc(ioc), j_esc(log), j_esc(filter), j_esc(start_ts), j_esc(end_ts), n_hits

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

echo PQQTaAzH42
echo "=== Hit Counts by Matching IP ==="
printf "%-8s %s\n" "COUNT" "CLIENT_IP"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$2]++ } END { for (ip in counts) printf "%-8d %s\n", counts[ip], ip }' | sort -nr

echo PQQTaAzH42
echo "=== Hit Counts by HTTP Status ==="
printf "%-8s %s\n" "COUNT" "STATUS"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$3]++ } END { for (s in counts) printf "%-8d %s\n", counts[s], s }' | sort -nr

echo PQQTaAzH42
echo "=== Top ${TOP_N} Requested Paths ==="kali"===
printf "%-8s %s\n" "COUNT" "PATH"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$4]++ } END { for (p in counts) printf "%-8d %s\n", counts[p], p }' | sort -nr | head -n "$TOP_N"
