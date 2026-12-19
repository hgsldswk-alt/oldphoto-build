import AVFoundation
import PhotosUI
import SwiftUI

struct DetailView: View {
    let id: UUID
    let upgrade: () -> Void
    let premium: PremiumRequest
    @EnvironmentObject private var model: Model
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var share: SharePayload?
    @State private var editor: Editor?
    @State private var position = 0.50
    @State private var originalOnly = false
    @State private var strength = 0.0
    @State private var confirmDelete = false
    @State private var sharing = false
    @State private var renderedDemo = false
    @State private var colorPreview: PremiumUse?
    @State private var backPreview: PremiumUse?
    @State private var enlarged: EnlargedResult?
    @State private var enlarging = false
    @State private var upgradeAfterEditor = false

    private enum Editor: String, Identifiable {
        case corners, date, place, people, note, back, readBack
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if let item = model.scan(id), let archive = model.archive {
                ScrollView {
                    VStack(spacing: 12) {
                        comparator(item, archive: archive)
                        restorePanel(item)
                        info(item, archive: archive)
                    }.padding(.horizontal, 16).padding(.vertical, 8)
                }
                .safeAreaInset(edge: .bottom) { footer(item) }
                .navigationTitle(title(item)).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { actions(item) }
                }
                .sheet(item: $editor, onDismiss: {
                    backPreview = nil
                    if upgradeAfterEditor {
                        upgradeAfterEditor = false
                        upgrade()
                    }
                }) { current in editorView(current, item: item, archive: archive) }
                .sheet(item: $share) { SharePresentation(payload: $0) }
                .sheet(item: $enlarged) { EnlargedResultView(result: $0) }
                .confirmationDialog(L.t("delete_title"), isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button(L.t("delete"), role: .destructive) {
                        model.delete(item.id)
                        if model.scan(item.id) == nil { dismiss() }
                    }
                } message: { Text(L.t("delete_message")) }
                .onChange(of: item.strength, initial: true) { _, value in strength = value }
                .task {
                    if Launch.has("-shot-share"), !renderedDemo {
                        renderedDemo = true
                        comparison(item, archive: archive)
                    }
                    if Launch.has("-shot-enlarge"), !renderedDemo {
                        renderedDemo = true
                        enlarge(item, use: nil)
                    }
                }
            } else {
                ContentUnavailableView(L.t("missing_scan"), systemImage: "photo")
            }
        }
        .foregroundStyle(Paper.ink).background(Paper.background.ignoresSafeArea())
    }

    private func title(_ item: Scan) -> String {
        let list = model.photos(in: item.albumID)
        let index = (list.firstIndex { $0.id == item.id } ?? 0) + 1
        let name = model.album(item.albumID)?.title ?? L.t("library")
        return "\(name) · \(index) / \(list.count)"
    }

    private func comparator(_ item: Scan, archive: Archive) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            ZStack {
                Paper.line
                ArchiveImage(url: archive.result(item), limit: 1360, mode: .fit)
                ArchiveImage(url: archive.original(item), limit: 1360, mode: .fit)
                    .mask(alignment: .leading) { Rectangle().frame(width: originalOnly ? width : width * position) }
                if !originalOnly {
                    Rectangle().fill(.white).frame(width: 2, height: height).position(x: width * position, y: height / 2)
                    Image(systemName: "arrow.left.and.right").font(.caption.bold())
                        .foregroundStyle(Color(hex: 0x221E1A))
                        .frame(width: 34, height: 34).background(.white, in: Circle()).shadow(radius: 4, y: 1)
                        .position(x: width * position, y: height / 2)
                }
                VStack {
                    Spacer()
                    HStack {
                        imageLabel("original")
                        Spacer()
                        if !originalOnly { imageLabel(item.strength > 0 || item.glareReduced ? "restored" : "scan") }
                    }.padding(9)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4).onChanged { value in
                originalOnly = false
                position = max(0.04, min(0.96, value.location.x / max(1, width)))
            })
        }
        .frame(height: 285)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Paper.line, lineWidth: 1).allowsHitTesting(false) }
        .accessibilityLabel(L.t("comparison"))
        .accessibilityIdentifier("comparison")
        .accessibilityAdjustableAction { direction in
            originalOnly = false
            if direction == .increment { position = min(0.96, position + 0.1) }
            if direction == .decrement { position = max(0.04, position - 0.1) }
        }
    }

    private func imageLabel(_ key: String) -> some View {
        Text(L.t(key)).font(.caption2.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 4)
            .background(.black.opacity(0.5), in: Capsule()).foregroundStyle(.white)
    }

    private func restorePanel(_ item: Scan) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(L.t("fade_restore")).font(.headline)
                Spacer()
                Text(strength, format: .percent.precision(.fractionLength(0))).font(.subheadline.bold())
                    .monospacedDigit().foregroundStyle(Paper.accent)
            }
            if purchases.hasPro {
                Slider(value: $strength, in: 0...1, step: 0.05) { editing in
                    if !editing, abs(strength - item.strength) > 0.001 {
                        Task { await model.recrop(item.id, strength: strength) }
                    }
                }.accessibilityLabel(L.t("restore_strength")).accessibilityIdentifier("strength")
            } else if let preview = colorPreview {
                Slider(value: $strength, in: 0...1, step: 0.05)
                    .accessibilityLabel(L.t("restore_strength")).accessibilityIdentifier("strength")
                HStack {
                    Button(L.t("cancel")) { colorPreview = nil; strength = item.strength }
                    Spacer()
                    Button(L.t("apply_restore")) {
                        Task {
                            if await model.recrop(item.id, strength: strength, use: preview) != nil {
                                colorPreview = nil
                            }
                        }
                    }.buttonStyle(.borderedProminent).disabled(abs(strength - item.strength) <= 0.001)
                }.font(.subheadline)
            } else {
                Button(L.t("adjust_restore"), systemImage: "wand.and.stars") {
                    premium(.color) { colorPreview = $0 }
                }.font(.subheadline).accessibilityIdentifier("restore-preview")
            }
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    Button(L.t(originalOnly ? "show_comparison" : "show_original")) { originalOnly.toggle() }
                    Button(L.t(item.whiteBorder ? "trim_border" : "keep_border")) {
                        Task { await model.recrop(item.id, border: !item.whiteBorder) }
                    }
                    Button {
                        premium(.aiEnlarge) { use in enlarge(item, use: use) }
                    } label: { Label(L.t("ai_chip"), systemImage: "sparkle.magnifyingglass") }
                        .accessibilityIdentifier("ai-enlarge-chip")
                    Button(L.t("edit_frame")) { editor = .corners }.accessibilityIdentifier("edit-frame")
                    Button(L.t("rotate")) { Task { await model.recrop(item.id, rotation: (item.rotation + 1) % 4) } }
                }.buttonStyle(.bordered).font(.caption)
            }.scrollIndicators(.hidden)
            Label("\(item.width) × \(item.height)", systemImage: "viewfinder")
                .font(.caption2).monospacedDigit().foregroundStyle(Paper.secondary)
        }.padding(13).modifier(PaperCard()).disabled(model.busy)
    }

    private func info(_ item: Scan, archive: Archive) -> some View {
        VStack(spacing: 0) {
            if let suggested = item.suggestedDate, item.date == nil {
                Button {
                    model.update(item.id) { $0.date = suggested; $0.suggestedDate = nil }
                } label: {
                    infoRow("date", value: suggested.label, hint: "confirm_ocr")
                }.accessibilityIdentifier("confirm-year")
            } else {
                Button { editor = .date } label: { infoRow("date", value: item.date?.label ?? "") }
                    .accessibilityIdentifier("edit-date")
            }
            Divider()
            Button { editor = .place } label: { infoRow("place", value: item.place?.name ?? "") }
            Divider()
            Button { editor = .people } label: { infoRow("people", value: item.people) }
            Divider()
            Button { editor = .note } label: { infoRow("note", value: item.note) }
            Divider()
            if FileManager.default.fileExists(atPath: archive.back(item).path) {
                Button { editor = .readBack } label: { infoRow("back_details", value: item.backText) }
                Divider()
            }
            Button {
                premium(.backText) { use in
                    backPreview = use
                    editor = .back
                }
            } label: {
                Label(L.t("scan_back"), systemImage: "text.viewfinder").font(.subheadline.weight(.semibold))
                    .foregroundStyle(Paper.accent).frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }.accessibilityIdentifier("scan-back")
        }.buttonStyle(.plain).modifier(PaperCard()).disabled(model.busy)
    }

    private func infoRow(_ key: String, value: String, hint: String? = nil) -> some View {
        HStack(spacing: 10) {
            Text(L.t(key)).foregroundStyle(Paper.secondary).frame(width: 52, alignment: .leading)
            Text(value.isEmpty ? L.t("add_info") : value).lineLimit(1)
                .foregroundStyle(value.isEmpty ? Paper.accent : Paper.ink)
            Spacer(minLength: 1)
            if let hint { Text(L.t(hint)).font(.caption2.weight(.medium)).foregroundStyle(Paper.accent) }
            else { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Paper.secondary) }
        }.font(.subheadline).padding(.horizontal, 13).frame(minHeight: 42).contentShape(Rectangle())
    }

    private func footer(_ item: Scan) -> some View {
        HStack(spacing: 11) {
            Button {
                model.enqueueSave([item])
            } label: {
                Label(L.t(item.saved ? "photo_saved" : "save_photos"), systemImage: item.saved ? "checkmark" : "arrow.down.to.line")
                    .font(.caption.weight(.medium)).multilineTextAlignment(.leading).frame(minHeight: 44)
            }.disabled(item.saved)
            Spacer(minLength: 0)
            Button(L.t("share_comparison")) {
                if let archive = model.archive { comparison(item, archive: archive) }
            }
            .buttonStyle(ActionStyle()).frame(maxWidth: 210).disabled(sharing || model.busy)
            .accessibilityIdentifier("share-comparison")
        }.padding(.horizontal, 16).padding(.vertical, 8).background(Paper.background)
    }

    private func actions(_ item: Scan) -> some View {
        Menu {
            Button(L.t("export_full"), systemImage: "square.and.arrow.up") {
                premium(.photoExport) { use in export(use: use) { try $0.export(item, original: false) } }
            }.accessibilityIdentifier("export-full")
            Button(L.t("export_original"), systemImage: "photo") {
                premium(.photoExport) { use in export(use: use) { try $0.export(item, original: true) } }
            }
            Button(L.t("export_ai_enlarge"), systemImage: "sparkle.magnifyingglass") {
                premium(.aiEnlarge) { use in enlarge(item, use: use) }
            }.accessibilityIdentifier("export-ai-enlarge")
            Button(L.t("export_page"), systemImage: "rectangle.stack") {
                premium(.pageExport) { use in export(use: use) { try $0.exportPage(item) } }
            }
            Button(L.t("share_clean"), systemImage: "rectangle") {
                guard let archive = model.archive else { return }
                premium(.cleanComparison) { comparison(item, archive: archive, branded: false, use: $0) }
            }
            Button(L.t("delete"), systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: {
            Image(systemName: "square.and.arrow.up")
        }.disabled(sharing).accessibilityLabel(L.t("photo_actions")).accessibilityIdentifier("detail-actions")
    }

    @ViewBuilder private func editorView(_ editor: Editor, item: Scan, archive: Archive) -> some View {
        switch editor {
        case .corners: CropEditor(item: item, archive: archive) { upgradeAfterEditor = true }
        case .date: DateEditor(initial: item.date) { new in model.update(item.id) { $0.date = new; $0.suggestedDate = nil } }
        case .place: PlaceEditor(initial: item.place) { new in model.update(item.id) { $0.place = new } }
        case .people: TextEditorSheet(key: "people", value: item.people, suggestions: Array(Set(model.scans.map(\.people))).sorted()) { text in
            model.update(item.id) { $0.people = text }
        }
        case .note: TextEditorSheet(key: "note", value: item.note, suggestions: []) { text in model.update(item.id) { $0.note = text } }
        case .back: BackEditor(id: item.id, use: backPreview, allowsCapture: true)
        case .readBack: BackEditor(id: item.id, use: nil, allowsCapture: false)
        }
    }

    private func enlarge(_ item: Scan, use: PremiumUse?) {
        guard !enlarging, let archive = model.archive else { return }
        enlarging = true
        model.message = L.t("ai_working")
        Task {
            defer { enlarging = false }
            do {
                let result = try await model.work { () throws -> EnlargedResult in
                    let source = archive.result(item)
                    let url = try AIUpscale.enlarge(source)
                    guard let made = EnlargedResult.make(source: source, output: url) else { throw ScanError.image }
                    return made
                }
                enlarged = result
                use?.complete()
            } catch { model.message = L.t("export_error") }
        }
    }

    private func export(use: PremiumUse?, makeFile: @escaping (Archive) throws -> URL) {
        guard !sharing, let archive = model.archive else { return }
        sharing = true
        Task {
            defer { sharing = false }
            do {
                let url = try await model.work { try makeFile(archive) }
                share = SharePayload(content: [url], cleanup: [url])
                use?.complete()
            } catch { model.message = L.t("export_error") }
        }
    }

    private func comparison(_ item: Scan, archive: Archive, branded: Bool = true, use: PremiumUse? = nil) {
        guard !sharing else { return }
        sharing = true
        Task {
            defer { sharing = false }
            do {
                let images = try await model.work {
                    (ArchiveImage.read(archive.original(item), limit: 1300), ArchiveImage.read(archive.result(item), limit: 1300))
                }
                guard let before = images.0, let after = images.1,
                      let card = Cards.comparison(item: item, before: before, after: after, branded: branded) else {
                    throw ScanError.image
                }
                let words = L.t(item.strength > 0 ? "compare_caption" : "scan_caption")
                if !Launch.isolated { UIPasteboard.general.string = words }
                share = SharePayload(content: [card], card: card, copied: true)
                use?.complete()
                model.success()
            } catch { model.message = L.t("export_error") }
        }
    }
}
