import Foundation

struct FinamiExchangeRecord: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var kind = "income"
  var date = Date()
  var units: Int64 = 0
  var fee: Int64 = 0
  var feeIncluded = true
  var orderUAH: Int64 = 0
  var receivedUAH: Int64 = 0
  var rate = ""
  var note = ""
  var linkedReceiptIDs: [String]? = nil
}
// Expected money for Cash Flow only. It is never an operation and never changes a balance.
struct FinamiExpectedIncome: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var name = ""
  var amount: Int64 = 0
  // The first date. A monthly income keeps its day, also after a shorter month.
  var date = Date()
  var monthly = false
}
struct FinamiPartnerGroup: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var name = ""
  var limit: Int64 = 0
  var prepaid: Int64 = 0
  var obligationIDs: [String] = []
}
