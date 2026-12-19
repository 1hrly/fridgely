"""Sync the offline Figma plugin's values from the app's layout table."""
import json
from pathlib import Path
import re
import sys

here = Path(__file__).resolve().parent
source = here.parents[1] / 'ios/Fridgely/Views/DesignTokens.swift'
values = dict(re.findall(r'static let (\w+): CGFloat = (\d+)$', source.read_text(), re.M))
plugin = here / 'layout.js'
_, body = plugin.read_text().split('\n', 1)
required = set(re.findall(r'vars\.(\w+)', body))
if required - values.keys():
    sys.exit(f'Missing layout tokens {required - values.keys()}')
header = 'const tokens = ' + json.dumps({k: int(v) for k, v in values.items()}) + ';'
updated = header + '\n' + body
if '--check' in sys.argv:
    if updated != plugin.read_text():
        sys.exit('Run python3 artwork/figma/sync.py to refresh layout.js')
else:
    plugin.write_text(updated)
