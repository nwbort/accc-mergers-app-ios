import Foundation

// MARK: - digest.json (the weekly digest, /digest)

/// The weekly digest (scripts/generate/generate_weekly_digest.py), written each
/// Sunday for the Monday to Sunday just gone. Each list is one bucket of the
/// week; see `DigestSection` for how the site lays them out.
public struct Digest: Sendable, Hashable, Decodable {
    public var generatedAt: String?
    public var periodStart: String?
    public var periodEnd: String?
    public var newDealsNotified: [DigestMerger] = []
    public var dealsCleared: [DigestMerger] = []
    public var dealsReferredToPhase2: [DigestMerger] = []
    public var dealsToPublicBenefit: [DigestMerger] = []
    public var dealsDeclined: [DigestMerger] = []
    public var dealsAssessmentCeased: [DigestMerger] = []
    public var dealsAppealedToTribunal: [DigestMerger] = []
    public var ongoingPhase1: [DigestMerger] = []
    public var ongoingPhase2: [DigestMerger] = []
    public var ongoingPublicBenefit: [DigestMerger] = []
    public var ongoingTribunalAppeals: [DigestMerger] = []

    public init() {}

    enum CodingKeys: String, CodingKey {
        case generatedAt = "generated_at"
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case newDealsNotified = "new_deals_notified"
        case dealsCleared = "deals_cleared"
        case dealsReferredToPhase2 = "deals_referred_to_phase_2"
        case dealsToPublicBenefit = "deals_to_public_benefit"
        case dealsDeclined = "deals_declined"
        case dealsAssessmentCeased = "deals_assessment_ceased"
        case dealsAppealedToTribunal = "deals_appealed_to_tribunal"
        case ongoingPhase1 = "ongoing_phase_1"
        case ongoingPhase2 = "ongoing_phase_2"
        case ongoingPublicBenefit = "ongoing_public_benefit"
        case ongoingTribunalAppeals = "ongoing_tribunal_appeals"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = c.value(.generatedAt)
        periodStart = c.value(.periodStart)
        periodEnd = c.value(.periodEnd)
        newDealsNotified = c.list(.newDealsNotified)
        dealsCleared = c.list(.dealsCleared)
        dealsReferredToPhase2 = c.list(.dealsReferredToPhase2)
        dealsToPublicBenefit = c.list(.dealsToPublicBenefit)
        dealsDeclined = c.list(.dealsDeclined)
        dealsAssessmentCeased = c.list(.dealsAssessmentCeased)
        dealsAppealedToTribunal = c.list(.dealsAppealedToTribunal)
        ongoingPhase1 = c.list(.ongoingPhase1)
        ongoingPhase2 = c.list(.ongoingPhase2)
        ongoingPublicBenefit = c.list(.ongoingPublicBenefit)
        ongoingTribunalAppeals = c.list(.ongoingTribunalAppeals)
    }
}

/// A merger in the digest: create_merger_summary's fields. `events` are only its determination documents.
public struct DigestMerger: Sendable, Hashable, Identifiable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var effectiveNotificationDatetime: String?
    public var determinationPublicationDate: String?
    public var endOfDeterminationPeriod: String?
    public var acccDetermination: String?
    public var hasConditions: Bool = false
    public var stage: String?
    public var isWaiver: Bool = false
    public var phase1Determination: String?
    public var phase1DeterminationDate: String?
    public var phase2Determination: String?
    public var publicBenefitApplicationDate: String?
    public var ceasedDate: String?
    public var mergerDescription: String?
    public var events: [MergerEvent] = []
    public var appeal: AppealSummary?

    public var id: String { mergerId }

    enum CodingKeys: String, CodingKey {
        case stage, events, appeal
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case effectiveNotificationDatetime = "effective_notification_datetime"
        case determinationPublicationDate = "determination_publication_date"
        case endOfDeterminationPeriod = "end_of_determination_period"
        case acccDetermination = "accc_determination"
        case hasConditions = "has_conditions"
        case isWaiver = "is_waiver"
        case phase1Determination = "phase_1_determination"
        case phase1DeterminationDate = "phase_1_determination_date"
        case phase2Determination = "phase_2_determination"
        case publicBenefitApplicationDate = "public_benefit_application_date"
        case ceasedDate = "ceased_date"
        case mergerDescription = "merger_description"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        effectiveNotificationDatetime = c.value(.effectiveNotificationDatetime)
        determinationPublicationDate = c.value(.determinationPublicationDate)
        endOfDeterminationPeriod = c.value(.endOfDeterminationPeriod)
        acccDetermination = c.value(.acccDetermination)
        hasConditions = c.value(.hasConditions, false)
        stage = c.value(.stage)
        isWaiver = c.value(.isWaiver, false)
        phase1Determination = c.value(.phase1Determination)
        phase1DeterminationDate = c.value(.phase1DeterminationDate)
        phase2Determination = c.value(.phase2Determination)
        publicBenefitApplicationDate = c.value(.publicBenefitApplicationDate)
        ceasedDate = c.value(.ceasedDate)
        mergerDescription = c.value(.mergerDescription)
        events = c.list(.events)
        appeal = c.value(.appeal)
    }
}

// MARK: - The digest page's rules

/// The site's DIGEST_COLOR_KEYS (constants/mergerStatus.js).
public enum DigestColor: String, Sendable, CaseIterable {
    case newMerger, cleared, declined, ceased, tribunalAppeal, phase2Referral, phase1, phase2
}

/// The digest's sections in the page's order (frontend/src/pages/Digest.jsx),
/// each with its anchor (`id`, as the weekly email links /digest#mergers-referred),
/// its summary chip's label and its heading. A section with nothing in it isn't shown.
public enum DigestSection: String, Sendable, CaseIterable, Identifiable {
    case new = "new-mergers"
    case cleared = "mergers-approved"
    case ceased = "mergers-ceased"
    case referred = "mergers-referred"
    case toPublicBenefit = "mergers-to-public-benefit"
    case declined = "mergers-declined"
    case appealed = "mergers-appealed"
    case ongoingPhase1 = "ongoing-phase-1"
    case ongoingPhase2 = "ongoing-phase-2"
    case ongoingPublicBenefit = "ongoing-public-benefit"
    case ongoingAppeals = "ongoing-tribunal-appeals"

    public var id: String { rawValue }

    public var chip: String {
        switch self {
        case .new: "New deals notified"
        case .cleared: "Deals cleared"
        case .ceased: "Assessment ceased"
        case .referred: "Referred to phase 2"
        case .toPublicBenefit: "To public benefit phase"
        case .declined: "Deals declined"
        case .appealed: "Appealed to tribunal"
        case .ongoingPhase1: "Ongoing phase 1"
        case .ongoingPhase2: "Ongoing phase 2"
        case .ongoingPublicBenefit: "Public benefit phase"
        case .ongoingAppeals: "Ongoing ACT appeals"
        }
    }

    public var title: String {
        switch self {
        case .new: "New mergers"
        case .cleared: "Mergers approved"
        case .ceased: "Assessment ceased"
        case .referred: "Mergers referred to phase 2"
        case .toPublicBenefit: "Mergers moved to the public benefit phase"
        case .declined: "Mergers declined"
        case .appealed: "Appealed to tribunal"
        case .ongoingPhase1: "Ongoing · phase 1 · initial assessment"
        case .ongoingPhase2: "Ongoing · phase 2 · detailed assessment"
        case .ongoingPublicBenefit: "Ongoing · public benefit phase"
        case .ongoingAppeals: "Ongoing · tribunal appeals"
        }
    }

    public var color: DigestColor {
        switch self {
        case .new: .newMerger
        case .cleared: .cleared
        case .ceased: .ceased
        case .referred: .phase2Referral
        case .toPublicBenefit, .ongoingPhase2, .ongoingPublicBenefit: .phase2
        case .declined: .declined
        case .appealed, .ongoingAppeals: .tribunalAppeal
        case .ongoingPhase1: .phase1
        }
    }

    /// What's still under way (or only just filed), where a row can show it's followed.
    public var running: Bool {
        switch self {
        case .new, .ongoingPhase1, .ongoingPhase2, .ongoingPublicBenefit, .ongoingAppeals: true
        default: false
        }
    }

    public func pick(_ d: Digest) -> [DigestMerger] {
        switch self {
        case .new: d.newDealsNotified
        case .cleared: d.dealsCleared
        case .ceased: d.dealsAssessmentCeased
        case .referred: d.dealsReferredToPhase2
        case .toPublicBenefit: d.dealsToPublicBenefit
        case .declined: d.dealsDeclined
        case .appealed: d.dealsAppealedToTribunal
        case .ongoingPhase1: d.ongoingPhase1
        case .ongoingPhase2: d.ongoingPhase2
        case .ongoingPublicBenefit: d.ongoingPublicBenefit
        case .ongoingAppeals: d.ongoingTribunalAppeals
        }
    }

    public static func byId(_ id: String?) -> DigestSection? { id.flatMap(DigestSection.init(rawValue:)) }
}

/// One merger's row in a section: the facts under its name, then `outcome`
/// where the heading doesn't already say it, its determination `document`,
/// then its summary.
public struct DigestRow: Sendable, Hashable, Identifiable {
    public var merger: DigestMerger
    public var facts: [String]
    public var outcome: String?
    public var outcomeNote: String?
    public var document: String?
    public var summary: String?
    public var id: String { merger.mergerId }
}

/// A run of rows under a sub-heading (approved and declined split by phase), or with none.
public struct DigestGroup: Sendable, Hashable {
    public var label: String?
    public var rows: [DigestRow]
}

public enum Digests {
    /// The sections with something in them, in the page's order.
    public static func sections(_ d: Digest) -> [(section: DigestSection, mergers: [DigestMerger])] {
        DigestSection.allCases.map { ($0, $0.pick(d)) }.filter { !$0.1.isEmpty }
    }

    /// The sections that are last week's news, not what's still running.
    private static let news: [(DigestSection, String)] = [
        (.new, "notified"), (.cleared, "cleared"), (.referred, "to phase 2"), (.toPublicBenefit, "to public benefit"),
        (.declined, "declined"), (.ceased, "ceased"), (.appealed, "appealed"),
    ]

    /// How many matters were filed or moved on last week.
    public static func moved(_ d: Digest) -> Int { news.reduce(0) { $0 + $1.0.pick(d).count } }

    /// The week in a line: "11 notified · 33 cleared", or a quiet week.
    public static func headline(_ d: Digest) -> String {
        let parts = news.compactMap { s, word -> String? in
            let n = s.pick(d).count
            return n > 0 ? "\(n) \(word)" : nil
        }
        return parts.isEmpty ? "A quiet week: nothing filed or decided" : parts.joined(separator: " · ")
    }

    /// "26 October to 1 November 2026", "2–8 November 2026", as formatDateRange.
    public static func period(_ d: Digest) -> String? {
        guard let a = Dates.day(d.periodStart), let b = Dates.day(d.periodEnd) else { return nil }
        let month = { (x: CivilDate) in Dates.monthName(x.month) }
        if a == b { return "\(a.day) \(month(a)) \(a.year)" }
        if a.month == b.month && a.year == b.year { return "\(a.day)–\(b.day) \(month(b)) \(b.year)" }
        return "\(a.day) \(month(a)) to \(b.day) \(month(b)) \(b.year)"
    }

    /// The first paragraph of more than one word, as getFirstParagraph.
    public static func firstParagraph(_ description: String?) -> String? {
        let paras = (description ?? "").components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return paras.first { p in
            p.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespaces)
                .split(whereSeparator: \.isWhitespace).count > 1
        } ?? paras.first
    }

    /// The newest determination document's mirror, as getDeterminationPdf.
    public static func determinationDocument(_ m: DigestMerger) -> String? {
        m.events
            .filter { ($0.displayTitle?.contains("determination") ?? false) && !($0.urlGh ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
            .max { ($0.date ?? "") < ($1.date ?? "") }
            .flatMap { documentURL(urlGh: $0.urlGh, url: nil) }
    }

    /// appeal_type's label (constants/appeal.js APPEAL_TYPE_LABELS).
    public static func appealLabel(_ type: String?) -> String {
        switch type {
        case "party_denial": "Appeal against refusal"
        case "party_conditional_clearance": "Appeal against conditional clearance"
        case "third_party_clearance": "Third party appeal against clearance"
        default: "Under review at the Competition Tribunal"
        }
    }

    private static func appealNote(_ a: AppealSummary?) -> String? {
        let parts = [a?.appellant.map { "Lodged by \($0)" }, a?.tribunalNumber].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func on(_ label: String, _ date: String?, missing: String = "N/A") -> String {
        "\(label) \(Dates.format(date) ?? missing)"
    }

    public static func row(_ section: DigestSection, _ m: DigestMerger) -> DigestRow {
        switch section {
        case .new:
            DigestRow(merger: m, facts: [on("Notified", m.effectiveNotificationDatetime)], summary: firstParagraph(m.mergerDescription))
        case .cleared:
            DigestRow(
                merger: m,
                facts: [on("Determined", m.determinationPublicationDate)] + (m.hasConditions ? ["With conditions"] : []),
                document: determinationDocument(m)
            )
        case .declined:
            DigestRow(merger: m, facts: [on("Determined", m.determinationPublicationDate)], document: determinationDocument(m))
        case .ceased:
            DigestRow(merger: m, facts: [on("Ceased", m.ceasedDate), m.stage ?? "N/A"])
        case .referred:
            DigestRow(merger: m, facts: [on("Referred", m.phase1DeterminationDate)], document: determinationDocument(m))
        case .toPublicBenefit:
            DigestRow(
                merger: m, facts: [on("Applied", m.publicBenefitApplicationDate)],
                outcome: m.phase2Determination ?? m.phase1Determination ?? "N/A"
            )
        case .appealed:
            DigestRow(
                merger: m, facts: [on("Filed", m.appeal?.filedDate)],
                outcome: appealLabel(m.appeal?.appealType), outcomeNote: appealNote(m.appeal)
            )
        case .ongoingPhase1, .ongoingPhase2, .ongoingPublicBenefit:
            DigestRow(
                merger: m,
                facts: [on("Notified", m.effectiveNotificationDatetime), on("Determination due", m.endOfDeterminationPeriod)],
                summary: firstParagraph(m.mergerDescription)
            )
        case .ongoingAppeals:
            DigestRow(
                merger: m, facts: [on("Filed", m.appeal?.filedDate), on("Hearing", m.appeal?.hearingDate, missing: "TBC")],
                outcome: appealLabel(m.appeal?.appealType), outcomeNote: appealNote(m.appeal)
            )
        }
    }

    /// A section's rows. Approved and declined are split as GroupedDeterminationSection
    /// does: decided at Phase 2, at Phase 1, and the rest (waivers).
    public static func groups(_ section: DigestSection, _ mergers: [DigestMerger]) -> [DigestGroup] {
        let match: Set<String>
        switch section {
        case .cleared: match = [Status.approved]
        case .declined: match = [Status.notApproved, Status.declined]
        default: return [DigestGroup(label: nil, rows: mergers.map { row(section, $0) })]
        }
        func has(_ s: String?) -> Bool { s.map(match.contains) ?? false }
        let phase2 = mergers.filter { has($0.phase2Determination) }
        let phase1 = mergers.filter { has($0.phase1Determination) && !has($0.phase2Determination) }
        let rest = mergers.filter { !has($0.phase2Determination) && !has($0.phase1Determination) }
        return [("Phase 2 · detailed assessment", phase2), ("Phase 1 · initial assessment", phase1), ("Waiver", rest)]
            .filter { !$0.1.isEmpty }
            .map { DigestGroup(label: $0.0, rows: $0.1.map { row(section, $0) }) }
    }
}
