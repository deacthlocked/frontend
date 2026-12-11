#!/usr/bin/env bash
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
