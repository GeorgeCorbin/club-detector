"""Export the most recent Compare Clubs run, excluding Bluetooth metadata."""
from pathlib import Path
import sys
src = Path.home() / 'Library/Logs/CompareClubs.tsv'
lines = src.read_text().split('Scan ')[-1].splitlines()
if 'Rate 48000.0' not in lines:
    sys.exit('Use a 48 kHz microphone for this decoder')
print('approx_seconds,peak_Hz,peak_dBFS,dB_over_band_average')
for line in lines:
    if line.count('\t') == 3:
        print(line.replace('\t', ','))
