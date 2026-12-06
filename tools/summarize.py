#!/usr/bin/env python3
"""Summarize km6_charge CSV dumps: power per mode, temperature, SoC drift.

Usage: python tools/summarize.py <dir-with-csv>
Skips the first 20 s of each file (settling) and reports mean/median.
"""
import csv
import glob
import os
import statistics
import sys


def stats(name, rows):
    if not rows:
        return
    ibat = [int(r[3]) / 1e6 for r in rows]
    vbat = [int(r[4]) / 1e6 for r in rows]
    temp = [int(r[5]) / 10 for r in rows]
    soc = [int(r[7]) for r in rows]
    tgt = {}
    for r in rows:
        tgt[r[1]] = tgt.get(r[1], 0) + 1
    power = [i * v for i, v in zip(ibat, vbat)]
    print(
        f"{name:<22} n={len(rows):<3} "
        f"I={statistics.mean(ibat):5.2f}A (med {statistics.median(ibat):5.2f}) "
        f"V={statistics.mean(vbat):5.3f}V "
        f"P={statistics.mean(power):5.2f}W "
        f"T={statistics.mean(temp):4.1f}C (max {max(temp):4.1f}) "
        f"SoC {soc[0]}->{soc[-1]} "
        f"node={tgt}"
    )


d = sys.argv[1] if len(sys.argv) > 1 else "."
for path in sorted(glob.glob(os.path.join(d, "*.csv"))):
    with open(path, newline="") as f:
        rows = [r for r in csv.reader(f) if len(r) >= 10 and r[0].isdigit()]
    if not rows:
        continue
    t0 = int(rows[0][0])
    settled = [r for r in rows if int(r[0]) - t0 >= 20000]
    stats(os.path.basename(path)[:-4], settled or rows)
