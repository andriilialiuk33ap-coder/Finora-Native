import Foundation

/// What the review of a screenshot asks about the journal: is this line already saved, is there the same sum that day, what
/// else came in that day. It is prepared once for a version of the journal, because the review asks on every redraw.
struct FinamiScanJournal {
    private struct Sum: Hashable { let account: String; let signed: Int64 }
    private var fingerprints: Set<String> = []
    private var sums: [Sum: [Date]] = [:]
    private var received: [String: [Operation]] = [:]

    init(_ operations: [Operation]) {
        for o in operations {
            if let id = o.scanFingerprint { fingerprints.insert(id) }
            sums[Sum(account: o.account, signed: o.signedNative), default: []].append(o.date)
            // A transfer is money received on its second account.
            if o.kind == .transfer, o.destination != o.account {
                sums[Sum(account: o.destination, signed: o.destinationMinor ?? o.amount), default: []].append(o.date)
            }
            if o.kind.incoming { received[o.account, default: []].append(o) }
        }
    }
    func saved(_ fingerprint: String) -> Bool { fingerprints.contains(fingerprint) }
    func hasSame(account: String, signed: Int64, date: Date) -> Bool {
        (sums[Sum(account: account, signed: signed)] ?? []).contains {
            FinamiScanParser.samePayment(account: account, signed: signed, date: date, otherAccount: account, otherSigned: signed, otherDate: $0)
        }
    }
    func parts(of minor: Int64, account: String, date: Date) -> [Operation] {
        finamiOrderParts(of: minor, account: account, date: date, in: received[account] ?? [])
    }
}
