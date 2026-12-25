#!/usr/bin/env bash
# Review 25.12, No. 4 and 8: a confirmed action that rewrites many records, a copy, encryption and a PDF never hold the screen.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
from pathlib import Path
import re
def text(name): return Path('Finora/' + name + '.swift').read_text(encoding='utf-8')
def part(name, start, end): return text(name).split(start, 1)[1].split(end, 1)[0]
heavy = {
    'the categories of receipts': part('FinamiCategoryBatchViews', 'private func save(', 'struct FinamiCategoryBatch'),
    'the quality of data': part('FinamiAuditView', 'private func applyIncome()', 'private func historicalRow') if 'private func historicalRow' in text('FinamiAuditView').split('private func applyIncome()', 1)[1] else text('FinamiAuditView').split('private func applyIncome()', 1)[1].split('struct ', 1)[0],
    'refunds': text('FinamiRefundReview'),
    'the correction of kinds': text('CreditCorrection'),
}
for name, body in heavy.items():
    assert 'startSaving(' in body and not re.search(r's\.change *[({]', body), name + ' is saved on the main thread'
rules = text('FinamiAuditView').split('private func apply() {', 1)[1]
assert rules.count('s.startSaving(') >= 2 and not re.search(r's\.change *[({]', rules.split('    var body', 1)[0]), 'rules are applied on the main thread'
store = text('FinamiStore')
restore = store.split('private func restoreDatabase(', 1)[1].split('nonisolated private static func restorable(', 1)[0]
assert 'Task.detached' in restore and 'commitReserved(' in restore and 'JSONDecoder' not in restore.split('Task.detached')[0]
secure = part('FinamiSmart', 'struct FinamiSecureBackupView: View {', '\n}\n')
for call in ('FinamiBackupCrypto.seal(', 'FinamiBackupCrypto.open('):
    assert 'Task.detached' in secure.split(call)[0][-420:], call + ' holds the screen'
assert '.disabled(busy)' in secure
assert 'Task.detached' in text('FinamiRecoveryView').split('FinamiBackupCrypto.open(')[0][-700:]
export = text('FinamiExportView')
assert '@MainActor private func finamiPDF' not in export and 'finamiPDF(prepared)' in export.split('Task.detached', 1)[1]
print('PASS: heavy work leaves the screen free (source check)')
PY
