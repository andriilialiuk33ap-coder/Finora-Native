import Foundation

func finamiAccountMasks(_ a: Account) -> Set<String> {
    Set(([a.lastFour].compactMap{$0} + (a.additionalCardMasks ?? [])).filter{$0.count==4 && $0.allSatisfy{$0.isASCII && $0.isNumber}})
}
func finamiStatementAccount(_ batch:BankBatch, accounts:[Account]) -> String? {
    let bank=bankCanonicalName(batch.rows.first?.source ?? "")
    // A CSV or Excel file does not always name its bank. Its card or IBAN still can point to one account.
    let named=bankNamesItself(batch.rows.first?.source ?? "")
    let candidates=accounts.filter{$0.code == "UAH" && (!named || (($0.bankName ?? "").isEmpty && $0.statementIBAN != nil) || bankCanonicalName($0.bankName ?? "") == bank)}
    if let iban=batch.statementIBAN {
        let owners = accounts.filter { bankNormalizedIBAN($0.statementIBAN ?? "") == iban }
        if !owners.isEmpty {
            guard owners.count == 1, let owner = owners.first, candidates.contains(where: { $0.id == owner.id }) else { return nil }
            return owner.id
        }
    }
    let masks=Set(batch.statementMasks + [batch.statementLastFour].compactMap{$0})
    guard !masks.isEmpty else{return nil}
    let matched=candidates.filter { a in
        if let iban=batch.statementIBAN,let own=bankNormalizedIBAN(a.statementIBAN ?? ""),iban != own {return false}
        return masks.isSubset(of:finamiAccountMasks(a))
    }
    guard matched.count == 1, let identified = matched.first else { return nil }
    guard !candidates.contains(where: { $0.id != identified.id && !finamiAccountMasks($0).isDisjoint(with: masks) }) else { return nil }
    return identified.id
}
func finamiStatementConflict(_ batch:BankBatch, account:Account, accounts:[Account]) -> Bool {
    if let iban = batch.statementIBAN {
        let owners = accounts.filter { bankNormalizedIBAN($0.statementIBAN ?? "") == iban }
        if owners.count > 1 || owners.contains(where: { $0.id != account.id }) { return true }
    }
    let named = bankNamesItself(batch.rows.first?.source ?? "")
    if named,let bank=batch.rows.first?.source,let assigned=account.bankName,!assigned.isEmpty,bankCanonicalName(bank) != bankCanonicalName(assigned){return true}
    if let iban=batch.statementIBAN,let own=bankNormalizedIBAN(account.statementIBAN ?? ""),iban != own {return true}
    if let identified=finamiStatementAccount(batch,accounts:accounts),identified != account.id{return true}
    let masks=Set(batch.statementMasks + [batch.statementLastFour].compactMap{$0})
    let ownMasks=finamiAccountMasks(account)
    let exactIBAN=batch.statementIBAN != nil && bankNormalizedIBAN(account.statementIBAN ?? "")==batch.statementIBAN
    if !exactIBAN,!masks.isEmpty,!ownMasks.isEmpty,ownMasks.isDisjoint(with:masks){return true}
    if !exactIBAN {
        let bank = bankCanonicalName(batch.rows.first?.source ?? "")
        let otherMasks = accounts.filter { $0.id != account.id && $0.code == "UAH" && (!named || bankCanonicalName($0.bankName ?? "") == bank) }
            .reduce(into: Set<String>()) { $0.formUnion(finamiAccountMasks($1)) }
        // Unknown masks may be manually assigned, but a mask known only on another account is a conflict.
        if !masks.subtracting(ownMasks).isDisjoint(with: otherMasks) { return true }
    }
    return false
}
// A confirmed balance at a specific instant anchors the opening without erasing historical rows.
func finamiOpeningForAnchor(account:Account, operations:[Operation], net:Int64, at:Date) -> Int64? {
    var zero=account;zero.opening=0;zero.reconciliationDate=nil;zero.reconciliationNet=nil
    guard let ledger = FinamiLedgerIndex(checking: operations, accounts: [zero]) else { return nil }
    let movement = ledger.balanceAt(zero,date:at)
    let (opening,overflow)=net.subtractingReportingOverflow(movement)
    return !overflow && opening >= -1_000_000_000_000 && opening <= 1_000_000_000_000 ? opening:nil
}
// Construct a complete, validated anchor before entering the atomic Store transaction.
// This changes only the selected account, never the operation history.
func finamiAnchoredAccount(_ account: Account, operations: [Operation], net: Int64, at: Date, estimated: Bool, now: Date = Date()) -> Account? {
    guard at <= now, let opening = finamiOpeningForAnchor(account: account, operations: operations, net: net, at: at) else { return nil }
    var updated = account
    updated.opening = opening
    updated.reconciliationDate = at
    updated.reconciliationNet = net
    updated.reconciliationEstimated = estimated
    return updated
}
/// How much an exchange takes above what the account has. A warning only: the record can be older than the balance.
func finamiExchangeShortfall(gross: Int64, balance: Int64) -> Int64? {
    let (rest, overflow) = gross.subtractingReportingOverflow(balance)
    return !overflow && gross > 0 && rest > 0 ? rest : nil
}
struct FinamiFXAmounts: Equatable {
    let grossUSD:Int64
    let feeUSD:Int64
    let receivedUAH:Int64
    var netUSD:Int64 {grossUSD-feeUSD}
    var rate:Decimal {Decimal(receivedUAH)/Decimal(netUSD)}
    init?(grossUSD:Int64,feeUSD:Int64,receivedUAH:Int64) {
        guard grossUSD>0, feeUSD>=0, feeUSD<grossUSD, receivedUAH>0, grossUSD<=1_000_000_000_000,receivedUAH<=1_000_000_000_000 else{return nil}
        self.grossUSD=grossUSD;self.feeUSD=feeUSD;self.receivedUAH=receivedUAH
    }
    func operations(source:Account,destination:Account,date:Date) -> [Operation]? {
        guard source.code=="USD",destination.code=="UAH",source.id != destination.id else{return nil}
        let rateText=finamiFXRateText(rate)
        guard fxRate(rateText) != nil else{return nil}
        var result=[Operation(kind:.transfer,amount:receivedUAH,date:date,category:"Без категорії",note:"Обмін валют",account:source.id,destination:destination.id,originalAmount:netUSD,originalCurrency:"USD",sourceMinor:netUSD,destinationMinor:receivedUAH,entryCurrency:"USD",exchangeRate:rateText)]
        if feeUSD>0,let converted=fxMinor(feeUSD,rate:rate),converted>0 {
            result.append(Operation(kind:.expense,amount:converted,date:date,category:"🏦 Комісії",note:"Комісія обміну",account:source.id,originalAmount:feeUSD,originalCurrency:"USD",sourceMinor:feeUSD,entryCurrency:"USD",exchangeRate:rateText))
        } else if feeUSD>0 {return nil}
        return result
    }
}
// Grouping requires explicit selection; preserve bank keys and source USD amount.
func finamiGroupedConversion(transfer:Operation, rows:[Operation], accounts:[Account], protected:Set<String>, calendar:Calendar = .current) -> Operation? {
    guard transfer.kind == .transfer, transfer.groupedBankParts == nil, transfer.destinationBankKey == nil,transfer.bankKey==nil, !protected.contains(transfer.id),
          accounts.first(where:{$0.id==transfer.account})?.code=="USD",accounts.first(where:{$0.id==transfer.destination})?.code=="UAH",
          let source=transfer.sourceMinor,source>0, !rows.isEmpty,Set(rows.map(\.id)).count==rows.count else{return nil}
    let targetIBAN=accounts.first(where:{$0.id==transfer.destination})?.statementIBAN
    var parts:[FinamiBankPart]=[],total:Int64=0
    for r in rows {
        guard r.id != transfer.id,!protected.contains(r.id),r.kind == .income || r.kind == .unclassifiedCredit || r.kind == .movementIn,
              (r.bankType ?? "").range(of:"повернення",options:.caseInsensitive)==nil, r.refundOriginalID==nil,
              targetIBAN == nil || r.statementIBAN == nil || r.statementIBAN == targetIBAN,
              let key=r.bankKey,!key.isEmpty,r.groupedBankParts==nil,r.destinationBankKey==nil,r.scanImageID==nil,r.destination.isEmpty,
              accounts.first(where:{$0.id==r.account})?.code=="UAH",(r.bankFee ?? 0)==0,r.signedNative>0,
              calendar.isDate(r.date,inSameDayAs:transfer.date) else{return nil}
        let (next,overflow)=total.addingReportingOverflow(r.signedNative);guard !overflow,next<=1_000_000_000_000 else{return nil};total=next
        parts.append(.init(key:key,date:r.date,amount:r.signedNative,note:r.note,importBatch:r.importBatch,sourceBank:r.sourceBank,originalAmount:r.originalAmount,originalCurrency:r.originalCurrency,postingDate:r.bankPostingDate))
    }
    guard Set(parts.map(\.key)).count==parts.count else{return nil}
    var result=transfer;result.amount=total;result.destinationMinor=total;result.originalAmount=source;result.originalCurrency="USD";result.entryCurrency="USD"
    result.exchangeRate=finamiFXRateText(Decimal(total)/Decimal(source))
    guard fxRate(result.exchangeRate ?? "") != nil else{return nil}
    result.groupedBankParts=parts.sorted{$0.date<$1.date};result.mergedImportBatches=Array(Set(parts.compactMap(\.importBatch))).sorted()
    return result
}
func finamiMoveStatementRows(_ operations:[Operation], ids:Set<String>, to:Account, accounts:[Account], protected:Set<String>) -> [Operation]? {
    guard !ids.isEmpty, to.code=="UAH",ids.isDisjoint(with:protected) else{return nil}
    let selected=operations.filter{ids.contains($0.id)}
    guard selected.count==ids.count,selected.allSatisfy({ o in o.kind != .transfer && o.bankKey != nil && o.destination.isEmpty && o.groupedBankParts==nil && (to.statementIBAN == nil || o.statementIBAN == nil || to.statementIBAN == o.statementIBAN) && accounts.first(where:{$0.id==o.account})?.code==to.code}) else{return nil}
    return operations.map { o in var result=o;if ids.contains(o.id){result.account=to.id};return result }
}
struct FinamiBalanceUndo: Codable {
    let before:[Operation]
    let after:[Operation]
    func restore(current:[Operation]) -> [Operation]? {current==after ? before:nil}
}

// View-local cache only. Live payload and history must match at commit.
struct FinamiBalanceUndoCache {
    private var payload: Data?
    private var decoded: FinamiBalanceUndo?
    mutating func refresh(_ data: Data?) {
        guard payload != data else { return }
        payload = data
        decoded = data.flatMap { try? JSONDecoder().decode(FinamiBalanceUndo.self, from: $0) }
    }
    func active(data: Data?, current: [Operation]) -> FinamiBalanceUndo? {
        guard payload == data, let decoded, decoded.restore(current: current) != nil else { return nil }
        return decoded
    }
}

/// An exchange after its two accounts have changed places: what was received is what leaves now, at the same rate.
func finamiSwappedExchange(received: Int64?, rate: Decimal?) -> (amount: Int64, rate: String)? {
    guard let received, received > 0, let rate, rate > 0 else { return nil }
    return (received, finamiFXRateText(rate))
}
func finamiFXRateText(_ rate:Decimal)->String {var input=rate;var rounded=Decimal();NSDecimalRound(&rounded,&input,8,.plain);return NSDecimalNumber(decimal:rounded).stringValue}

func finamiGroupedTransfersPreserved(before:[Operation],after:[Operation])->Bool {
    let grouped=before.filter{$0.groupedBankParts != nil}
    guard !grouped.isEmpty else{return true}
    let lookup=Dictionary(after.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
    return grouped.allSatisfy { old in
        guard var new=lookup[old.id] else{return false}
        new.note=old.note
        new.tags=old.tags
        return old==new
    }
}

// Only an explicitly confirmed manual adjustment equal to the already absorbed conversion difference is removable.
func finamiRedundantFXAdjustment(_ o:Operation,original:Operation,grouped:Operation,protected:Set<String>,calendar:Calendar = .current)->Bool {
    let difference=(original.destinationMinor ?? original.amount)-(grouped.destinationMinor ?? grouped.amount)
    return difference>0 && o.kind == .expense && o.account==original.destination && o.signedNative == -difference && o.bankKey==nil && o.sourceBank==nil && o.captureSource==nil && o.scanImageID==nil && !protected.contains(o.id) && abs(o.date.timeIntervalSince(original.date))<=36*3600
}

func finamiIsRefundCandidate(_ o:Operation)->Bool {
    o.kind == .refund || (o.kind == .unclassifiedCredit && (o.bankType ?? "").range(of:"повернення",options:.caseInsensitive) != nil)
}
// A malformed linked entry blocks its original, never a fabricated balance.
private func finamiRefundCapacityUsed(_ operations: [Operation], excluding: String) -> (used: [String: Int64], blocked: Set<String>) {
    var used: [String: Int64] = [:]
    var blocked = Set<String>()
    for operation in operations where operation.id != excluding {
        guard let id = operation.refundOriginalID, !blocked.contains(id) else { continue }
        let amount = operation.sourceMinor ?? operation.amount
        guard operation.kind == .refund || operation.isReimbursement,
              amount > 0, amount <= FinamiLedgerBounds.amountLimit else {
            blocked.insert(id); continue
        }
        let (sum, overflow) = (used[id] ?? 0).addingReportingOverflow(amount)
        guard !overflow, sum <= FinamiLedgerBounds.amountLimit else {
            blocked.insert(id); continue
        }
        used[id] = sum
    }
    return (used, blocked)
}
// Match and link only after user confirmation. This changes report categorization, never the ledger sign.
/// anyName: the person has asked for all purchases, because the bank names a refund in another way.
func finamiRefundChoices(_ refund:Operation,operations:[Operation],merchantKey:(String)->String,anyName:Bool = false)->[Operation] {
    let key = merchantKey(refund.note)
    let amount = refund.sourceMinor ?? refund.amount
    guard finamiIsRefundCandidate(refund), anyName || !key.isEmpty, amount > 0,
          amount <= FinamiLedgerBounds.amountLimit else { return [] }
    let capacity = finamiRefundCapacityUsed(operations, excluding: refund.id)
    return operations.filter { original in
        let total = original.sourceMinor ?? original.amount
        guard original.kind == .expense, original.id != refund.id,
              original.account == refund.account, original.date <= refund.date,
              anyName || merchantKey(original.note) == key, !capacity.blocked.contains(original.id),
              total > 0, total <= FinamiLedgerBounds.amountLimit, amount <= total else { return false }
        return (capacity.used[original.id] ?? 0) <= total - amount
    }.sorted { $0.date > $1.date }
}
// A compensation is a distinct incoming operation, not a new debit or bank refund.
// Require a same-currency UAH original, and share the cap with actual refunds.
func finamiCompensationChoices(_ receipt: Operation, operations: [Operation], accounts: [Account]) -> [Operation] {
    guard accounts.contains(where: { $0.id == receipt.account && $0.code == "UAH" }),
          receipt.amount > 0, receipt.amount <= FinamiLedgerBounds.amountLimit,
          (receipt.sourceMinor ?? receipt.amount) == receipt.amount else { return [] }
    let uah = Set(accounts.filter { $0.code == "UAH" }.map(\.id))
    let capacity = finamiRefundCapacityUsed(operations, excluding: receipt.id)
    return operations.filter { original in
        guard uah.contains(original.account), !capacity.blocked.contains(original.id),
              original.amount > 0, original.amount <= FinamiLedgerBounds.amountLimit,
              (original.sourceMinor ?? original.amount) == original.amount,
              finamiCanCompensate(receipt, original) else { return false }
        return (capacity.used[original.id] ?? 0) <= original.amount - receipt.amount
    }.sorted { $0.date > $1.date }
}
// Available is not necessarily the accounting balance: holds and reserved funds may differ.
// The caller must explicitly accept the estimate; a zero available amount is ambiguous.
func finamiEstimatedNetFromAvailable(_ available:Int64, limit:Int64) -> Int64? {
    guard available>0, available<=1_000_000_000_000, limit>=0, limit<=1_000_000_000_000 else{return nil}
    return available-limit
}

// Exact keys from an identified statement may repair an earlier wrong-account import.
// No amount/date-only guessing, no transfers, no linked records, no ambiguous keys.
func finamiStatementReassignments(_ batch:BankBatch,operations:[Operation],target:Account,accounts:[Account],protected:Set<String>) -> [String:String] {
    guard finamiStatementAccount(batch,accounts:accounts)==target.id,
          !finamiStatementConflict(batch,account:target,accounts:accounts) else{return [:]}
    let rows=Dictionary(grouping:batch.rows,by:\.key)
    var owners:[String:[Operation]]=[:]
    for o in operations {
        for key in [o.bankKey,o.destinationBankKey].compactMap({$0}) + (o.groupedBankParts ?? []).map(\.key) {owners[key,default:[]].append(o)}
    }
    let refundIDs=Set(operations.compactMap(\.refundOriginalID))
    var result:[String:String]=[:]
    for (_,same) in rows {
        guard same.count==1,let row=same.first,let matches=owners[row.key],matches.count==1,let o=matches.first,
              o.account != target.id,o.bankKey==row.key,o.kind != .transfer,o.kind != .refund,o.refundOriginalID==nil,
              o.destination.isEmpty,o.groupedBankParts==nil,o.destinationBankKey==nil,o.importBatch != nil,
              !protected.contains(o.id),!refundIDs.contains(o.id),o.signedNative==row.signed,
              o.statementIBAN==nil || (batch.statementIBAN != nil && o.statementIBAN==batch.statementIBAN),
              let old=accounts.first(where:{$0.id==o.account}),old.code==target.code,
              o.sourceBank.map({bankCanonicalName($0)==bankCanonicalName(row.source)})==true else{continue}
        result[row.id]=o.id
    }
    return result
}

/// The part of a split purchase that a refund of this sum most likely belongs to: the only one that costs exactly as much.
func finamiRefundPart(_ purchase: Operation, amount: Int64) -> String {
    let same = purchase.shares.filter { $0.amount == amount }
    return same.count == 1 ? same[0].category : purchase.category
}
/// A refund takes the category of its purchase. What it was before is kept, so a wrong link can be removed completely.
/// category: the part of a split purchase that the refund is for; nil is the main one.
func finamiLinkRefund(_ id: String, to purchaseID: String, category: String? = nil, in operations: inout [Operation]) -> Bool {
    guard let i = operations.firstIndex(where: { $0.id == id }), finamiIsRefundCandidate(operations[i]),
          let purchase = operations.first(where: { $0.id == purchaseID && $0.kind == .expense }),
          // Two returns can never give back more than the purchase cost.
          finamiRefundChoices(operations[i], operations: operations, merchantKey: { $0 }, anyName: true).contains(where: { $0.id == purchaseID }) else { return false }
    let part = category ?? purchase.category
    guard purchase.shares.contains(where: { $0.category == part }) else { return false }
    var o = operations[i]
    // From one purchase to another: the first state stays.
    if o.refundOriginalID == nil {
        o.refundPrior = FinamiRefundPrior(kind: o.kind, category: o.category, reviewed: o.classificationReviewed, linkedCategory: part)
    } else { o.refundPrior?.linkedCategory = part }
    o.kind = .refund
    o.category = part
    o.refundOriginalID = purchase.id
    o.classificationReviewed = true
    operations[i] = o
    return true
}
/// A type or category that the person has chosen after linking is kept. An older link has nothing to return to.
func finamiUnlinkRefund(_ id: String, in operations: inout [Operation]) -> Bool {
    guard let i = operations.firstIndex(where: { $0.id == id }), operations[i].refundOriginalID != nil else { return false }
    if let prior = operations[i].refundPrior, operations[i].kind == .refund, operations[i].category == prior.linkedCategory {
        operations[i].kind = prior.kind
        operations[i].category = prior.category
        operations[i].classificationReviewed = prior.reviewed
    }
    operations[i].refundOriginalID = nil
    operations[i].refundPrior = nil
    return true
}
