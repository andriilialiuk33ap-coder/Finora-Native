import SwiftUI
import PhotosUI
import Speech
import AVFoundation
import UserNotifications

// Presentation options are independent of the stored financial records.
private struct FinamiMaskKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var finamiMask: Bool { get { self[FinamiMaskKey.self] } set { self[FinamiMaskKey.self]=newValue } } }
/// The eight looks (owner, 2026-12-23). A stored name of an earlier design is not here and opens «Акцент»: `shown(_:)`.
enum FinamiDesign: String, CaseIterable, Identifiable {
    // 2026-12-20: one structure, four skins.
    case finamiAccent = "Finami Accent", finamiPremium = "Finami Premium", finamiHybrid = "Finami Hybrid", finamiNight = "Finami Night"
    // 2026-12-21: ChatGPT's four skins of the same structure, from its mock-up v9, on keys of their own.
    case gptAccent = "Finami GPT Accent", gptPremium = "Finami GPT Premium", gptHybrid = "Finami GPT Hybrid", gptNight = "Finami GPT Night"
    static let claudeLooks: [Self] = [.finamiAccent, .finamiPremium, .finamiHybrid, .finamiNight]
    static let gptLooks: [Self] = [.gptAccent, .gptPremium, .gptHybrid, .gptNight]
    static let looks: [Self] = claudeLooks + gptLooks
    static let readyLooks = looks.filter { FinamiDesignPolicy.readyLooks.contains($0.rawValue) }
    var title: String {
        switch self {
        case .finamiAccent: return "Акцент"
        case .finamiPremium: return "Premium"
        case .finamiHybrid: return "Hybrid"
        case .finamiNight: return "Нічний"
        case .gptAccent: return "Акцент 2"
        case .gptPremium: return "Premium 2"
        case .gptHybrid: return "Hybrid 2"
        case .gptNight: return "Нічний 2"
        }
    }
    var id: String { rawValue }
    var tint: Color {
        finamiAdaptivePaletteColor(light: FinamiStudioTokens.shown(rawValue, dark: false).accent, dark: FinamiStudioTokens.shown(rawValue, dark: true).accent)
    }
    var corner: CGFloat {
        switch self {
        case .finamiAccent, .finamiHybrid: return 20
        case .finamiPremium, .finamiNight: return 22
        case .gptAccent: return 19
        case .gptPremium: return 25
        case .gptHybrid: return 18
        case .gptNight: return 24
        }
    }
    var font: Font.Design { .default }
    /// nil follows the system.
    var scheme: ColorScheme? {
        switch self {
        case .finamiPremium, .finamiHybrid, .finamiNight, .gptNight: return .dark
        case .finamiAccent, .gptAccent, .gptPremium, .gptHybrid: return nil
        }
    }
    /// The theme this style is shown in for a stored mode («system», «light», «dark», «preset»); nil follows the system.
    func appliedScheme(mode: String?) -> ColorScheme? {
        finamiAppliedDark(mode: mode, styleDark: scheme.map { $0 == .dark }).map { $0 ? .dark : .light }
    }
    var description: String {
        switch self {
        case .finamiAccent: return "кольоровий акцент на кожному блоці"
        case .finamiPremium: return "чорний із золотом"
        case .finamiHybrid: return "графіт із синім акцентом"
        case .finamiNight: return "майже чорний, м'ятний акцент"
        case .gptAccent: return "білі картки, синій акцент"
        case .gptPremium: return "глибокий синій, кольорові картки"
        case .gptHybrid: return "напівпрозорі картки, фіолетовий"
        case .gptNight: return "майже чорний, м'ятний, картки"
        }
    }
}
enum FinamiCardTemplate: String, CaseIterable, Identifiable {
    case automatic = "За дизайном", gradient = "Gradient", minimal = "Minimal", glass = "Glass", soft = "Soft", bank = "Bank", neon = "Neon", stripe = "Stripe", compact = "Compact", illustrated = "Illustrated", premium = "Premium"
    var id:String { rawValue }
}
extension FinamiCardTemplate {
    var title: String {
        switch self {
        case .automatic: return "За дизайном"
        case .gradient: return "Градієнт"
        case .minimal: return "Мінімальний"
        case .glass: return "Скло"
        case .soft: return "М’який"
        case .bank: return "Банківський"
        case .neon: return "Неоновий"
        case .stripe: return "Смуга"
        case .compact: return "Компактний"
        case .illustrated: return "Ілюстрований"
        case .premium: return "Преміальний"
        }
    }
}
struct FinamiCardStyle: ViewModifier {
    @EnvironmentObject var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var tint: Color
    var template: String? = nil
    func body(content: Content) -> some View {
        let design = FinamiDesign.shown(s.db.preferences?.design)
        let style = FinamiCardTemplate(rawValue:template ?? s.db.preferences?.cardTemplate ?? "За дизайном") ?? .automatic
        let radius: CGFloat = s.db.preferences?.designRadius.map { CGFloat(FinamiDesignPolicy.radius($0)) } ?? (style == .minimal ? 8 : style == .compact ? 12 : design.corner)
        let economical = s.db.preferences?.designLowEffects == true
        let accent = finamiDesignAccent(s.db.preferences?.designAccent) ?? design.tint
        let base = finamiDesignSurface(design, scheme: scheme)
        let glass = style == .glass
        let gradient = [.gradient,.premium,.bank,.illustrated].contains(style)
        content.background {
            ZStack(alignment:.leading) {
                RoundedRectangle(cornerRadius:radius).fill(base)
                if glass && !reduceTransparency && !economical { RoundedRectangle(cornerRadius:radius).fill(.regularMaterial) }
                if economical && style != .automatic && (gradient || glass) { RoundedRectangle(cornerRadius:radius).fill(accent.opacity(style == .premium ? 0.19 : style == .glass ? 0.06 : 0.13)) }
                if !economical && (gradient || glass) { RoundedRectangle(cornerRadius:radius).fill(LinearGradient(colors:[accent.opacity(style == .premium ? 0.29 : style == .bank ? 0.21 : style == .gradient ? 0.25 : 0.13),accent.opacity(0.015)],startPoint:.topLeading,endPoint:.bottomTrailing)) }
                if style == .illustrated { Circle().strokeBorder(accent.opacity(0.22),lineWidth:16).frame(width:100,height:100).frame(maxWidth:.infinity,alignment:.trailing).offset(x:25,y:-24).accessibilityHidden(true) }
                if style == .bank { Capsule().fill(accent.opacity(0.6)).frame(width:28,height:3).frame(maxHeight:.infinity,alignment:.top).padding(10) }
                if style == .soft { RoundedRectangle(cornerRadius:radius).fill(accent.opacity(0.07)) }
                if style == .stripe { Capsule().fill(accent).frame(width:3).padding(.vertical,10) }
            }
        }.clipShape(RoundedRectangle(cornerRadius:radius))
         .overlay { RoundedRectangle(cornerRadius:radius).strokeBorder(style == .neon ? accent.opacity(0.72) : style == .premium ? accent.opacity(0.42) : style == .compact ? accent.opacity(0.22) : style == .minimal ? Color.primary.opacity(0.035) : Color.primary.opacity(0.07),lineWidth:1).allowsHitTesting(false) }
    }
}
// Original local vector illustrations, not remote images. No network required.
struct FinamiArt: View {
    var icon:String; var tint:Color; var size:CGFloat = 68
    var body:some View {
        ZStack {
            Circle().fill(tint.opacity(0.09)).frame(width:size,height:size)
            RoundedRectangle(cornerRadius:size*0.26).fill(tint.opacity(0.08)).frame(width:size*0.76,height:size*0.76)
            RoundedRectangle(cornerRadius:size*0.22).fill(LinearGradient(colors:[tint.opacity(0.44),tint.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing)).frame(width:size*0.67,height:size*0.67).rotationEffect(.degrees(-13))
            Image(systemName:icon).font(.system(size:size*0.36,weight:.semibold)).foregroundStyle(tint)
            
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
struct FinamiMetric: View {
    var title:String; var value:String; var tint:Color = .primary
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text(value).font(.system(.title2, design: .default).weight(.semibold)).monospacedDigit().foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct FinamiCreditSummary: View {
    @EnvironmentObject var s:Store
    @Environment(\.finamiMask) private var masked
    var showLimit:Bool; var showUsed:Bool; var showAvailable:Bool
    var dashboardSize: DashboardSize? = nil
    var body:some View { VStack(alignment:.leading,spacing:dashboardSize == .small ? 5 : dashboardSize == .large ? 16 : 10) {
        if dashboardSize == nil || dashboardSize == .large { HStack { Text("Кредитні кошти").font(.headline); Spacer(); FinamiArt(icon:"creditcard.fill",tint:.blue,size:56) } }
        if showLimit { metric("Загальний кредитний ліміт",s.totalCreditLimit,.primary) }
        if showUsed { metric("Використано кредиту",s.totalCreditUsed,.orange) }
        if showAvailable { metric("Доступний кредит",s.totalAvailableCredit,.teal) }
        if !showLimit && !showUsed && !showAvailable { Text("Усі показники приховано").font(.caption) }
        if dashboardSize != .small { Text("Кредит не входить до власних коштів.").font(.caption).foregroundStyle(.secondary) }
    }.padding(dashboardSize == .small ? 5 : dashboardSize == .large ? 20 : 14).frame(maxWidth:.infinity,alignment:.leading).modifier(FinamiCardStyle(tint:.blue)) }
    func metric(_ name:String,_ amount:Int64,_ color:Color)->some View { FinamiMetric(title:name,value:masked || s.privacyPolicy.masksBalanceTotals ? "••••" : s.creditTotalsNeedRate ? Store.needsRateText : s.displayed(amount),tint:color).padding(dashboardSize == .small ? 5 : dashboardSize == .large ? 14 : 9).background(color.opacity(0.07),in:RoundedRectangle(cornerRadius:14)) }
}
struct FinamiField: View {
    let title: String; @Binding var text: String; let keyboard: UIKeyboardType; let hidden: Bool
    // While amounts are hidden, a saved sum is «••••». A touch starts a new number; the saved text returns if nothing is typed.
    @State private var typing = false
    @State private var replacing = false
    @State private var typed = ""
    @State private var saved = ""
    @FocusState private var focused: Bool
    init(_ title: String, text: Binding<String>, keyboard: UIKeyboardType = .default, hidden: Bool = false) {
        self.title = title; self._text = text; self.keyboard = keyboard; self.hidden = hidden
    }
    private var entry: Binding<String> {
        replacing ? Binding(get: { typed }, set: { typed = $0; text = FinamiHiddenText.result(typed: $0, saved: saved) }) : $text
    }
    private func finish() { typing = false; replacing = false; typed = ""; saved = "" }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            if FinamiHiddenText.conceals(hidden: hidden, typing: typing, text: text) {
                Button { saved = text; typed = ""; replacing = true; typing = true; DispatchQueue.main.async { focused = true } } label: {
                    HStack { Text("••••"); Spacer(); Text("Ввести нову").font(.caption).foregroundStyle(Color.accentColor) }
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.borderless).foregroundStyle(.primary).accessibilityLabel(title + ": приховано").accessibilityHint("Ввести нове значення")
            } else {
                HStack {
                    TextField(replacing ? "Нове значення" : title, text: entry).keyboardType(keyboard).focused($focused).accessibilityLabel(title)
                    if !entry.wrappedValue.isEmpty {
                        Button { entry.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(minWidth: 44, minHeight: 44) }
                            .buttonStyle(.borderless).accessibilityLabel("Очистити: " + title)
                    }
                }
                if replacing && typed.isEmpty { Text("Порожнє поле залишить усе як було.").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .onChange(of: focused) { now in if now { typing = true } else { finish() } }
        .onChange(of: hidden) { _ in finish() }
    }
}

struct FinamiHelp:View {
    var body:some View { FinamiList {
        FinamiScreenIntro(title: "Як користуватися Finami", detail: "Короткі інструкції та переходи до потрібних налаштувань.", icon: "book")
        Section("Перші кроки") { Label("1. Створи рахунки та введи власні кошти або кредитний борг.",systemImage:"wallet.pass");Label("2. Додай операцію вручну або імпортуй виписку.",systemImage:"plus.circle");Label("3. Налаштуй блоки огляду, видимість сум і дизайн.",systemImage:"slider.horizontal.3");Label("4. Відкрий календар, обери платіж і додай нагадування в деталях.",systemImage:"calendar") }
        Section("Автоматизація — покроково") {NavigationLink {AutomationCenter()} label:{Label("Центр автоматизації та інструкції",systemImage:"bolt.fill")};NavigationLink {BankCenter()} label:{Label("Імпорт виписок і банки",systemImage:"building.columns")}}
        Section("Finami Scan") { NavigationLink { FinamiScanView() } label: { Label("Імпорт зі скриншотів", systemImage: "doc.viewfinder") }; Text("1. Зроби скриншот операції або розстрочки в банку. 2. Обери тип та фото. 3. Перевір суми, дати, рахунок і дублікати. 4. Підтвердь імпорт. Для оновлення розстрочки обери існуючий договір.") }
        Section("Налаштування та планування") {
            NavigationLink("Змінити оформлення") { FinamiLookGallery() }
            NavigationLink("Додати нагадування") { ReminderList() }
            NavigationLink("Календар платежів") { CalendarView() }
            NavigationLink("Звірити рахунки") { FinamiReconciliation() }
            NavigationLink("Стан даних та застосунку") { FinamiHealthView() }
        }
        Section("Безпека") {NavigationLink("Захист та резервні копії") { Settings() };Text("Перед оновленням експортуй там JSON. Не видаляй старий застосунок, якщо хочеш зберегти його дані.");Text("Режим приватності приховує суми на огляді та основних екранах; це не шифрування.")}
    }.finamiPage().navigationTitle("Допомога") }
}

// Native Ukrainian speech recognition; user reviews the draft before saving.
@MainActor final class FinamiSpeech:ObservableObject {
    @Published var text=""; @Published var recording=false; @Published var message=""
    private let audio=AVAudioEngine();private var request:SFSpeechAudioBufferRecognitionRequest?;private var task:SFSpeechRecognitionTask?
    private var installedTap=false
    private var generation=UUID()
    private var starting=false
    func start() async {
        guard !recording && !starting else{return}
        starting=true;let token=UUID();generation=token
        defer { if generation==token { starting=false } }
        let auth=await withCheckedContinuation { (continuation:CheckedContinuation<SFSpeechRecognizerAuthorizationStatus,Never>) in SFSpeechRecognizer.requestAuthorization {continuation.resume(returning:$0)} }
        guard !Task.isCancelled && generation==token else{return}
        guard auth == .authorized else {message="Дозволь розпізнавання мовлення в налаштуваннях iPhone.";return}
        let allowed=await withCheckedContinuation { (continuation:CheckedContinuation<Bool,Never>) in AVAudioSession.sharedInstance().requestRecordPermission{continuation.resume(returning:$0)} }
        guard !Task.isCancelled && generation==token else{return}
        guard allowed else {message="Дозволь мікрофон.";return}
        guard let recognizer=SFSpeechRecognizer(locale:Locale(identifier:"uk-UA")),recognizer.isAvailable else {message="Українське розпізнавання зараз недоступне. Введи текст вручну.";return}
        do { let session=AVAudioSession.sharedInstance();try session.setCategory(.record,mode:.measurement,options:[]);try session.setActive(true)
            let req=SFSpeechAudioBufferRecognitionRequest();req.shouldReportPartialResults=true;req.requiresOnDeviceRecognition=recognizer.supportsOnDeviceRecognition;request=req
            let input=audio.inputNode;let format=input.outputFormat(forBus:0);guard format.sampleRate>0,format.channelCount>0 else {message="Мікрофон недоступний";stop();return}
            input.installTap(onBus:0,bufferSize:1024,format:format){buffer,_ in req.append(buffer)};installedTap=true;audio.prepare();try audio.start();recording=true;message=""
            task=recognizer.recognitionTask(with:req){[weak self] result,error in Task { @MainActor in guard let self=self,self.generation==token else{return};if let result=result{self.text=result.bestTranscription.formattedString};if error != nil || result?.isFinal == true {self.stop()} }}
        } catch {message=error.localizedDescription;stop()}
    }
    func stop(){generation=UUID();starting=false;if audio.isRunning{audio.stop()};if installedTap{audio.inputNode.removeTap(onBus:0);installedTap=false};request?.endAudio();task?.cancel();task=nil;request=nil;recording=false;try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
}
struct FinamiVoice:View {
    @EnvironmentObject var s:Store;@StateObject private var speech=FinamiSpeech();@State private var draft:Operation?
    @State private var started = false
    @Environment(\.dismiss) private var dismiss
    var body:some View { FinamiForm { Section {if s.db.preferences?.voiceHideHint != true { HStack(alignment:.top) { Text("Скажи, наприклад: витратив 450 гривень в АТБ.").font(.subheadline); Button { s.changeAppearance { p in p.voiceHideHint=true } } label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.borderless).accessibilityLabel("Приховати підказку") } } else { Button("Показати підказку") { s.changeAppearance { p in p.voiceHideHint=false } } };Button {if speech.recording{speech.stop()}else{Task{await speech.start()}}} label:{Label(speech.recording ? "Зупинити" : "Почати запис",systemImage:speech.recording ? "stop.circle.fill" : "mic.fill")};if !speech.message.isEmpty {Text(speech.message).foregroundStyle(Color.finamiWarning)};TextEditor(text:$speech.text).frame(minHeight:100);Text("Якщо локальне розпізнавання недоступне, Apple може обробляти мовлення онлайн.").font(.caption)};Button("Підготувати операцію") {speech.stop();let note=speech.text;let kind=finamiVoiceKind(note);let amount=finamiVoiceAmount(note) ?? 0;let account=s.db.accounts.first(where:{!$0.name.isEmpty && $0.code=="UAH" && note.localizedCaseInsensitiveContains($0.name)})?.id ?? s.db.accounts.first(where:{$0.code=="UAH"})?.id ?? cash;draft=Operation(kind:kind,amount:amount,category:s.smartCategory(note, kind: kind),note:note,account:account)}.disabled(speech.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty) }.finamiPage().navigationTitle("Голосовий запис").sheet(item:$draft){OpEditor(.new($0))}.finamiInSheet("Закрити"){speech.stop();dismiss()}.task { if !started { started=true;await speech.start() } }.onDisappear{speech.stop()} }
}

struct FinamiBlockSettings:View {
    @EnvironmentObject var s:Store
    var id:String
    var item:DashboardItem? { DashboardItem.resolved(id, in: s.db.dashboard) }
    func edit(_ update:(inout DashboardItem)->Void){s.change{d in var all=DashboardItem.merged(d.dashboard);if let i=all.firstIndex(where:{$0.id==id}){update(&all[i])};d.dashboard=all}}
    var body:some View { FinamiForm {
        if let item=item {
            Picker("Розмір блоку", selection: Binding(get: { self.item?.size ?? .medium }, set: { v in edit { $0.size = v } })) { ForEach(DashboardSize.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            Toggle("Приховувати суми",isOn:Binding(get:{self.item?.hideAmounts ?? false},set:{v in edit{$0.hideAmounts=v}}))
            Picker("Шаблон",selection:Binding(get:{self.item?.template ?? ""},set:{v in edit{$0.template=v.isEmpty ? nil : v}})){Text("Загальний стиль").tag("");ForEach(FinamiCardTemplate.allCases){Text($0.title).tag($0.rawValue)}}
            Picker("Колір блоку",selection:Binding(get:{self.item?.accentName ?? ""},set:{v in edit{$0.accentName=v.isEmpty ? nil : v}})) { Text("За дизайном").tag(""); ForEach(IzanamiTheme.all) { theme in Text(theme.name).tag(theme.name) } }
            if item.kind == .accounts { NavigationLink("Оформлення та порядок рахунків") { FinamiHomeAccountsSettings() } }
            if item.kind == .creditPortfolio {
                Toggle("Сумарний ліміт",isOn:Binding(get:{self.item?.showLimit ?? true},set:{v in edit{$0.showLimit=v}}))
                Toggle("Використано",isOn:Binding(get:{self.item?.showUsed ?? true},set:{v in edit{$0.showUsed=v}}))
                Toggle("Доступно",isOn:Binding(get:{self.item?.showAvailable ?? true},set:{v in edit{$0.showAvailable=v}}))
            }
            if item.kind == .obligations {
                Toggle("Показувати залишок",isOn:Binding(get:{self.item?.showPaymentRemaining ?? true},set:{v in edit{$0.showPaymentRemaining=v}}))
                Toggle("Показувати дату",isOn:Binding(get:{self.item?.showPaymentDate ?? true},set:{v in edit{$0.showPaymentDate=v}}))
                Toggle("Показувати зображення",isOn:Binding(get:{self.item?.showPaymentImage ?? true},set:{v in edit{$0.showPaymentImage=v}}))
            }
            if [.installments, .subscriptions, .recurring].contains(item.kind) {
                Picker("Кількість записів", selection: Binding(get:{self.item?.categoryCount ?? (item.size == .small ? 1 : item.size == .large ? 6 : 3)},set:{v in edit{$0.categoryCount=v}})) { ForEach([1,2,3,4,5,6,10,20],id:\.self){Text("\($0)").tag($0)} }
                Toggle("Показувати дату",isOn:Binding(get:{self.item?.showPaymentDate ?? true},set:{v in edit{$0.showPaymentDate=v}}))
                Toggle("Показувати загальну суму",isOn:Binding(get:{self.item?.showPaymentTotal ?? true},set:{v in edit{$0.showPaymentTotal=v}}))
                Toggle("Показувати назви платежів",isOn:Binding(get:{self.item?.showPaymentNames ?? true},set:{v in edit{$0.showPaymentNames=v}}))
                if item.kind == .installments { Toggle("Залишок замість планових платежів",isOn:Binding(get:{self.item?.showPaymentRemaining ?? true},set:{v in edit{$0.showPaymentRemaining=v}})) }
            }
            if item.kind == .categories {
                Picker("Кількість категорій",selection:Binding(get:{self.item?.categoryCount ?? 10},set:{v in edit{$0.categoryCount=v}})){ForEach([3,4,5,10,15,30],id:\.self){Text("Топ \($0)").tag($0)}}
                Toggle("Усі категорії",isOn:Binding(get:{self.item?.categorySelection==nil},set:{v in edit{$0.categorySelection=v ? nil : s.db.expenseCategories}}))
                if item.categorySelection != nil {ForEach(s.db.expenseCategories,id:\.self){c in Toggle(c,isOn:Binding(get:{self.item?.categorySelection?.contains(c) ?? false},set:{v in edit{row in var all=row.categorySelection ?? [];all.removeAll{$0==c};if v{all.append(c)};row.categorySelection=all}}))}}
            }
            Section("Перегляд") {DashboardTile(item:item,date:Date())}
        }
    }.finamiPage().navigationTitle("Налаштування блоку") }
}
