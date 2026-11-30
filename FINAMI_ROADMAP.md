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
