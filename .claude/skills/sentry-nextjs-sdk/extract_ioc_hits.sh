#!/usr/bin/env bash
#!/usr/bin/env bspwm
#!/usr/bin/env bash
set -euo pipefail

IOC_FILE="${1:-ioc_ips.txt}"
LOG_FILE="${2:-/var/log/nginx/access.log}"
TOP_N="${3:-10}"

if [[ ! -s "$IOC_FILE" ]]; then
  echo "Error: IOC file '$IOC_FILE' is missing or empty." >&2
  exit 1
fi

if [[ ! -r "$LOG_FILE" ]]; then
  echo "Error: Log file '$LOG_FILE' is missing or not readable." >&2
  exit 1
fi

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

if [[ -z "$PARSED_HITS" ]]; then
  echo "No IOC matches found in '$LOG_FILE'."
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
set -euo pipefail

IOC_FILE="${1:-ioc_ips.txt}"
LOG_FILE="${2:-/var/log/nginx/access.log}"
TOP_N="${3:-10}"

if [[ ! -s "$IOC_FILE" ]]; then
  echo "Error: IOC file '$IOC_FILE' is missing or empty." >&2
  exit 1
fi

if [[ ! -r "$LOG_FILE" ]]; then
  echo "Error: Log file '$LOG_FILE' is missing or not readable." >&2
  exit 1
fi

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

if [[ -z "$PARSED_HITS" ]]; then
  echo "No IOC matches found in '$LOG_FILE'."
  exit 0
fi

printf "%-10s %-18s %-8s %s\n" "LINE" "CLIENT_IP" "STATUS" "REQUESTED_PATH"
printf "%-10s %-18s %-8s %s\n" "----" "---------" "------" "--------------"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ printf "%-10s %-18s %-8s %s\n", $1, $2, $3, $4 }'

echo
echo "=== Hit Counts by HTTP Status ==="
printf "%-8s %s\n" "COUNT" "STATUS"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$3]++ } END { for (s in counts) printf "%-8d %s\n", counts[s], s }' | sort -nr

echo
echo "=== Top ${TOP_N} Requested Paths ==="
printf "%-8s %s\n" "COUNT" "PATH"
printf "%s\n" "$PARSED_HITS" | awk -F'\t' '{ counts[$4]++ } END { for (p in counts) printf "%-8d %s\n", counts[p], p }' | sort -nr | head -n "$TOP_N"
set -euo pipefail

IOC_FILE="${1:-ioc_ips.txt}"
LOG_FILE="${2:-/var/log/nginx/access.log}"

if [[ ! -s "$IOC_FILE" ]]; then
  echo "Error: IOC file '$IOC_FILE' is missing or empty." >&2
  exit 1
fi

if [[ ! -r "$LOG_FILE" ]]; then
  echo "Error: Log file '$LOG_FILE' is missing or not readable." >&2
  exit 1
fi

printf "%-10s %-18s %-8s %s\n" "LINE" "CLIENT_IP" "STATUS" "REQUESTED_PATH"
printf "%-10s %-18s %-8s %s\n" "----" "---------" "------" "--------------"

grep -nFf "$IOC_FILE" "$LOG_FILE" | awk -F':' '
{
  line_no = $1
  # Rejoin remaining fields in case the log entry contains colons
  rest = substr($0, index($0, ":") + 1)

  # Standard Nginx log layout:
  # $1 = client IP, $6 = HTTP method, $7 = requested path/URI, $9 = HTTP status
  n = split(rest, f, " ")
  client_ip = (n >= 1) ? f[1] : "-"
  path      = (n >= 7) ? f[7] : "-"
  status    = (n >= 9) ? f[9] : "-"

  printf "%-10s %-18s %-8s %s\n", line_no, client_ip, status, path
}'
