import StoreKit
import SwiftUI

struct SettingsView: View {
    let upgrade: () -> Void
    let premium: PremiumRequest
    let family: () -> Void
    @EnvironmentObject private var model: Model
    @EnvironmentObject private var purchases: Purchases
    @State private var share: SharePayload?

    var body: some View {
        Form {
            if !Launch.freePeriod, !purchases.access.bought {
                Section {
                    Button(action: upgrade) {
                        PaywallHero(compact: true, subtitle: purchases.days > 0
                                    ? L.f("days_left", String(purchases.days)) : L.t("once_forever"))
                    }
                    .buttonStyle(.plain).listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("settings-upgrade")
                }
            }
            Section {
                Toggle(L.t("auto_capture"), isOn: $model.preferences.autoCapture)
                if purchases.hasPro {
                    Toggle(L.t("auto_restore"), isOn: $model.preferences.autoRestore)
                } else if model.autoColorPreview != nil {
                    Button(L.t("auto_restore_queued"), systemImage: "xmark.circle") { model.queueAutoColor(nil) }
                } else {
                    Button(L.t("auto_restore"), systemImage: "wand.and.stars") {
                        premium(.automaticColor) { model.queueAutoColor($0) }
                    }
                }
                Toggle(L.t("auto_save"), isOn: $model.preferences.autoSave)
            } footer: { Text(L.t("settings_storage")) }
            if !Launch.freePeriod {
                Section {
                    if purchases.access.bought { Label(L.t("pro_unlocked"), systemImage: "checkmark.seal") }
                    Button(L.t("restore_purchase")) { Task { await purchases.restore() } }.disabled(purchases.working)
                    if !purchases.feedback.isEmpty { Text(purchases.feedback).font(.footnote).foregroundStyle(Paper.secondary) }
                }
            }
            Section {
                Button(L.t("family_paste"), systemImage: "person.2", action: family)
                Button(L.t("recommend"), systemImage: "square.and.arrow.up") {
                    let card = Cards.occasion(title: L.t("app_short"), subtitle: L.t("recommend_text"), images: [])
                    share = SharePayload(content: card.map { [$0 as Any, AppLinks.listing as Any] } ?? [AppLinks.listing], card: card)
                }
                Link(destination: AppLinks.review) { Label(L.t("rate"), systemImage: "star") }
                Link(destination: AppLinks.privacy) { Label(L.t("privacy"), systemImage: "lock") }
                Link(destination: AppLinks.help) { Label(L.t("help"), systemImage: "questionmark.circle") }
            }
        }
        .scrollContentBackground(.hidden).background(Paper.background.ignoresSafeArea())
        .navigationTitle(L.t("settings")).navigationBarTitleDisplayMode(.inline)
        .sheet(item: $share) { SharePresentation(payload: $0) }
    }
}
