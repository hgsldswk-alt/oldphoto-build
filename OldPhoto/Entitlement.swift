import Foundation

struct Entitlement: Codable, Equatable {
    static let legacyTrialDays = 30
    static let day: TimeInterval = 86_400

    var started: Date
    var credential: Date?
    var bought: Bool
    var trialDays: Int

    init(started: Date = Date(), credential: Date? = nil, bought: Bool = false, trialDays: Int = 0) {
        self.started = started
        self.credential = credential
        self.bought = bought
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey { case started, credential, bought, trialDays }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        started = try values.decode(Date.self, forKey: .started)
        credential = try values.decodeIfPresent(Date.self, forKey: .credential)
        bought = try values.decodeIfPresent(Bool.self, forKey: .bought) ?? false
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    var trialStart: Date { min(started, credential ?? started) }
    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * Self.day) }

    func hasPro(at time: Date) -> Bool {
        Launch.freePeriod || bought || (trialDays > 0 && time < trialEnd)
    }

    func remainingDays(at time: Date) -> Int {
        guard trialDays > 0 else { return 0 }
        return Int(max(0, min(Double(trialDays), ceil(trialEnd.timeIntervalSince(time) / Self.day))))
    }

    mutating func restoreLegacyCredential(_ date: Date) {
        credential = min(date, credential ?? date)
        if trialDays == 0 { trialDays = Self.legacyTrialDays }
    }
}

enum FreePlan {
    static let photoLimit = 5
    static let albumLimit = 1
    static let recentDays = 30

    static func remainingPhotos(count: Int) -> Int { max(0, photoLimit - count) }

    static func includesInRecentHistory(_ created: Date, now: Date) -> Bool {
        created >= now.addingTimeInterval(-Double(recentDays) * Entitlement.day)
    }
}

enum PremiumFeature: String, Hashable {
    case color, automaticColor, glare, backText, fullHistory, statistics
    case photoExport, pageExport, batchExport, batchSave, pdfExport, cleanComparison, batchColor, batchDate, batchMove, familyCode
    case aiEnlarge
}
