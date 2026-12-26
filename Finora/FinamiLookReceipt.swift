import SwiftUI
import PhotosUI
import AVFoundation

// Ф3 (owner, 2026-12-26): the photo of a receipt beside the sum in the window of one operation. The file lies with the
// screenshots, outside the ledger, and goes into every backup. A receipt shows the sum, so hidden sums hide it too.

extension Store {
    /// A smaller copy of the chosen photo, still readable. nil: nothing was saved, and `error` says why.
    func saveReceipt(_ data: Data, for operation: Operation) async -> Operation? {
        guard let jpeg = await Task.detached(priority: .userInitiated, operation: { finamiThumbnailJPEG(data, maxPixels: 1_400) }).value else {
            error = "Не вдалося обробити фото."
            return nil
        }
        do {
            let photo = FinamiReceiptPhoto(id: "receipt-" + UUID().uuidString, hash: try stageScanImage(jpeg))
            return await changeReceipt(photo, for: operation)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }
    func changeReceipt(_ photo: FinamiReceiptPhoto?, for operation: Operation) async -> Operation? {
        let saved = await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
            if !perform(.saveReceipt(photo, FinamiEditConflictGuard(saved: operation)), completion: { answer.resume(returning: $0) }) { answer.resume(returning: false) }
        }
        return saved ? db.operations.first { $0.id == operation.id } : nil
    }
}

/// Where a photo of a receipt comes from: the camera or the gallery. Without a camera the gallery opens at once.
@MainActor private struct FinamiReceiptSource: ViewModifier {
    @EnvironmentObject private var s: Store
    @Environment(\.openURL) private var openURL
    @Binding var asking: Bool
    let picked: (Data) -> Void
    @State private var choosing = false
    @State private var item: PhotosPickerItem?
    @State private var camera = false
    @State private var denied = false
    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    private func openCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: camera = true
        case .notDetermined: Task { @MainActor in if await AVCaptureDevice.requestAccess(for: .video) { camera = true } }
        default: denied = true
        }
    }
    func body(content: Content) -> some View {
        content
            .onChange(of: asking) { value in if value && !hasCamera { asking = false; choosing = true } }
            .confirmationDialog("Фото чека", isPresented: Binding(get: { asking && hasCamera }, set: { asking = $0 }), titleVisibility: .visible) {
                Button("Зняти камерою") { openCamera() }
                Button("Вибрати з галереї") { choosing = true }
                Button("Скасувати", role: .cancel) {}
            }
            .photosPicker(isPresented: $choosing, selection: $item, matching: .images)
            .onChange(of: item) { chosen in
                guard let chosen else { return }
                Task { @MainActor in
                    let data = try? await chosen.loadTransferable(type: Data.self)
                    item = nil
                    if let data { picked(data) } else { s.error = "Не вдалося обробити фото." }
                }
            }
            .fullScreenCover(isPresented: $camera) {
                FinamiReceiptCamera { data in
                    camera = false
                    if let data { picked(data) }
                }.ignoresSafeArea()
            }
            .alert("Немає доступу до камери", isPresented: $denied) {
                Button("Відкрити налаштування") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Скасувати", role: .cancel) {}
            } message: { Text("Дозволь камеру для Finami в налаштуваннях iPhone або вибери фото з галереї.") }
    }
}
/// The camera of the system. The photo goes only to the operation, not to the gallery. nil: cancelled.
private struct FinamiReceiptCamera: UIViewControllerRepresentable {
    let done: (Data?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let done: (Data?) -> Void
        init(_ done: @escaping (Data?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

struct FinamiLookReceiptTile: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let operation: Operation
    let hidden: Bool
    /// The record with its new photo.
    let changed: (Operation) -> Void
    @State private var choosing = false
    @State private var saving = false
    @State private var image: UIImage?
    @State private var missing = false

    private func paper<Content: View>(dashed: Bool = false, @ViewBuilder _ content: () -> Content) -> some View {
        content().frame(width: 48, height: 62)
            .background(dashed ? Color.clear : look.control, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay { if dashed { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(look.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) } }
    }
    private func caption(_ text: String) -> some View { Text(text).font(.caption).foregroundStyle(look.muted) }

    @ViewBuilder private var photo: some View {
        if hidden { Image(systemName: "eye.slash").foregroundStyle(look.muted) }
        else if let image { Image(uiImage: image).resizable().scaledToFill() }
        else if missing { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(look.muted) }
        else { ProgressView() }
    }
    var body: some View {
        Group {
            if saving { VStack(spacing: 4) { paper { ProgressView() }; caption("чек") }.accessibilityElement(children: .ignore).accessibilityLabel("Фото чека зберігається") }
            else if operation.receiptID != nil {
                NavigationLink { FinamiLookReceiptPage(operationID: operation.id, hidden: hidden, changed: changed) } label: {
                    VStack(spacing: 4) { paper { photo }.rotationEffect(.degrees(4)); caption("чек") }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(hidden)
                    .accessibilityLabel(hidden ? "Фото чека приховано" : "Фото чека").accessibilityIdentifier("qa.look.receipt.open")
            } else {
                Button { choosing = true } label: {
                    paper(dashed: true) {
                        VStack(spacing: 3) { Image(systemName: "plus").font(.headline); Text("чек").font(.caption) }.foregroundStyle(look.accent)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Додати фото чека").accessibilityIdentifier("qa.look.receipt.add")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .modifier(FinamiReceiptSource(asking: $choosing) { data in
            guard !saving else { return }
            saving = true
            Task { @MainActor in
                if let saved = await s.saveReceipt(data, for: operation) { changed(saved) }
                saving = false
            }
        })
        .task(id: operation.receiptID) {
            image = nil; missing = false
            guard let id = operation.receiptID else { return }
            image = s.scanImageData(id).flatMap { FinamiImageCache.shared.image($0) }
            missing = image == nil
        }
    }
}

/// The whole receipt. A double tap makes it larger.
struct FinamiLookReceiptPage: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.finamiLook) private var look
    let operationID: String
    let hidden: Bool
    let changed: (Operation) -> Void
    @State private var image: UIImage?
    @State private var missing = false
    @State private var large = false
    @State private var choosing = false
    @State private var saving = false
    @State private var confirm = false

    private var operation: Operation? { s.db.operations.first { $0.id == operationID } }
    private func change(_ work: @escaping @MainActor (Operation) async -> Operation?, then: @escaping @MainActor () -> Void = {}) {
        guard let operation, !saving else { return }
        saving = true
        Task { @MainActor in
            let saved = await work(operation)
            saving = false
            if let saved { changed(saved); then() }
        }
    }
    @ViewBuilder private var content: some View {
        if hidden || s.privateAmounts { FinamiLookEmpty(text: "Суми приховано, тому чек теж закрито.", icon: "eye.slash").padding(16) }
        else if let image {
            GeometryReader { box in
                ScrollView([.horizontal, .vertical]) {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: max(1, box.size.width * (large ? 2.5 : 1)))
                        .frame(minHeight: box.size.height)
                        .onTapGesture(count: 2) { large.toggle() }
                        .accessibilityLabel("Фото чека").accessibilityAction(named: large ? "Зменшити" : "Збільшити") { large.toggle() }
                }
            }
        }
        else if missing { FinamiLookEmpty(text: "Файл фото не знайдено. Заміни або видали фото.", icon: "photo.badge.exclamationmark").padding(16) }
        else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
    }
    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FinamiLookButtons {
                    Button("Замінити") { choosing = true }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.look.receipt.replace")
                    Button("Видалити фото", role: .destructive) { confirm = true }.buttonStyle(FinamiLookButtonStyle(role: .danger)).accessibilityIdentifier("qa.look.receipt.remove")
                }.disabled(saving || operation == nil).padding(16).background(look.sheet)
            }
            .background(look.sheet.ignoresSafeArea())
            .finamiPage().navigationTitle("Чек").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .finamiSaving(saving)
            .confirmationDialog("Видалити фото чека?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Видалити", role: .destructive) { change({ await s.changeReceipt(nil, for: $0) }) { dismiss() } }
                Button("Скасувати", role: .cancel) {}
            } message: { Text("Операція й сума лишаться.") }
            .modifier(FinamiReceiptSource(asking: $choosing) { data in change { await s.saveReceipt(data, for: $0) } })
            .task(id: operation?.receiptID) {
                image = nil; missing = false; large = false
                guard let id = operation?.receiptID else { return }
                image = s.scanImageData(id).flatMap { UIImage(data: $0) }
                missing = image == nil
            }
    }
}
