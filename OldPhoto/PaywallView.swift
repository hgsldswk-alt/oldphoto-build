import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss

    private struct Benefit: Identifiable {
        let id: String
        let detail: String
        let icon: String
        let tint: Color
    }

    private let benefits = [
        Benefit(id: "pro_library", detail: "pro_library_detail", icon: "rectangle.stack", tint: Paper.accent),
        Benefit(id: "pro_restore", detail: "pro_restore_detail", icon: "wand.and.stars", tint: Paper.adaptive(0x846023, 0xE7BE76)),
        Benefit(id: "pro_ai", detail: "pro_ai_detail", icon: "sparkle.magnifyingglass", tint: Paper.adaptive(0x6B4A8C, 0xC7A8E8)),
        Benefit(id: "pro_glare", detail: "pro_glare_detail", icon: "sun.max", tint: Paper.adaptive(0x356765, 0x8BC5BF)),
        Benefit(id: "pro_history", detail: "pro_history_detail", icon: "clock.arrow.circlepath", tint: Paper.adaptive(0x405C80, 0xABC4EB)),
        Benefit(id: "pro_album", detail: "pro_album_detail", icon: "square.and.arrow.up", tint: Paper.accent),
        Benefit(id: "pro_details", detail: "pro_details_detail", icon: "text.viewfinder", tint: Paper.adaptive(0x356765, 0x8BC5BF))
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PaywallHero(compact: false, subtitle: L.t("pro_subtitle"))
                    if !purchases.access.bought, purchases.days > 0 {
                        Label(L.f("days_left", String(purchases.days)), systemImage: "clock")
                            .font(.footnote).foregroundStyle(Paper.secondary)
                    }
                    VStack(spacing: 14) {
                        ForEach(benefits) { benefit in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: benefit.icon).font(.body.weight(.semibold))
                                    .foregroundStyle(benefit.tint)
                                    .frame(width: 40, height: 40)
                                    .background(benefit.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L.t(benefit.id)).font(.subheadline.bold())
                                    Text(L.t(benefit.detail)).font(.footnote).foregroundStyle(Paper.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.accessibilityElement(children: .combine)
                        }
                    }.padding(16).modifier(PaperCard()).shadow(color: .black.opacity(0.06), radius: 12, y: 4)
                    comparison
                }.frame(maxWidth: 520).padding(.horizontal, 20).padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { purchasePanel }
            .foregroundStyle(Paper.ink).background(Paper.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Label(L.t(purchases.access.bought ? "close" : "continue_free"), systemImage: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityIdentifier("paywall-close")
                }
            }
        }
        .presentationDetents([.large])
        .task { if !purchases.access.bought { await purchases.load() } }
    }

    private var purchasePanel: some View {
        VStack(spacing: 7) {
            if purchases.access.bought {
                Label(L.t("pro_unlocked"), systemImage: "checkmark.seal")
                    .font(.headline).foregroundStyle(Paper.accent)
            } else if let price = purchases.product?.displayPrice ?? purchases.demoPrice {
                Button {
                    Task { await purchases.purchase() }
                } label: {
                    Label(L.f("buy_price", price), systemImage: "lock.open.fill")
                }.buttonStyle(PremiumButtonStyle()).disabled(purchases.working)
                    .accessibilityIdentifier("buy-premium")
            } else if !purchases.working {
                Button(L.t("reload_store"), systemImage: "arrow.clockwise") {
                    Task { await purchases.load() }
                }.buttonStyle(PremiumButtonStyle())
            }
            Text(L.t("once_forever")).font(.subheadline.weight(.semibold))
            Text(L.t("no_subscription_ads")).font(.footnote).foregroundStyle(Paper.secondary)
            if purchases.working { ProgressView() }
            if !purchases.feedback.isEmpty {
                Text(purchases.feedback).font(.footnote).foregroundStyle(Paper.secondary)
                    .accessibilityIdentifier("purchase-status")
            }
            HStack(spacing: 14) {
                Button {
                    Task { await purchases.restore() }
                } label: {
                    Text(L.t("restore_purchase")).frame(minHeight: 44).contentShape(Rectangle())
                }.disabled(purchases.working).accessibilityIdentifier("restore-purchases")
                Link(destination: AppLinks.privacy) {
                    Text(L.t("privacy")).frame(minHeight: 44).contentShape(Rectangle())
                }
            }.font(.footnote)
        }.multilineTextAlignment(.center).frame(maxWidth: 520)
            .padding(.horizontal, 20).padding(.top, 10)
            .frame(maxWidth: .infinity).background(Paper.background)
            .overlay(alignment: .top) { Divider() }
    }

    private var comparison: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                Color.clear.frame(height: 1).accessibilityHidden(true)
                Text(L.t("plan_free")).foregroundStyle(Paper.secondary)
                Text(L.t("plan_premium")).foregroundStyle(Paper.accent)
            }.font(.caption.bold())
            comparisonRow("plan_photos", free: "plan_five_photos", paid: "plan_unlimited")
            comparisonRow("albums", free: "plan_one_album", paid: "plan_unlimited")
            comparisonRow("timeline", free: "plan_recent", paid: "plan_complete")
            comparisonRow("plan_processing", free: "plan_crop", paid: "fade_restore")
            comparisonRow("plan_outputs", free: "plan_single_save", paid: "plan_batch_pdf")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PaperCard())
    }

    private func comparisonRow(_ label: String, free: String, paid: String) -> some View {
        GridRow {
            Text(L.t(label)).fontWeight(.semibold)
            Text(L.t(free)).foregroundStyle(Paper.secondary)
            Text(L.t(paid)).foregroundStyle(Paper.accent)
        }.font(.caption)
    }
}

struct PaywallHero: View {
    let compact: Bool
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            HStack(alignment: .center, spacing: 10) {
                Text(L.t("pro_title"))
                    .font(compact ? .headline : .system(.largeTitle, design: .serif).weight(.bold))
                    .accessibilityIdentifier(compact ? "settings-premium-title" : "paywall-title")
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if compact {
                    Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true)
                } else {
                    ZStack {
                        Image(systemName: "photo").rotationEffect(.degrees(-13)).offset(x: -9, y: -3)
                            .foregroundStyle(.white.opacity(0.58))
                        Image(systemName: "photo.on.rectangle.angled").rotationEffect(.degrees(8)).offset(x: 4, y: 3)
                    }.font(.system(size: 41, weight: .light)).frame(width: 76, height: 64)
                        .accessibilityHidden(true)
                }
            }
            Text(subtitle).font(compact ? .footnote : .subheadline).foregroundStyle(.white.opacity(0.94))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(compact ? 17 : 20).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius: 19).fill(LinearGradient(
                colors: [Color(hex: 0x60301F), Paper.button, Color(hex: 0x95563E)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }
}

private struct PremiumButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).padding(.horizontal, 14).padding(.vertical, 10)
            .frame(minHeight: 52).frame(maxWidth: .infinity)
            .foregroundStyle(.white)
            .background(Paper.button.opacity(enabled && !configuration.isPressed ? 1 : 0.72),
                        in: RoundedRectangle(cornerRadius: 14))
    }
}
