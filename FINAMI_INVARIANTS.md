# Finami financial and storage invariants

## Financial model
- Store monetary values as Int64 minor units; use Decimal for conversion. Keep original and native currencies distinct from report amounts.
- Preserve operation IDs, valid source/destination accounts, distinct transfer endpoints, grouped transfer legs and exact native sums. A transfer must not become income or expense.
- Refund/compensation must remain linked to a valid purchase and cannot exceed original native amount. Linked payment debits cannot be silently removed or altered.
- Confirmed installment schedules must sum to remaining principal. Legacy UAH obligations must not be reinterpreted as another currency.
- Do not relax FinamiDatabaseSafety or payment/group/refund protection for speed without equivalent tested invariants.

## Persistence
- Until startup completes and validates, normal edits are prohibited. Recover invalid databases by preserving original bytes before replacement.
- Immutable candidate preparation may run off MainActor; check live revision before committing. Once reserved, persist atomically before publishing matching state.
- The current architecture has one Store writing Finora.json; capture intents write individual inbox files and widgets use a separate snapshot. Do not introduce another ledger writer without a coordinated transaction protocol.
- Backups must include every referenced attachment; failed writes must not replace valid data with an empty or partial file.

## Privacy
- Global mask, account mask (both ends of transfers), hidden subscription-linked operation mask must be respected. Aggregates may reveal hidden values by subtraction or ranking; keep conservative masking until scoped rules are verified.
- If appearance sidecar is unreadable, mask amounts until explicitly reviewed. A portable backup intentionally contains complete data and is not a masked export.
