# Finami financial and storage invariants

## Financial model
- Store monetary values as Int64 minor units; use Decimal for conversion. Keep original and native currencies distinct from report amounts.
- Preserve operation IDs, valid source/destination accounts, distinct transfer endpoints, grouped transfer legs and exact native sums. A transfer must not become income or expense.
- Refund/compensation must remain linked to a valid purchase and cannot exceed original native amount. Linked payment debits cannot be silently removed or altered.
- Confirmed installment schedules must sum to remaining principal. Legacy UAH obligations must not be reinterpreted as another currency.
- Do not relax FinamiDatabaseSafety or payment/group/refund protection for speed without equivalent tested invariants.
- Captured events marked amountMissing, currencyAssumed or directionUnknown are never posted automatically. Ask for the debited amount instead of converting a foreign one.
- Automatic posting needs proof, not the absence of bad words: every word about the operation must be in CapturePattern.settledWord and nothing in the whole message may match CapturePattern.unsettled. Add a word only with regression samples. Unknown wording goes to review.
- An Apple Pay amount is money only in the exact format. When the rules for automatic posting change, raise CapturedPayment.currentRules: events marked by older rules always need a person.
- Change the currency of an event only with changeCurrency(to:). A reported bank balance never changes its currency.
- A reported balance belongs to the account found from its message (balanceAccount). Only FinamiCaptureBatch.record writes it, and only for an operation on that account in the same currency.
- Learned answers and category suggestions only fill in a form. They never post an operation, make an event a clear purchase or replace a written direction.
- Check a suggestion again at the moment it is saved. Save only what the user confirmed and what would still be suggested now.
- Keep spent money, operations with a later date and ordinary spending apart. Never show planned operations as spent. They can overlap with ordinary spending only within the same category; show the range.
- finamiCashPlan is the only forecast of own money, and finamiPlanning its only balance calculation. Store only passes data and keeps the results for the current financialRevision and day; finamiCashBase collects the data. It starts at the end of today. An operation with a later date counts only on its own day.
- Cash Flow never counts credit as money. If something may be written twice, choose the safer side: do not add a similar income, and count a confirmed payment again in the cautious line. The cautious line is never above the usual one, and the recommended daily amount comes from it.
- In Cash Flow, a repayment is proved only by the same bank and contract, and a purchase only by its whole name. An unknown operation type proves nothing. Everything else is a hint, and both lines count both. "Any type" and "unknown type" are different values.
- The shop alone never proves a scheduled payment. Ordinary spending leaves out linked operations and, only in the usual line, operations proved by the schedule: the whole name, amount, currency and a near date, one operation for each date. The cautious line leaves out only linked ones.
- FinamiContractIdentity is the only rule for contracts. A link made by the user decides before typed values. The same bank and digits are strong evidence, never a guarantee, so the cautious line still counts the payment again. Four digits never identify a contract without its bank, and contracts that cannot be told apart confirm nothing.
- calculateCash is the only way to show a forecast. It runs outside the main thread and never for hidden amounts. The assistant has no estimate of free money of its own.
- FinamiCashDaily is the only amount for a day. An incomplete forecast gives a theoretical limit, never advice, and unknown values give no amount.
- The Cash Flow screen, its home block, the assistant and "А якщо?" show only FinamiCashAssessment. It always checks both lines and never calls an incomplete result enough. A simulation is never more complete than its forecast. Payments are compared only with operations inside the period.
- An unknown exchange rate is never replaced with zero in Cash Flow. The forecast becomes incomplete, a known loss stays and an uncertain gain is not added.
- The scenario changes only in FinamiCashFlow.swift. Saving it, clearing it or changing an income first checks that the saved data is the same as when it was opened. Saving never replaces incomes, and clearing also checks all of them. A pushed editor must do the same, because it can stay open in another tab.
- A calculation for older data or hidden amounts is never published. A cancelled calculation gives nil, never a part of the result.
- The database decides, and only FinamiReminderSync sets or removes the notifications of saved reminders. Every write passes through holdReminders and releaseReminders, so screens never do it themselves. A failed notification never changes the saved reminder. Setting the notifications of one reminder is all or nothing.
- A reminder is on the list of this iPhone before its change is written and leaves it only when both places match. A reminder that is not on the list is never scheduled. Only a change by a person may ask for permission or show a failure, once. After a restore, only reminders that were already here follow it.
- Data never looks saved before it is on the disk. A background save of a person owns the database until its end, also after its screen is closed. The end of the process can stop it, so never promise that it finishes. Changes by a person in startSaving, changeInBackground and perform have a mark until they end. A missing change is reported after the launch, when the app is on the screen. The marks are read only while the database is being loaded.
- Only a FinamiCommand can wait for another save. It never holds a copy of the database, and everything it depends on is checked with the newest data in the same step in which it is applied. A value that depends on other records is calculated in that step, not in the editor. Any other change is refused and never waits: a late change can replace newer data with an older copy. The result of a save comes before the next command starts.
- A confirmed payment, its undo and an answer from the inbox change the database only through their commands (finamiConfirmPayment, finamiUndoPayment, FinamiCaptureAnswer). They never use Store or a screen. Every refusal has a reason, and a payment is never written without its record. An event leaves the queue only after its answer is on the disk.
- A person can call a payment or purchase a different one only for the similar records that were on the screen. Keep complete FinamiSimilarRecord values with the real bank, its identifiers and fee (sourceLabel is the same for all banks), never only identifiers or yes and no. Anything similar that comes or changes later needs a new answer. Show all similar operations there; with hidden amounts, their details stay hidden.
- The balance of an account with a control balance starts from it, so another opening balance changes nothing. Correct its control balance instead.
- A bank balance belongs to one moment. Compare and correct it with the journal up to that moment (balanceAt), never with the whole journal, which also has later operations. Every amount of one account follows accountMasked.
- A home screen that names a day uses own money at the end of that day (ownFundsToday, FinamiOwnHistory) and never totalOwnFunds. Its forecast comes only from Cash Flow through FinamiTimelineLoader, so there is no second rule for dates or repeated payments. No forecast is better than an old or incomplete one.
- On «Потік» and «Модулі» screens, show totals with homeMoney, and draw anything in proportion to amounts only if homeGraphics is true. Lengths, heights and shades also show amounts.
- The stored names of designs never change. A new design needs both palettes, a profile, a gallery picture, a widget colour, a QA name and a way to all five sections.
- Use FinamiServiceList for lists that must survive the end of the process. A file that cannot be read is never an empty list and is never overwritten. Failures are kept and shown, but never stop a financial save. A damaged list never schedules a reminder that has no notification on this iPhone.
- Every caller of an editor says FinamiEdit.new or .saved. The database never decides it: a missing record can be new or removed. FinamiEditConflictGuard compares all fields of this one record for saving and removing. A newer record is never overwritten, and a missing saved record never comes back. Never compare the whole database instead. A recorded operation that is linked to a payment is compared in the same way.
- saveAutomatically gives way to every change of a person, also to waiting commands, before it writes and shows nothing then. Captured events leave the queue only after they are on the disk. FinamiCaptureBatch is prepared from one copy of the database and never uses Store. Only Store reserves the database.
- A save changes a copy of the editor's data. A failed save leaves the editor as it was, so every attempt starts from the same data.
- financialRevision is for results of calculations, and everything except appearance-only changes increases it. databaseVersion is for safe saving. Privacy belongs to appearance, so a cached result still checks it separately.
- Any difference from a new database counts as data worth a backup, except technical revisions and an untouched appearance.
- Expected incomes and "А якщо?" never create operations or change schedules. "А якщо?" is never saved. A forecast without ordinary spending is never called complete.
- finamiPlannedOccurrences is the only calculation of planned dates, and duePayments the only list of unpaid ones. A result is complete or nil. Never show a total, forecast or file made from a partial schedule. A missed date stays overdue and never hides later ones.
- In categories with changing bills, report a new tariff only when the earlier price was constant.
- Suggested regular payments are never part of obligation totals until the user adds them. Never add different currencies together.
- One payment closes exactly one period in every flow (FinamiRecurrence.nextDue). Skipped periods stay overdue. Undo also restores dueDay.
- Count monthly and yearly payment dates from the agreed day (dueDay, billingDay). Never add a month to a date that a short month has already moved.

## Persistence
- Until startup completes and validates, normal edits are prohibited. Recover invalid databases by preserving original bytes before replacement.
- Immutable candidate preparation may run off MainActor; check live revision before committing. Once reserved, persist atomically before publishing matching state.
- The current architecture has one Store writing Finora.json; capture intents write individual inbox files and widgets use a separate snapshot. Do not introduce another ledger writer without a coordinated transaction protocol.
- Hints must never block access to financial data: leave out invalid captureLessons while reading, and keep validation strict when saving.
- Editors built with finamiEditor never discard unsaved changes without a question. Add new input fields to their draft. If an editor fills in values when it opens, set ready together with the last of them; never use a delay. Open an editor with its own navigation stack in a sheet, not with NavigationLink.
- Health Check only reads. It must use the same rules as the feature it checks, must not call an incomplete check good, and must not show a result after the data or privacy settings have changed.
- A cache must be cleared by every change of the data it is made from. If that cannot be guaranteed, do not cache the result.
- Backups must include every referenced attachment; failed writes must not replace valid data with an empty or partial file.

## Privacy
- Global mask, account mask (both ends of transfers), hidden subscription-linked operation mask must be respected. Aggregates may reveal hidden values by subtraction or ranking; keep conservative masking until scoped rules are verified.
- visibleMoney checks only the global switch and is for one record whose own privacy is already checked. Everything made from several records uses aggregatesMasked or aggregateMoney, including charts, percentages, rankings and warnings.
- Health Check does not compare hidden accounts. The result for one must not depend on its balance.
- A regular payment suggestion is as private as its account, charges and subscription (recurringMasked).
- While the app is inactive, the privacy cover must stay above sheets and alerts (FinamiPrivacyShield), not only above the root view.
- Every scene has its own privacy cover. Activating one scene must not uncover another.
- Queue hints keep only an amount and a known currency. Lesson keys are hashes of words without digits; never store message text.
- If appearance sidecar is unreadable, mask amounts until explicitly reviewed. A portable backup intentionally contains complete data and is not a masked export.
