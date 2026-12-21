#!/usr/bin/env bash
# Makes 1 hour of pretend measurements so you can test the face before
# the Senses part is ready. Run from the project folder: ./tools/fake_data.sh
mkdir -p data
now=$(date +%s)
awk -v now="$now" 'BEGIN {
  srand(); print "ts,cpu,mem,disk,load,temp"
  for (i = 720; i >= 0; i--)
    printf "%d,%d,%d,63,%.2f,%d\n", now - i * 5, 8 + rand() * 20, 40 + rand() * 5, 0.3 + rand(), 45 + rand() * 5
}' > data/history.csv
echo "OK: stable" > data/prediction.txt
touch data/alerts.log
echo "wrote data/history.csv"
