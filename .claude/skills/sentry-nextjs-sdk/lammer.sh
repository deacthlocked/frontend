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
