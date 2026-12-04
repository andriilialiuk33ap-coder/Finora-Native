# Finami — B131 original design brief

See FINAMI-B131-IMPLEMENTATION.md for the approved board interpretation, actual implementation and outstanding acceptance checks.

B130 is the functional baseline. Keep Original as a safe compatibility fallback until the eight new designs pass visual and accessibility acceptance. No design migration before acceptance. Do not change financial calculations or data to achieve a visual effect.

## Series 1 — Clarity: quiet, precise personal finance

1. **Ivory Ledger** — warm porcelain, dark ink, subtle bronze; editorial vertical overview with a single capital number, small date header, grouped ledger and compact account rows.
2. **Nordic Slate** — cool white/slate, blue accent; two-column overview with a pinned account selector and clearly separated chronological sections.
3. **Metro Glass** — pale blue/indigo, restrained translucent surfaces; horizontally scrollable account cards, clear monthly activity with one primary chart and payment timeline.
4. **Ink Balance** — near-black and white with a single restrained accent; typography-led dashboard, compact balance hierarchy and single-column action list. No decorative gradients.

## Series 2 — Finance Studio: information-rich, modern

1. **Orbit** — navy and ice blue; central capital overview, cash-flow path and separate incoming/outgoing modules; calendar and forecasts share the same data.
2. **Pulse** — deep plum and coral; daily allowance hero, spending timeline, upcoming payment strip and category breakdown.
3. **Atlas** — dark forest and sage; independent modular grid, savings, accounts, budget and upcoming obligations in separate blocks with adjustable priority.
4. **Prism** — mineral charcoal, cream and amber; split Today/Next overview, a compact payment runway and expandable transaction groups.

Names, palettes and structures are proposals. Do not treat this brief as actual screenshots, a finished design, or user-approved pixel references.

## Shared design contracts

- Use one shared semantic token system for spacing, typography, surface, semantic color, radius and focus state; independent layout compositions use the same validated financial snapshots.
- Cover Home, Accounts, account details, Operations, Inbox, Credits, Subscriptions, recurring and future payments, Cash Flow, Reports, Categories, Import/Reconciliation, Settings, sheets and widgets. Preserve actions, privacy masking, accessibility identifiers, and cancel/save semantics.
- Eight independent compositions (two families of four); preserve light/dark and existing preference compatibility. Explicitly map retired layouts only after the owner accepts replacement policy. Do not silently discard custom icons or settings.
- For each layout, verify iOS 16 deployment compatibility, iPhone 16 Pro plus compact phone, dark/light, standard and accessibility font sizes, long Ukrainian text, large/negative amounts, empty/error/loading states, keyboard, navigation and scroll boundaries. 44pt hit targets; no fixed-width money text that clips.
- Hide aggregate values, derived proportions, chart geometry, ordering and warnings when privacy requires it. Unknown currency values stay unknown, not zero.
- Reuse existing ledger/schedule/identity indexes; profile with synthetic 10k/50k/100k-operation databases before changing storage. Preserve manual confirmation and current import deduplication.
- Capture real simulator screenshots; compare with approved mockups and run all existing UI and financial regressions. No IPA after a failed test. A host syntax check cannot establish pixel correctness.

## B132 UX and performance backlog

Combine duplicated entry points without removing their functions; organize More into finances, planning, bank import and settings. Add clear inbox progress/failed states, recently used categories (separate from accounting), per-statement reconciliation summary, quick account search, safe conflict messages, and app-health diagnostics. Measure launch, list scrolling, imports and JSON writes on device; reduce repeated per-row computations, background large calculations and invalidate caches by actual dependencies. Keep local data and existing security rules. No speculative migration to new storage.
