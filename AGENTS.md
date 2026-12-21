# Finami development rules

- Inspect actual sources and report file/function/condition before changing behavior. Do not invent symbols or report tests that were not run.
- Preserve minor-unit integer ledger accounting, transfer legs, fees, refunds, payment links, installment schedules and migration compatibility. Do not silently delete suspected duplicates.
- B132: only Clarity and Finance Studio (four layouts each) are selectable. Transition (2026-12-20, until the merge): the ready skins of the new look, `FinamiDesignPolicy.readyLooks` (Finami Accent, Finami Night and ChatGPT's four `Finami GPT …` skins, 2026-12-21), are selectable too; Finami Premium and Finami Hybrid open Accent until their colours exist. All older raw identifiers and DEBUG fixtures remain readable for migration and regression tests. The retired own-home layouts (Daily Limit, Wallet, Test Main, Flow, Module and reference homes) were removed at the owner's request (2026-12-08); a stored retired name opens the nearest Studio home, mapped like the launch migration. New layouts use the same ledger and privacy policy. Do not claim pixel equality without simulator screenshots.
- Preserve global/account/subscription masking, including search, sorting, charts, exports, widgets and accessibility. Do not infer private amounts from aggregate differences.
- Do not publish a candidate before validation and successful durable persistence. Keep prior bytes on recovery and failed writes. Guard stale candidates by revision.
- For bug fixes provide changed files with original paths; for releases provide full and patch archives and a changelog. Distinguish syntax, local tests, iOS CI, visual and device validation.
- Never include personal backups or screenshots in distributable source archives.

## Anti-bug rules (enforced across code & UI)
- Single source of truth: derive filtered/aggregated/display states in pure helpers rather than duplicating mutable state.
- Pure calculations & selectors: no side effects, mutations, or heavy work inside getters or SwiftUI `body`.
- Explicit lifecycle & reset: reset drafts, errors, selections, and transient UI state when context (tab, filter, period, record) changes.
- Explicit dependency order: enforce validation -> normalization -> persistence -> cache/index refresh in explicit steps, never via implicit timing.
- Edge cases first: explicitly handle empty collections, `nil`, `0`, negative/large numbers, missing links, and boundary dates without assuming non-empty or valid items.
- Safe arithmetic: guard division by zero, index bounds, date/range bounds, and integer overflow before computing.
- Distinct states: keep empty, loading, warning, and error states distinct; validate and normalize external/untrusted inputs before entering core state.
- Privacy & compatibility everywhere: enforce masking (`••••`) and account/subscription visibility consistently across lists, cards, details, reports, exports, and widgets; normalize legacy formats at a single boundary without hidden UI mutations.
- Redesign without regressions: decouple visual styling/layouts from business rules, test long text/large amounts/empty states/light & dark themes/Dynamic Type, preserve key identifiers and navigation paths, and keep changes small and reversible.

## Two assistants (Claude and ChatGPT)
The owner passes work between two assistants that cannot see each other's chats. These rules apply to both.

- One writes, the other reviews. Nobody approves their own change. Never edit the same files at the same time.
- Start from the newest branch or archive the owner names and state it (branch and commit, or archive name). Do not start from `main` unless told to; it may be older.
- Work on your own branch: `gpt-<topic>` or `finami-<topic>`. Merge into `main` only after a green build and the owner's word. Without repository access, return a full archive and a patch archive with original paths.
- One task per change. Leave unrelated code, formatting and file names alone. Add a test for new behaviour and a `CHANGELOG.md` entry.
- End every hand-over with: changed files, what was actually run and its result, what was not checked, and open doubts.
- A review changes no code. For each finding give the file and function, the steps that trigger it, what the user sees, the severity and how sure you are. Keep proven defects apart from guesses and from ideas.
- Check the other assistant's findings against the source before acting on them. A claim without a file and a condition is a question, not a defect.
- If something is needed from the owner, say it in one plain sentence at the end. Answer the owner in Ukrainian, without jargon.
