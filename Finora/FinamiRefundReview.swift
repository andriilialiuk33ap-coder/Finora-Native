import SwiftUI
struct FinamiRefundReview:View {
    @EnvironmentObject private var s:Store
    @State private var refundID=""
    @State private var purchaseID=""
    @State private var saving=false
    @State private var part=""
    @State private var confirm=false
    @State private var showAll=false
    private var refunds:[Operation] {s.db.operations.filter{finamiIsRefundCandidate($0)}.sorted{$0.date>$1.date}}
    private var refund:Operation? {refunds.first{$0.id==refundID}}
    private var purchases:[Operation] {guard let r=refund else{return []};return finamiRefundChoices(r,operations:s.db.operations,merchantKey:finamiMerchantKey,anyName: showAll)}
    var body:some View {FinamiList {
        Section("Повернення") {Picker("Операція",selection:$refundID){Text("Обрати").tag("");ForEach(refunds){r in Text(r.date.formatted(FinamiDateText.day)+" · "+(s.operationAmountsMasked(r) ? "••••" : s.visibleMoney(r.amount))+" · "+finamiMerchantDisplay(r.note)).tag(r.id)}};Text("Зв’язок змінює категорію та звіт, але не додає кошти повторно. Перевір покупку за випискою.").font(.caption)}
        if let r=refund {Section("Покупка") {
            if let id=r.refundOriginalID {Text("Пов’язано: "+(s.db.operations.first{$0.id==id}?.note ?? "Покупка"));Button("Відв’язати"){saving=s.startSaving({d in _ = finamiUnlinkRefund(r.id,in:&d.operations)}){_ in saving=false}}}
            else {
                Toggle("Показати всі покупки",isOn:$showAll).accessibilityIdentifier("qa.refund.all")
                Text(showAll ? "Усі покупки цього рахунку до дня повернення, не менші за суму повернення." : purchases.isEmpty ? "Покупок із такою самою назвою не знайдено." : "Покупки з такою самою назвою.").font(.caption).foregroundStyle(.secondary)
                Picker("Зіставити",selection:$purchaseID){Text("Обрати").tag("");ForEach(purchases){p in Text(p.date.formatted(FinamiDateText.day)+" · "+(s.operationAmountsMasked(p) ? "••••" : s.visibleMoney(p.amount))+" · "+p.category).tag(p.id)}};if let p=purchases.first(where:{$0.id==purchaseID}), !p.splitParts.isEmpty {
                    Picker("За яку частину покупки",selection:$part){ForEach(p.shares,id:\.category){Text($0.category).tag($0.category)}}.accessibilityIdentifier("qa.refund.part")
                }
                Button("Підтвердити повернення"){confirm=true}.disabled(purchaseID.isEmpty || !purchases.contains{$0.id==purchaseID});if purchases.isEmpty {Text("Не знайдено достатньо схожих покупок. Перевір рахунок та продавця.").font(.caption)}}
        }}
    }.finamiSaving(saving).finamiPage().navigationTitle("Повернення покупок").onChange(of:refundID){_ in purchaseID="";showAll=false}.onChange(of:showAll){_ in purchaseID=""}.onChange(of:purchaseID){id in part=purchases.first{$0.id==id}.map{finamiRefundPart($0,amount:refund?.amount ?? 0)} ?? ""}.confirmationDialog("Пов’язати повернення з покупкою?",isPresented:$confirm){Button("Пов’язати"){link()}}}
    private func link(){guard let r=refund,let p=purchases.first(where:{$0.id==purchaseID}) else{return};saving=s.startSaving({d in _ = finamiLinkRefund(r.id,to:p.id,category:part.isEmpty ? nil:part,in:&d.operations)}){saved in saving=false;if saved {purchaseID=""}}}
}
