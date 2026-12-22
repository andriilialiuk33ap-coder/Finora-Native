#!/usr/bin/env bash
# 2026-12-22, owner's note 1: an automation that records a payment shows no window. Only the connection check, which the
# person starts by hand, answers with one.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import re
from pathlib import Path
source = Path('Finora/AutomationIntents.swift').read_text(encoding='utf-8')
intents = re.split(r'(?m)^struct ', source)[1:]
bodies = {part.split(':')[0].strip(): part for part in intents if ': AppIntent' in part.split('{')[0]}
silent = ['CaptureWalletIntent', 'CaptureWalletTextIntent', 'CaptureWalletAliasIntent', 'CaptureMessageIntent', 'CaptureBankNotificationIntent']
for name in silent:
    assert name in bodies, 'missing ' + name
    assert 'dialog' not in bodies[name].replace('// No dialog', '').lower(), name + ' shows a window over the Apple Pay notification'
    assert 'return .result()' in bodies[name], name + ' does not finish quietly'
    print('PASS: ' + name + ' records without a window')
assert 'ProvidesDialog' in bodies['FinamiShortcutCheckIntent'], 'the check started by hand must answer'
print('PASS: the connection check still answers')
assert 'if !complete { finamiAskForWalletAmount() }' in source, 'a payment without a sum must still ask for it'
print('PASS: a payment without a sum still sends its notification')
PY
