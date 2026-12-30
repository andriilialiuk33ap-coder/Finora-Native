#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# BEGIN_KEEP_GOING
# One failed check no longer hides those after it: builds 156 and 157 showed one failure each. The run still fails at the end.
: > "$tmp/failed.log"
bash() {
  if ! command bash "$@" 2>&1 | tee "$tmp/check.log"; then
    { echo "FAILED CHECK: $*"; tail -n 25 "$tmp/check.log"; } >> "$tmp/failed.log"
  fi
}
# END_KEEP_GOING
swift test --scratch-path "$tmp/swiftpm"
swiftc -warnings-as-errors -typecheck Finora/BankCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift Finora/FinamiScanCore.swift
swiftc Finora/BankCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift Tests/main.swift -o "$tmp/finami-core-tests"
"$tmp/finami-core-tests"
for test in check-model check-finami check-preview2 check-preview3 check-preview4 check-preview5 check-preview6 check-preview9 check-preview10 check-preview102 check-preview103 check-preview104 check-preview105 check-51 check-52 check-53 check-export-report check-532 check-54 check-privat check-60 check-61 check-611 check-62; do
  echo "=== $test ==="
  bash "Tests/$test.sh"
done
bash Tests/check-report-chart.sh
bash Tests/check-design3-integration.sh
bash Tests/check-build51.sh
bash Tests/check-build52.sh
bash Tests/check-build53.sh
bash Tests/check-build55.sh
bash Tests/check-build56.sh
bash Tests/check-build60-ocr.sh
bash Tests/check-build62-optimization.sh
bash Tests/check-build63-receipts.sh
bash Tests/check-build63-layout.sh
bash Tests/check-account-icons.sh
bash Tests/check-build64-brand-ocr.sh
bash Tests/check-build64-ocr-geometry.sh
bash Tests/check-build67-ocr.sh
bash Tests/check-build92-transaction-ocr.sh
bash Tests/check-build69-review.sh
python3 Tests/check-build64-assets.py
bash Tests/check-load-database.sh
bash Tests/check-storage-recovery.sh
bash Tests/check-stable-safety.sh
bash Tests/check-installment-schedule.sh
bash Tests/check-architecture-progress.sh
bash Tests/check-encryption-macos.sh
# Group syntax checks by target, avoiding a compiler startup per file.
for folder in Finora UITests FinamiWidgets WidgetShared; do
  find "$folder" -name '*.swift' -print0 | xargs -0 -n 48 swiftc -frontend -parse
done
echo 'PASS: Swift syntax (not iOS compilation)'

bash Tests/check-build93-category-hierarchy.sh
bash Tests/check-build96-import.sh

bash Tests/check-build99-wallet-journal.sh

bash Tests/check-build99-statement-match.sh

bash Tests/check-build107-capture.sh
bash Tests/check-capture-concurrency.sh
bash Tests/check-build107-schedule.sh
bash Tests/check-build108-capture.sh
bash Tests/check-build108-assistant.sh
bash Tests/check-build109.sh
bash Tests/check-build111.sh
bash Tests/check-build112.sh
bash Tests/check-build113.sh
bash Tests/check-build114.sh
bash Tests/check-build115.sh
bash Tests/check-build116.sh
bash Tests/check-build117.sh
bash Tests/check-build118.sh
bash Tests/check-build119.sh
bash Tests/check-build120.sh
bash Tests/check-build121.sh
bash Tests/check-build122.sh
bash Tests/check-build124.sh
bash Tests/check-build125.sh
bash Tests/check-build126.sh
bash Tests/check-build127.sh

bash Tests/check-build129.sh

bash Tests/check-build130.sh

bash Tests/check-build131.sh

bash Tests/check-build132.sh

bash Tests/check-build135.sh

bash Tests/check-focus-month.sh

bash Tests/check-import-generic.sh
bash Tests/check-import-statements.sh
bash Tests/check-statement-links.sh
bash Tests/check-statement-subscriptions.sh
bash Tests/check-subscription-link.sh
bash Tests/check-double-payment.sh
bash Tests/check-review3.sh
bash Tests/check-settings-restart.sh
bash Tests/check-rounding-choice.sh
bash Tests/check-sync.sh
bash Tests/check-price-rise.sh
bash Tests/check-card-mark.sh
bash Tests/check-auto-copy.sh
bash Tests/check-bulk.sh
bash Tests/check-contract-editor.sh
bash Tests/check-import-repeats.sh
bash Tests/check-import-tables.sh
bash Tests/check-import-damaged.sh
bash Tests/check-import-sign-repeat.sh
bash Tests/check-import-totals.sh
bash Tests/check-forecast-fixes.sh
bash Tests/check-month-outlook.sh
bash Tests/check-limit-carry.sh
bash Tests/check-planned-reports.sh
bash Tests/check-other-currency-payment.sh
bash Tests/check-reading-fixes.sh
bash Tests/check-scan-review.sh
bash Tests/check-scan-amounts.sh
bash Tests/check-installment-scan.sh
bash Tests/check-inbox-bulk.sh
bash Tests/check-answer-memory.sh
bash Tests/check-statement-answers.sh
bash Tests/check-statement-save.sh
bash Tests/check-statement-shift.sh
bash Tests/check-background-work.sh
bash Tests/check-statement-hints.sh
bash Tests/check-statement-import-path.sh
bash Tests/check-private-fields.sh
bash Tests/check-lock-state.sh
bash Tests/check-readable-colors.sh
bash Tests/check-snapshot-info.sh
bash Tests/check-kyiv-time.sh
bash Tests/check-removed-rows.sh
bash Tests/check-minus-and-draft.sh
bash Tests/check-disk-revision.sh
bash Tests/check-safety-wiring.sh
bash Tests/check-payment-undo.sh
bash Tests/check-inbox-order.sh
bash Tests/check-planned-privacy.sh
bash Tests/check-studio-hidden-blocks.sh
bash Tests/check-home-redesign.sh
bash Tests/check-home-blocks-compat.sh
bash Tests/check-look.sh
bash Tests/check-one-look.sh
bash Tests/check-installment-archive.sh
bash Tests/check-receipt.sh
bash Tests/check-capture-auto.sh
bash Tests/check-silent-capture.sh
bash Tests/check-look-notes.sh
bash Tests/check-look-operations.sh
bash Tests/check-split-operation.sh
bash Tests/check-report-compare.sh
bash Tests/check-keyboard-dismiss.sh

# B1: every UI test is in exactly one of the four CI parts.
python3 Tests/ci-ui-shards.py --check
bash Tests/check-ci-bounded.sh

bash Tests/check-architecture-guards.sh

# BEGIN_RESULT
if [ -s "$tmp/failed.log" ]; then cat "$tmp/failed.log"; exit 1; fi
echo "PASS: every check of the regression run"
