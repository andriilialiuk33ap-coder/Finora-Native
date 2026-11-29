#!/usr/bin/env python3
"""Print the UDID of an available iPhone on the newest installed iOS runtime."""
import json
import re
import sys

with open(sys.argv[1], encoding='utf-8') as source:
    devices = json.load(source)['devices']
runtimes = sorted(
    (key for key in devices if '.iOS-' in key),
    key=lambda key: tuple(map(int, re.findall(r'\d+', key.split('.iOS-')[-1]))),
    reverse=True,
)
for runtime in runtimes:
    for device in devices[runtime]:
        if device.get('isAvailable') and device['name'].startswith('iPhone'):
            print(device['udid'])
            sys.exit(0)
sys.exit('No available iPhone simulator in selected Xcode')
