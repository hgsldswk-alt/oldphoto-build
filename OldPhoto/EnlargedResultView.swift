import SwiftUI
import UIKit

struct EnlargedResult: Identifiable {
    let id = UUID()
    let url: URL
    let before: UIImage
    let after: UIImage
    let sourceSize: CGSize
    let outputSize: CGSize

    static func make(source: URL, output: URL) -> EnlargedResult? {
        guard let src = ArchiveImage.read(source, limit: AIUpscale.maxSource)?.cgImage,
              let out = ArchiveImage.read(output, limit: AIUpscale.maxSource * 4)?.cgImage else { return nil }
        func crop(_ image: CGImage) -> UIImage? {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let side = min(w, h) / 3
            let rect = CGRect(x: (w - side) / 2, y: (h - side) / 2.6, width: side, height: side).integral
            return image.cropping(to: rect).map { UIImage(cgImage: $0) }
        }
        guard let before = crop(src), let after = crop(out) else { return nil }
        return EnlargedResult(url: output, before: before, after: after,
                              sourceSize: CGSize(width: src.width, height: src.height),
                              outputSize: CGSize(width: out.width, height: out.height))
    }
}

struct EnlargedResultView: View {
    let result: EnlargedResult
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L.t("ai_result_title")).font(.system(.title2, design: .serif).weight(.bold))
                    Text(L.t("ai_result_note")).font(.subheadline).foregroundStyle(Paper.secondary)
                    HStack(spacing: 10) {
                        panel(result.before, label: "ai_before", smooth: true)
                        panel(result.after, label: "ai_after", smooth: false)
                    }
                    Label("\(Int(result.sourceSize.width)) × \(Int(result.sourceSize.height))  →  \(Int(result.outputSize.width)) × \(Int(result.outputSize.height))",
                          systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Paper.accent)
                    ShareLink(item: result.url) {
                        Label(L.t("ai_share"), systemImage: "square.and.arrow.up").font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(.white).background(Paper.button, in: RoundedRectangle(cornerRadius: 16))
                    }.accessibilityIdentifier("enlarge-share")
                }.padding(20)
            }
            .background(Paper.background.ignoresSafeArea())
            .accessibilityIdentifier("enlarge-result")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L.t("close")) { dismiss() }.accessibilityIdentifier("enlarge-close")
                }
            }
        }
    }

    private func panel(_ image: UIImage, label: String, smooth: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(uiImage: image).resizable().interpolation(smooth ? .medium : .high).aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(L.t(label)).font(.footnote.weight(.semibold)).foregroundStyle(Paper.secondary)
        }.frame(maxWidth: .infinity)
    }
}
