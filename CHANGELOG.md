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
