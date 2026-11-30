## Build 106 design integration

Five additional Original variants are now available in the native SwiftUI paths, including Sapphire Blue and Obsidian Black. Dark Classic remains a legacy option. Main/Pro routes and existing three concept themes are retained. The new shortcut grid, quick action sheet, accounts rows and shared surfaces are implemented. Remaining work: actual XCUITest/device captures and comparison against approved boards; individual screen-level parity (including report layouts, richer account cards, subscriptions, calendar, editor and widget geometry), accessibility and performance profiling. Do not mark full visual redesign complete until these pass. Financial and storage backlog is unchanged.

# Build 105 — Identity & Storage Safety

- Use a native-currency/amount/direction review index for captured payments, including transfer destination legs and actual grouped bank-leg timestamps. Reuse it for a batch, insert accepted operations before the next candidate, and avoid building it when the queue is idle. Similarity remains a review signal, never automatic deletion or merger.
- Match registered additional card masks, require unique scoped matches, and reject shared-mask ambiguity even when a default account is present. Existing wallet alias bindings and explicit manual review remain available.
- Serialize cooperating ledger and appearance writes with a nonblocking advisory lock on a stable side file. Compare persisted appearance generation before healthy commits; preserve newer ledger bytes on stale/busy writes. Startup photo migration also takes the lock and checks generation and attachment payload. Recovery and legacy nil-generation cases retain limitations; appearance writers sharing the same generation are not yet conflict-merged. The generation check parses the ledger JSON and adds I/O, so large-device performance still needs measurement.
- Use checked calendar period construction; do not present a zero-valued financial report for an invalid date. Compute subscription monthly/annual estimates in Decimal, rounding once after aggregation, and return unavailable instead of clamping invalid input. Preserve separate currencies and privacy masks.
- Add shared account selection to capture review, additional card masks to selector search, search in upcoming payments, and apply existing privacy policy to linked payment history. Fix remaining-balance currency label and actual build description. Existing JSON schema, accounting amounts, payment schedules and approved designs unchanged.
- Verification: 13 Foundation ledger XCTest and 15 targeted shell suites passed. The optimized receipt and stable-safety suites did not finish; full regression, CryptoKit, iOS compilation, UI screenshots and physical-device Apple Pay not verified.

## Still open after Build 105

- Full arithmetic review outside validated-ledger paths, exact real 0.01 UAH discrepancy diagnosis (one-kopek Wallet fixture passes), installment currency across model, payment history, calendar, totals and migration. Do not reinterpret existing UAH contracts as USD.
- Full transaction identity/explicit cross-source linkage and safe replay; actual Wallet shortcut failure reproduction, recurring payment matching, all agreed category improvements.
- Complete cross-process recovery, legacy and appearance-sidecar conflict handling, large database performance measurement, complete visual design and accessibility checks. The build is a development candidate, not a release qualification.

# Build 104 — Reconciliation & Refund Safety

- Cached reconciliation undo payload, with live-history revalidation; shared safe refund/compensation candidate capacity and additional audit/refund privacy masking. No financial schema or automatic transaction changes.
- Remaining: broader arithmetic and storage audit, device/CI checks, installment currency, transaction identity, 0.01 discrepancy diagnosis, visual completion and all earlier open tasks. No full release qualification claimed.

# Build 103 — Ledger & Runtime Safety

- Added checked arithmetic entry points for unvalidated reconciliation/anchor previews, shared magnitude limits and overflow regression cases. Trusted ledger methods still require validated inputs; this is not a full audit of all arithmetic call sites.
- Hardened authentication, CI app entry-point inventory, dashboard lookup and parser construction. No ledger schema or financial formulas changed.
- Remaining: full iOS CI and device checks, complete audit of financial and currency arithmetic, storage concurrency, installment currency, and visual fidelity.

# Build 102 — Integrated UX

Implemented additional shared selection sheets, grouped expense reports, OCR bank alias and contradictory-mask safety, presentation-only privacy cache optimization and widget appearance metadata. No financial schema or calculation changes. Remaining: full report/dashboard design fidelity, all remaining selectors, Apple Pay real-device failures and safe replay, multivalued installment currency, precise 0.01 discrepancy, full storage/concurrency audit, broader tests and device verification. Grouped analytics are presentation-only; parent budgets and income hierarchy remain separate work.

# Build 101 — Operation UX

Implemented reusable operation selection sheets and search; grouping no longer implicitly picks a child. Existing account/ledger rules preserved. Full iOS/UI verification and all unresolved financial/storage/design tasks remain open.

# Build 99 — consolidation candidate

Implemented selected work from 96–99: shared mutation validation/off-main ordinary editor save; Wallet status journal and ranked review; masked capture and import previews; five additional concept analytics blocks; design-matrix XCUITest and regression tests. No schema change, no automatic deduplication. The build number is not a release qualification. Remaining tasks from the previous roadmap below remain open unless explicitly covered here. Full iOS CI, actual Vision and device checks, and visual comparisons are mandatory.

# Build 96 phase 1

Implemented startup write guard, conservative report/CSV/search privacy policy, corrupted appearance fail-closed behavior, recovery preview/link validation consistency, and off-main statement preparation. Remaining Build 96 scope: ordinary edit background persistence/validation, full privacy audit, installment currency, reproducible 0.01 UAH discrepancy, calendar audit and full recovery/device testing. Existing single-writer Store and separate capture/widget files retained; no new cross-process protocol. Build 97–99 scope below remains planned.

# Build 95 update

Replaced the legacy account and payment dashboard fallbacks for approved concepts, added compact account-list rows, Bento modules and donut, and new navigation. Added simulator screenshots for eight combinations. Original preserved; Ledger Flow excluded. Remaining work includes complete screen-specific design fidelity (reports, selectors, widgets, remaining specialized tiles), Xcode validation, and prior financial/storage/capture tasks. No schema or personal-data modifications.

# Build 94 update

Implemented separate live dashboard composition and journal rows for the three approved styles. Original dashboard preserved. Report and account surfaces, category icons, studio preview updated. Actual screenshot fidelity, remaining screen-specific layouts, native UI compilation and all unfinished technical backlog below remain open. Ledger Flow excluded.

# Finami — backlog and Build 93 scope

Build 93 is a development preview based on B92 FULL plus the B92 CI, confirmation and capture-routing patches. No personal backup data or screenshots are included.

## Implemented in this iteration
- Account detail history for grid/list; account-history route for full cards. Search, type/category filter, current-month toggle, paging, edit and account-prefilled drafts. Account-level and operation-level privacy respected in displayed amounts.
- Studio: Original, Finami Crimson, Aurora Glass, Bento Focus; independent Main/Pro arrangement, using existing dashboard/report/component settings. Eight combinations. Ledger Flow not added. Existing older presets retained. Preview is illustrative, not a pixel-perfect clone of the concept images.
- Compact colored card thumbnails for new styles; category selection sheets with detents.
- Expense/refund category grouping and subcategory selection using existing categoryParents and stable flat category names. Existing category management can add a child, edit, hide and merge. Default grouping is presentation-only, not a ledger migration. Income categories remain flat. Existing reports and budgets still use leaf categories.
- Privat24 alias. Previous capture-routing and confirmation patches retained.

## Remaining agreed work
1. Account details: arbitrary date range and broader usability testing.
2. Apple Pay reliability: persistent failed-capture journal and safe replay, identify cause on actual device.
3. Smart subscriptions: recurrence discovery and matching existing charges, without duplicate debit.
4. Smart reconciliation: cross-source matching and user-confirmed deduplication (Transaction Identity Engine).
5. Account matching: extend actual Vision tests; validate all four aliases, suffix ambiguities.
6. OCR confidence with field-specific explanations and real screenshot tests.
7. Categories: independent stable parent IDs, optional leaf semantics, income hierarchy, parent analytics/budgets, explicit group management, safe migration tests.
8. Account card design: refine thumbnails and layouts across all screens.
9. Bottom sheets: extend consistent style to other selectors, operations and OCR.
10. Designs: full visual parity with approved concepts, custom Bento dashboard composition, analytical tables, widgets and accessibility checks. Keep Original; reject Ledger Flow.

## Technical backlog
- Reproduce and fix 0.01 UAH discrepancy using a reproducible fixture.
- Full financial precision audit, separate installment currency.
- Storage engine / background encoding / coordinated multi-process read-modify-write.
- Recovery UI improvements, validation of real damaged backup and balance reconciliation.
- Targeted cache invalidation and load testing; existing LRU preserved.
- Calendar/timezone audit and additional financial, privacy, storage, XCUITest regressions.

## Verification
Linux Swift: 10 ledger XCTest, 19 transaction OCR text-parser checks, 6 category grouping checks, existing design policy script. Swift syntax parsed for modified files. No Xcode/iOS SDK, real Vision, or device UI verification in this environment. Full CI is required before installing on a real financial database.
