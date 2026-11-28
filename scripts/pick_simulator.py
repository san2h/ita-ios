#!/usr/bin/env python3
"""Lê `xcrun simctl list devices available -j` da stdin e imprime o UDID
do iPhone mais adequado (runtime iOS mais novo; prefere modelos sem 'Plus'/'Max'/'SE')."""
import json
import re
import sys

data = json.load(sys.stdin)
candidates = []
for runtime, devices in data.get("devices", {}).items():
    match = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not match:
        continue
    version = (int(match.group(1)), int(match.group(2)))
    for device in devices:
        name = device.get("name", "")
        if not name.startswith("iPhone") or not device.get("isAvailable", True):
            continue
        penalty = 1 if re.search(r"Plus|Max|SE|mini|e$", name) else 0
        candidates.append((version, -penalty, name, device["udid"]))

if not candidates:
    sys.exit("Nenhum simulador de iPhone disponível")

candidates.sort(reverse=True)
version, _, name, udid = candidates[0]
print(f"Simulador escolhido: {name} (iOS {version[0]}.{version[1]})", file=sys.stderr)
print(udid)
