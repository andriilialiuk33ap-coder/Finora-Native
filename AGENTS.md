# Finami development rules

- Inspect actual sources and report file/function/condition before changing behavior. Do not invent symbols or report tests that were not run.
- Preserve minor-unit integer ledger accounting, transfer legs, fees, refunds, payment links, installment schedules and migration compatibility. Do not silently delete suspected duplicates.
- B132: only Clarity and Finance Studio (four layouts each) are selectable. All older raw identifiers and DEBUG fixtures remain readable for migration and regression tests. New layouts use the same ledger and privacy policy. Do not claim pixel equality without simulator screenshots.
- Preserve global/account/subscription masking, including search, sorting, charts, exports, widgets and accessibility. Do not infer private amounts from aggregate differences.
- Do not publish a candidate before validation and successful durable persistence. Keep prior bytes on recovery and failed writes. Guard stale candidates by revision.
- For bug fixes provide changed files with original paths; for releases provide full and patch archives and a changelog. Distinguish syntax, local tests, iOS CI, visual and device validation.
- Never include personal backups or screenshots in distributable source archives.
