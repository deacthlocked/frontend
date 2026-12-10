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