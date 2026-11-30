# Build 106 — CI type-check hotfix

- Fix simulator build failure at `FinamiOperationSelection.swift:80` (Xcode 26.6 / Swift 6.3.3, commit ad3af5c0). Split the trigger, sheet, search, groups and non-generic selection button into separately type-checked views. Preserve selection, cancellation, search, detents and accessibility identifiers.
- Split the appearance selector into independent trigger, sheet and choice functions to reduce the related long-expression warning. No UI behavior, financial rules, persisted schema or build-number changes intended.
- Local verification: Swift syntax parsing for both changed files, 85 design policy checks, 13 ledger XCTest, strict source manifest. Actual iOS type-check and UI tests require a new CI run.

# Build 106 — Original Design 4.0 · development candidate

- Register five independently selectable Original designs: Neo Classic (warm cream/gold), Graphite Pro (charcoal/gold), Soft Glass (pearl/rose), Sapphire Blue (navy/blue), Obsidian Black (AMOLED/silver). Retain the previous Dark Classic key and all earlier styles; no implicit migration of old preferences.
- Route the five new designs through concept Home, Operations, Accounts and adaptive report panels. Add a separate capital card, real monthly metrics, working shortcut grids with variant-dependent geometry and Pro modular pairing, individual account rows and bank-specific thumbnails. Keep all enabled dashboard blocks and their order. No fictional chart points or demo amounts in live screens.
- Use adaptive light/dark tokens; apply theme mode by default when selecting a new Original from System mode, retain explicit Light/Dark mode and custom accent. Studio presets select matching report charts, payment and editor component styles. Shared sheet uses actual editor routes for manual capture, voice, OCR, transfer, installment, subscription and goal. Root owns extra-editor presentation and clears it when locked in background.
- Apply palette surfaces in editor, subscriptions, installments, budgets, categories, calendar and reports; extend widget accent mapping. Mask budget aggregates/progress with shared privacy policy. Legacy designs remain selectable. No financial model or ledger changes.
- Extend the QA matrix to 18 design/layout combinations plus shortcut attachments. These are test definitions, not actual iOS screenshots. Linux: 85 design policy assertions, 13 ledger XCTest, previous Build 104/105 targeted shell suites passed. Full regression, Xcode type-check, UI screenshots, widgets/device rendering and pixel parity with concept art remain unverified.

# Build 105 — Identity & Storage Safety

- Use a native-currency/amount/direction review index for captured payments, including transfer destination legs and actual grouped bank-leg timestamps. Reuse it for a batch, insert accepted operations before the next candidate, and avoid building it when the queue is idle. Similarity remains a review signal, never automatic deletion or merger.
- Match registered additional card masks, require unique scoped matches, and reject shared-mask ambiguity even when a default account is present. Existing wallet alias bindings and explicit manual review remain available.
- Serialize cooperating ledger and appearance writes with a nonblocking advisory lock on a stable side file. Compare persisted appearance generation before healthy commits; preserve newer ledger bytes on stale/busy writes. Startup photo migration also takes the lock and checks generation and attachment payload. Recovery and legacy nil-generation cases retain limitations; appearance writers sharing the same generation are not yet conflict-merged. The generation check parses the ledger JSON and adds I/O, so large-device performance still needs measurement.
- Use checked calendar period construction; do not present a zero-valued financial report for an invalid date. Compute subscription monthly/annual estimates in Decimal, rounding once after aggregation, and return unavailable instead of clamping invalid input. Preserve separate currencies and privacy masks.
- Add shared account selection to capture review, additional card masks to selector search, search in upcoming payments, and apply existing privacy policy to linked payment history. Fix remaining-balance currency label and actual build description. Existing JSON schema, accounting amounts, payment schedules and approved designs unchanged.
- Verification: 13 Foundation ledger XCTest and 15 targeted shell suites passed. The optimized receipt and stable-safety suites did not finish; full regression, CryptoKit, iOS compilation, UI screenshots and physical-device Apple Pay not verified.

# Build 104 — Reconciliation & Refund Safety

- Cache the decoded reconciliation undo payload per view; refresh only when the payload changes. Recheck the live payload and exact operation history before restoring, using the existing atomic Store validation. No persisted schema changes.
- Reject invalid linked refund/compensation amounts and exceeded capacity using checked addition and bounded subtraction. Do not clamp or negate unchecked native amounts. Keep manual confirmation and commit validation unchanged.
- Bind the two audit transfer legs safely; use the shared privacy policy for audit and refund review amounts, including hidden subscription operations.
- Integrate only the requested changes into Build 103, not the supplied older batch wholesale. Keep the single app entry point and all previous safety fixes. Extend the receipt/refund regression suite with 16 cases.
- Local Swift syntax and Foundation-based regression checks; Xcode/iOS execution, visual verification, CryptoKit and full regression suite not run in this environment.

# Build 103 — Ledger & Runtime Safety

- Share the existing amount and aggregate bounds with checked ledger/activity constructors for unvalidated inputs; reject unsafe proposals rather than clamp balances. The validated Store path and exact minor-unit arithmetic remain unchanged.
- Check arithmetic before reconciliation previews and anchor calculations; hide aggregate reconciliation values when privacy requires it. Existing commit validation remains authoritative.
- Calculate monthly activity in one pass; resolve dashboard settings directly without merging every block for each Binding read. Keep live Binding values.
- Reject duplicate app entry points during source manifest checks; preserve the separate widget target. Guard Face ID against concurrent evaluation and stale callbacks after backgrounding or disabling the lock.
- Remove forced URL unwrap; use safe regex construction while preserving parser rules. Explicitly bound confirmed schedule rows.
- Local verification: 13 ledger XCTest, 24 schedule assertions, 13 index/cache assertions. Full iOS compilation, authentication on device and the complete regression cycle remain unverified.

# Build 102 — Integrated UX

- Extend shared selection sheets to OCR import type/bank/account/currency/category, subscription period/currency and obligation payment account. Preserve existing validation, confirmation and allowed currencies; OCR account sheets do not disclose balances.
- Add group/leaf report toggle, using signed existing category totals, with checked addition and no ledger/category migration. Group labels expand to existing category detail routes. Report privacy panel remains the authority.
- Canonicalize bank aliases and refuse automatic account selection on contradictory masked suffixes. No automatic deduplication or subscription cadence inference.
- Preserve immutable privacy cache across unrelated appearance updates; invalidate for hideAmounts, hidden subscriptions and all non-appearance writes. Mutation version checks retained.
- Widget snapshot adds optional nonfinancial style metadata, uses Decimal currency formatting, excludes hidden list/overview accounts, and distinguishes unavailable payment data from no payment. Original financial opt-in/lock checks retained. Widget accent uses current explicit palette or approved design default; system WidgetKit refresh timing is not guaranteed.
- Existing group and OCR regression suites extended; widget compatibility checks extended. iOS compilation and runtime verification pending. Full storage and currency/precision audit, Apple Pay device diagnosis, full visual fidelity, and category parent budgets remain open.

# Build 101 — Operation UX

- Reusable native iOS 16 selection sheet for operation type, entry currency, source and destination account, categories, receipt treatment and linked payment. Account and category search, accessible labels, current selection and cancellation; no persistence from opening or cancelling a sheet. Existing quick-entry shortcuts retained.
- Account options respect original source currency and cash-withdrawal filters. Same-account destination excluded and cleared if source changes to the destination. Existing financial locks, choice binding, currency conversion, payment confirmation and save logic retained.
- Category grouping is computed in one pass, preserves saved leaf names and never selects a first child implicitly. Group headings are not new persisted categories. Income/receipt categories remain flat. Favorites use a precomputed set for membership.
- Account picker amounts respect global/account/hidden-list and own/credit field visibility; balances not searchable. Derived transfer/FX amounts, compensation labels and grouped amounts respect existing operation privacy policy. Editable financial inputs remain editable.
- Extend category hierarchy regression and add XCUITest for editor selection, search, cancellation and transfer destination exclusion; update linked-payment UI test to use stable identifier. Xcode/iOS compilation and UI execution pending. No data schema or ledger arithmetic changes. Prior Build 100 settings and CI retained.

# Build 100 — Design Refresh

- Open the approved studio directly inside Finami Design; remove duplicate legacy style sections, retain advanced controls and saved presets in an explicit link. Preserve previously selected mode, font and explicit accent when applying a studio design.
- Replace accent, mode, font and card template menu pickers with native iOS 16 sheets, named options, independent swatches and samples; Cancel does not save, and a successful appearance commit closes the sheet. Card template applies only to supported components.
- Use a common palette registry and resolved accent for the shell and concept card outlines, icons, progress and journal. Retain semantic financial colors and style surfaces. Preview uses chosen default accent, with demonstration data.
- Include previous Quick Actions and Node 24 CI fixes. Set actual build number to 100. Add UI regression for appearance sheets, persistence and cancellation; adjust older home-layout test for studio-first screen. No ledger schema or financial arithmetic changes. iOS compilation and visual/device verification remain pending.

# Build 99 — Concept creation menu fix

- Remove the legacy bottom capture strip from Crimson, Aurora Glass and Bento Focus only. The central plus opens manual entry, voice capture and screenshot import on every concept tab; legacy designs retain their existing row. Close new capture sheets when the app locks in background.
- Add UI regression coverage for the menu and absence of the redundant strip in the design matrix. iOS compilation and runtime UI tests pending.

# Build 99 — Consolidation candidate (not release-ready)

- Build 96 + cumulative CI fixes as baseline; build number 99. No personal data included and no ledger schema changes.
- Shared `FinamiMutationPreparation` validates ordinary sync/async edits with the previous full invariant checks. Ordinary unlinked operation save uses off-main preparation, encoding and single-writer atomic persistence, with version checks and a disabled editor while saving. Linked payments, grouped metadata edits, deletion and other synchronous paths remain unchanged.
- Wallet diagnostics: separate atomic files containing only a timestamp, ID and enum status; retention on append (100 valid entries/30 days, best effort). Existing shortcuts remain compatible; failed invalid inputs are not replayable transactions. Accepted events still use existing retryable inbox.
- Capture review and statement reconciliation rank possible matches by merchant and date; all existing match guards stay in place. No automatic merge, deletion or amount changes. Capture review, import preview and legacy aggregate tiles mask financial values conservatively; explicit editable financial inputs remain editable.
- New-design dashboard has native concept cards for cash flow, budget, statistics, fees and savings. Precompute ring edges and obligation lookup. Original layout kept; safety masking strengthened.
- XCUITest matrix for eight combinations, attachment names `design-main-*` and `design-pro-*`; remove fixed-delay design loop. New regression tests for shared mutation preparation, Wallet journal and statement match. Source inventory regenerated.
- Remaining: full iOS compile/test/device and visual verification, precise 0.01 UAH case, installment currency, remaining ordinary write paths, cross-source identity engine and safe replay beyond existing inbox, broader OCR confidence/subscription and category analytics, remaining concept layouts/widgets/sheets, memory/performance and privacy audit. Not a completed 96–99 roadmap or production release.

# Build 96 — CI fail-fast update

- Added manual Quick Compile workflow: inventory, toolchain, dependencies and unsigned simulator build-for-testing (app, widgets, UI test target), without running tests or producing IPA.
- Full simulator/IPA workflow now validates inventory and compiles before host regression and simulator boot. Existing finance, encryption and UI release gates remain mandatory for IPA.
- Record SHA-256 for actual source checkout; missing baseline files fail immediately. Normal edits/additions are reported, strict comparison is available locally.
- Manual Simulator defaults to no IPA; Build Finami IPA still explicitly requests IPA. No app/ledger or build number changes.
- Local validation covers YAML, shell syntax and inventory failure simulation. Actual macOS/Xcode execution pending.

# Build 96 — Core Safety (phase 1)

- Start with storage writes locked until validated startup completes.
- Fail closed on unreadable appearance settings: hide amounts while preserving the ledger. Recovery can proceed using masked preferences; quarantine preserves unreadable originals.
- Centralized immutable privacy snapshot cached per Store mutation; history, CSV, concept aggregates, reports and export share the policy. Financial report panels are conservatively hidden when any account/subscription is private (including a selected unrelated account). Non-financial review stays available. No redesign.
- Bank statement candidate validation, linked payment/refund/group protection, undo encoding and JSON encoding run off MainActor. Existing version check and single-writer atomic commit remain. Explicit undo encoding failures now reject the import.
- CSV indexes account names once; dashboard groups computed once per body.
- New regression tests and repository development/invariant/release documentation.
- Scope limitations: ordinary synchronous editing and validation are unchanged; cross-process ledger locking not introduced (current architecture has one Store writer and separate capture/widget files); full privacy audit, installment currency, calendar audit and the 0.01 UAH discrepancy remain open. iOS compile and UI/device validation required.

# Build 95 — Concept Layouts (Development Preview)

- Approved concepts now use purpose-built compact account rows on home and the accounts tab, and compact upcoming-payment, subscription and installment modules instead of legacy oversized tiles. Account detail/history and payment confirmation routes retained.
- Bento uses paired accounts/subscriptions when adjacent and accessible, compact previews, split capital/expense metrics and real category donut with a remainder segment. Installment progress is derived from existing paid/target values, not fabricated. Existing enabled blocks and ordering preserved.
- Dedicated minimalist navigation with all five original tabs plus an independent add action; voice and scan retained. Original/legacy presets use their prior navigation. Existing specialized dashboard tiles remain for non-redesigned blocks.
- Account field selection and privacy respected in new rows; account balances and credit amounts labeled separately. No storage/ledger schema changes. Existing technical backlog remains open.
- CI captures eight home screenshots using synthetic DEBUG-only simulator fixtures. These captures are for human visual comparison, not an automated pixel-fidelity test. No personal data included.
- Local checks: 10 ledger XCTest, 77 design policy checks, 19 OCR checks, 6 hierarchy checks; Swift syntax parsing. Full iOS type-check, UI tests and screenshot review pending.

# Build 94 — Concept UI (Development Preview)

- New live dashboard composition for Crimson, Aurora Glass and Bento Focus: gradient capital hero, separate Aurora Pro KPI cards, category totals and real budget-limit bars, Bento paired modules and category share strip, editable journal with Pro columns. Uses the existing ledger and enabled-block configuration.
- New operation rows in the main journal and account history; original presets continue using their prior rows.
- New report/account surfaces, category icons and refreshed design studio preview. Existing payment, navigation, settings and editor routes remain in place.
- Aggregate masking for the new dashboard and inherited block masking in reused dashboard tiles. No schema or ledger mutations introduced by this redesign.
- No claim of pixel-perfect reproduction: full navigation/payment/selector redesign, complete independent layouts, real-device visual comparison and all outstanding storage/identity/OCR work remain pending.
- Local verification: Swift syntax parse, 10 ledger XCTest, 19 OCR text checks, 6 category hierarchy checks. iOS type checking and XCUITest require macOS/Xcode.

# Build 93 — Design & Accounts (Development Preview)

- Added eight selectable combinations of four approved visual presets and two existing layout profiles.
- Added account history, filters, and preselected-account editing.
- Added two-level expense category selection and grouped management without changing ledger identities.
- Added card thumbnails, category sheets and Privat24 alias.
- Incorporated previous Build 92 CI and capture patches. See FINAMI_ROADMAP.md for limitations and verification.

## Build 92 — development candidate (6.4.41)

Based on B89 Recovery Iteration 2 CI Fix. This is a partial implementation of the Build 90–92 roadmap, not a completed production release.

- PrivatBank transaction detail parser: signed payment, separate balance, status, comma-separated timestamp, masked card suffix, conservative bank/account matching.
- YouTube Premium monthly subscription suggestion with explicit confirmation; creates one expense and linked payment history in the same database mutation. Existing subscriptions are not duplicated or advanced automatically. Date and account remain subject to confirmation.
- History global privacy override, linked hidden subscription masking, amount-sort fallback, CSV amount redaction and conservative report export masking. This is not a full privacy/security audit; free-text descriptions and explicit backup exports can contain financial data.
- Bounded LRU caches for dashboard months/metrics, history and account activity. Broad invalidation is retained for safety.
- Recovery account name selectors and automatic loading of the operation identified by validation.
- Added transaction OCR regression script using a manually transcribed layout with synthetic card identifiers, integrated into CI. No actual private screenshot included.

Local verification: 13 new transaction OCR checks, 16 history/privacy checks, existing Build 60, 64 brand and 67 OCR scripts, and syntax parsing of changed Swift files. Apple Vision on actual screenshot, full iOS build, UI tests, and real database migration remain pending. No claim of fixing the previously reported one-cent discrepancy. Cross-process storage, full background validation/serialization, installment currency, complete identity engine and full redesign are not implemented here.

# Changelog — Finami Stable

## 6.4.41 (Build 89) — Ledger Integrity

- Спільна перевірка згрупованих переказів, рахунків, валют, звірки та зв’язків повернень на всіх шляхах запису/завантаження.
- Єдина функція руху коштів для поточного й історичного індексів; контроль дати та суми звірки при інвалідації.
- Кредитні корекції не застосовуються після зміни ревізії або рахунку; суми показуються в нативній валюті з урахуванням приватності.
- Додані XCTest і сценарії валідатора/реального завантаження бази. Формат JSON, App Group та шляхи даних не змінені.

## 6.4.40 (Build 88) — Architecture Candidate, накопичувальні зміни від Build 80

- Довідкові банківські метадані розстрочок, консервативний OCR парсинг і окремий Vision-сервіс.
- Фоновий пошук із контролем ревізії та скасуванням; фоновий атомарний запис великих імпортів/масових змін з резервуванням запису.
- Точне представлення копійок, захист парсингу виписок і черги автоматизації, версійність обміну з віджетами.
- Декомпозиція IzanamiFeatures, спільні константи геометрії дизайну, додаткові регресії.
- Не є завершенням усіх запланованих етапів: див. [межі реалізації](docs/stable/build88-architecture-candidate.md).

## 6.4.32 (Build 80) — Installment Engine

- Окремий опційний підтверджений залишок банківського графіка; активація лише з явною перевіркою суми й першої дати.
- Часткове та повне погашення, календар, місячний план, прогноз, експорт і відновлення графіка після відв’язування оплати.
- Нульові рядки зберігаються як доказ імпорту, не як списання. Старі графіки залишаються довідковими.
- Валідація активного графіка при читанні/записі/відновленні; захист від повторного імпорту архівного скриншота.
- 30 нових цільових перевірок, див. [деталі](docs/stable/build80-installment-engine.md).

## 6.4.31 (Build 79) — Test Foundation / перша декомпозиція

- Розділено `Finora.swift` на доменні моделі, Store, файловий документ, головний екран, рахунки, меню, бюджети, розстрочки, планування, налаштування та графік. Тіла декларацій перенесено без змін.
- Swift Package та XCTest компілюють спільні виробничі файли моделей і ledger-індексу; 8 сценаріїв. Старі shell-тести збережено.
- Модельні адаптери shell-тестів використовують цілі доменні файли замість вирізання з `Finora.swift`. Перевірка синтаксису рекурсивна.
- Формати бази, bundle ID, App Group, дизайн, фінансова поведінка та release gate без змін. Xcode/Simulator ще потрібні.

## 6.4.30 (Build 78) — накопичувальний RC, етапи 72–78

- Фінансовий валідатор перед публікацією прочитаної бази, мутацією та імпортом/відновленням; перевірка діапазонів, сукупного обсягу, дат та унікальності ідентифікаторів.
- Захист від невалідного переходу дати підписки; адресація платежу за ID та видом.
- Індекси фінансових даних не скидаються при записі лише appearance sidecar. Перевірка ревізії для фонової обробки залишається.
- Читання періодичної черги поза UI-актором; валідація UUID, суми, валюти, розміру файлу та символічних посилань; збереження непрохідних подій для повторної спроби.
- QA-фікстури винесено в DEBUG-файл, документацію організовано; старі скрипти збережено, щоб не пошкодити регресії.
- Перевірка фінансових меж у діагностиці; тест приватності підписки при відкритті з глобального пошуку; захист історії оплат і віджетів.
- Release gate перевіряє не лише статус команди Xcode, але й кількість фактично пройдених/пропущених/невдалих UI-тестів.
- Без нових фінансових функцій або змін погодженого дизайну. Не змінено формати локальних вкладень та шифрування Build 71.

## 6.4.23 (Build 71) — Storage & Recovery

Окремі файли чеків, SHA-256, міграція, переносні резервні копії, снапшоти з політикою збереження, карантин, єдиний workflow. [Деталі](docs/stable/build71-storage-recovery.md).

## 6.4.22 (Build 70) — Financial Consistency I

Цілісність зв’язків платежів, облік комісій, чисті та валові витрати, наскрізні фінансові регресії. [Деталі](docs/history/releases/FINAMI-6.4.22-STABILITY-UK.md).

## 6.4.21 (Build 69) і попередні

[Архів нотаток](docs/history/releases/), [історичні результати](docs/history/test-results/).
