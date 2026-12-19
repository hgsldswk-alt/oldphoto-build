import Combine
import Foundation
import Security
import StoreKit

@MainActor
final class PremiumUse {
    fileprivate let feature: PremiumFeature
    private weak var purchases: Purchases?

    fileprivate init(_ feature: PremiumFeature, purchases: Purchases) {
        self.feature = feature
        self.purchases = purchases
    }

    func complete() {
        purchases?.complete(self)
        purchases = nil
    }
}

struct PremiumOffer {
    let feature: PremiumFeature
    let action: @MainActor (PremiumUse?) -> Void
}

@MainActor
final class Purchases: ObservableObject {
    static let pro = "com.hgsldswk.oldphoto.pro"
    private static let legacyTrial = "com.hgsldswk.oldphoto.trial"
    private static let entitlementKey = "premium-entitlement"
    private static let welcomeKey = "premium-welcome-pending"
    private static let previewKey = "premium-preview-uses"

    @Published private(set) var access: Entitlement
    @Published private(set) var product: Product?
    @Published private(set) var working = false
    @Published var feedback = ""
    @Published private(set) var now = Date()
    @Published private(set) var usedPreviews: Set<String>
    private let defaults: UserDefaults?
    private var updates: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private var refreshGeneration = 0
    private struct Reservation { weak var use: PremiumUse? }
    private var reservations: [PremiumFeature: Reservation] = [:]

    init() {
        let storage: UserDefaults?
        if Launch.isolated {
            if Launch.has("-ui-test-onboarding"),
               let suite = ProcessInfo.processInfo.environment["OLDPHOTO_UI_DEFAULTS"] {
                storage = UserDefaults(suiteName: suite)
            } else {
                storage = nil
            }
        } else {
            storage = .standard
        }
        defaults = storage
        usedPreviews = Set(storage?.stringArray(forKey: Self.previewKey) ?? [])
        if Launch.freePeriod {
            access = Entitlement()
        } else if let bytes = storage?.data(forKey: Self.entitlementKey),
                  let saved = try? JSONDecoder().decode(Entitlement.self, from: bytes) {
            access = saved
        } else {
            let now = Date()
            let credential = Launch.isolated ? nil : TrialDates.read("credential")
            let cachedStart = Launch.isolated ? nil : TrialDates.read("start")
            let localStart = storage?.object(forKey: "paid-start") as? Date
            let archiveDate = Launch.isolated ? nil : Self.existingArchiveDate()
            let legacyStart = [cachedStart, localStart, credential].compactMap { $0 }.min()
            let legacy = legacyStart != nil || archiveDate != nil
                || storage?.object(forKey: "preferences") != nil || Launch.has("-demo-legacy")
            access = Entitlement(started: legacyStart ?? archiveDate ?? now, credential: credential,
                                 bought: Launch.has("-demo-pro"),
                                 trialDays: legacy ? Entitlement.legacyTrialDays : 0)
            storage?.set(!legacy && !access.bought, forKey: Self.welcomeKey)
            saveAccess()
        }
    }

    deinit { updates?.cancel(); timer?.cancel() }

    var hasPro: Bool { access.hasPro(at: Date()) }
    var days: Int { access.remainingDays(at: now) }
    var demoPrice: String? {
        guard Launch.demo else { return nil }
        return Locale.current.region?.identifier == "CN" ? "¥30" : "$5.99"
    }

    func takeWelcomeOffer() -> Bool {
        guard !Launch.freePeriod, !Launch.has("-skip-paywall"),
              defaults?.bool(forKey: Self.welcomeKey) == true else { return false }
        defaults?.set(false, forKey: Self.welcomeKey)
        return !hasPro && access.trialDays == 0
    }

    func isPreviewUsed(_ feature: PremiumFeature) -> Bool { usedPreviews.contains(feature.rawValue) }
    func isPreviewInProgress(_ feature: PremiumFeature) -> Bool { reservations[feature]?.use != nil }

    func beginPreview(_ feature: PremiumFeature) -> PremiumUse? {
        guard !hasPro, !isPreviewUsed(feature), !isPreviewInProgress(feature) else { return nil }
        let use = PremiumUse(feature, purchases: self)
        reservations[feature] = Reservation(use: use)
        return use
    }

    func allows(_ feature: PremiumFeature, use: PremiumUse?) -> Bool {
        if hasPro { return true }
        guard let use else { return false }
        return reservations[feature]?.use === use
    }

    fileprivate func complete(_ use: PremiumUse) {
        guard reservations[use.feature]?.use === use else { return }
        reservations.removeValue(forKey: use.feature)
        guard !hasPro else { return }
        usedPreviews.insert(use.feature.rawValue)
        defaults?.set(usedPreviews.sorted(), forKey: Self.previewKey)
    }

    func start() async {
        guard !Launch.isolated, !Launch.freePeriod else { return }
        if updates == nil {
            updates = Task { [weak self] in
                for await update in StoreKit.Transaction.updates {
                    guard let self, !Task.isCancelled else { return }
                    if case .verified(let transaction) = update, Self.accepted(transaction.productID) {
                        if transaction.productID == Self.legacyTrial, transaction.revocationDate == nil {
                            self.recordCredential(transaction.originalPurchaseDate)
                        }
                        await self.refresh()
                        await transaction.finish()
                    }
                }
            }
        }
        if timer == nil {
            timer = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled else { return }
                    self?.now = Date()
                }
            }
        }
        await refresh()
    }

    private static func accepted(_ id: String) -> Bool { id == pro || id == legacyTrial }

    func load() async {
        guard !Launch.isolated, !Launch.freePeriod, !working else { return }
        working = true
        defer { working = false }
        do {
            product = try await Product.products(for: [Self.pro]).first
            feedback = product == nil ? L.t("store_unavailable") : ""
        } catch { feedback = L.t("store_unavailable") }
    }

    func purchase() async {
        guard !working, !Launch.isolated, !Launch.freePeriod, let product else { return }
        working = true
        feedback = ""
        defer { working = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                if transaction.productID == Self.pro, transaction.revocationDate == nil {
                    refreshGeneration += 1
                    access.bought = true
                    saveAccess()
                    feedback = L.t("purchase_done")
                }
                await transaction.finish()
            case .success(.unverified): feedback = L.t("purchase_verify")
            case .pending: feedback = L.t("purchase_pending")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { feedback = L.t("purchase_error") }
    }

    func restore() async {
        guard !working, !Launch.isolated, !Launch.freePeriod else { return }
        working = true
        feedback = ""
        defer { working = false }
        do {
            try await AppStore.sync()
            await refresh()
            feedback = access.bought || access.credential != nil ? L.t("purchase_restored") : L.t("purchase_none")
        } catch { feedback = L.t("purchase_error") }
    }

    func refresh() async {
        guard !Launch.isolated, !Launch.freePeriod else { return }
        refreshGeneration += 1
        let generation = refreshGeneration
        var unlocked = false
        var credential: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil else { continue }
            if transaction.productID == Self.pro { unlocked = true }
            if transaction.productID == Self.legacyTrial {
                let date = transaction.originalPurchaseDate
                credential = min(credential ?? date, date)
            }
        }
        if let credential { recordCredential(credential) }
        guard generation == refreshGeneration else { return }
        if access.bought != unlocked {
            access.bought = unlocked
            saveAccess()
        }
        now = Date()
    }

    private func recordCredential(_ date: Date) {
        var updated = access
        updated.restoreLegacyCredential(date)
        guard updated != access else { return }
        access = updated
        saveAccess()
    }

    private func saveAccess() {
        guard let data = try? JSONEncoder().encode(access) else { return }
        defaults?.set(data, forKey: Self.entitlementKey)
    }

    private static func existingArchiveDate() -> Date? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let file = support.appendingPathComponent("OldPhoto/albums.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
    }
}

private enum TrialDates {
    static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.hgsldswk.oldphoto.access",
         kSecAttrAccount as String: key]
    }
    static func read(_ key: String) -> Date? {
        var attrs = query(key)
        attrs[kSecReturnData as String] = true
        attrs[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(attrs as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data,
              let seconds = Double(String(decoding: bytes, as: UTF8.self)), seconds.isFinite else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}
