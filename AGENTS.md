# Finami development rules

- Inspect actual sources and report file/function/condition before changing behavior. Do not invent symbols or report tests that were not run.
- Preserve minor-unit integer ledger accounting, transfer legs, fees, refunds, payment links, installment schedules and migration compatibility. Do not silently delete suspected duplicates.
- Keep Original UI unchanged except intentional safety fixes; do not add Ledger Flow. Since Build 126, at the owner's request, the older designs (Crimson, Aurora Glass, Bento Focus and the others) are replaced by the nearest of the eight reference designs.
- Build 126: the designs started over with the owner's eight references (Structured Ledger and Expressive Flow). Original stays the default and unchanged. Every other older design becomes the nearest new one once after a successful start (FinamiDesign.replacement), keeping accent, mode and font. A design never changes calculations or masking.
- Preserve global/account/subscription masking, including search, sorting, charts, exports, widgets and accessibility. Do not infer private amounts from aggregate differences.
- Do not publish a candidate before validation and successful durable persistence. Keep prior bytes on recovery and failed writes. Guard stale candidates by revision.
- For bug fixes provide changed files with original paths; for releases provide full and patch archives and a changelog. Distinguish syntax, local tests, iOS CI, visual and device validation.
- Never include personal backups or screenshots in distributable source archives.
