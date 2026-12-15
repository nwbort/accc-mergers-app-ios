import Foundation

/// The register's status, determination and phase labels, and how a matter's
/// outcome is read out of them. A port of the site's
/// frontend/src/constants/mergerStatus.js, constants/appeal.js and
/// utils/mergerOutcome.js, so the app and the site never disagree about what a
/// matter's outcome is.
public enum Status {
    public static let underAssessment = "Under assessment"
    public static let assessmentSuspended = "Assessment suspended"
    public static let assessmentCompleted = "Assessment completed"
    public static let assessmentCeased = "Assessment ceased"
    public static let approved = "Approved"
    public static let notApproved = "Not approved"
    public static let declined = "Declined"
    public static let notOpposed = "Not opposed"
    public static let referredToPhase2 = "Referred to phase 2"
    public static let approvedWithConditions = "Approved with conditions"

    static let decided: Set<String> = [approved, notApproved, notOpposed, declined]

    static let appealSuffix: [String: String] = [
        "affirmed": "confirmed on appeal",
        "dismissed": "confirmed on appeal",
        "withdrawn": "appeal withdrawn",
        "set_aside": "on appeal",
        "varied": "varied on appeal",
    ]

    /// The determination that now stands, after any concluded Tribunal appeal.
    public static func effectiveDetermination(_ determination: String?, _ appeal: AppealSummary?) -> (String?, String?) {
        let concluded = appeal?.status == "concluded" ? appeal : nil
        return (concluded?.effectiveDetermination ?? determination, concluded?.outcome.flatMap { appealSuffix[$0] })
    }

    /// What the status badge shows on a list entry, and what the status filter matches.
    public static func displayed(_ determination: String?, _ status: String?) -> String {
        determination ?? status ?? "Unknown"
    }

    public static func isPublicBenefitStage(_ stage: String?) -> Bool {
        stage?.lowercased().contains("public benefit") ?? false
    }

    /// Every status the list's badges show, in the site's order of interest.
    public static let filterOptions = [underAssessment, approved, referredToPhase2, notApproved, assessmentSuspended, assessmentCeased]
}

/// The fields the outcome logic reads, common to a list entry and a detail file.
public struct OutcomeInput: Sendable, Hashable {
    public var status: String?
    public var determination: String?
    public var hasConditions: Bool
    public var isWaiver: Bool
    public var stage: String?
    public var appeal: AppealSummary?
    public var underAppeal: Bool
    public var underJudicialReview: Bool = false
    public var publicBenefitsDetermination: String?

    public init(
        status: String?, determination: String?, hasConditions: Bool, isWaiver: Bool, stage: String?,
        appeal: AppealSummary?, underAppeal: Bool, underJudicialReview: Bool = false, publicBenefitsDetermination: String? = nil
    ) {
        self.status = status
        self.determination = determination
        self.hasConditions = hasConditions
        self.isWaiver = isWaiver
        self.stage = stage
        self.appeal = appeal
        self.underAppeal = underAppeal
        self.underJudicialReview = underJudicialReview
        self.publicBenefitsDetermination = publicBenefitsDetermination
    }
}

extension MergerDetail {
    public var outcomeInput: OutcomeInput {
        OutcomeInput(
            status: status, determination: acccDetermination, hasConditions: hasConditions, isWaiver: isWaiver,
            stage: stage, appeal: appeal, underAppeal: underAppeal, underJudicialReview: underJudicialReview,
            publicBenefitsDetermination: publicBenefitsDetermination
        )
    }
}

extension MergerSummary {
    public var outcomeInput: OutcomeInput {
        OutcomeInput(
            status: status, determination: acccDetermination, hasConditions: hasConditions, isWaiver: isWaiver,
            stage: stage, appeal: appeal, underAppeal: underAppeal
        )
    }
}

/// The header line: what the matter is carrying, and whether it has finished.
public struct HeaderStatus: Sendable, Hashable {
    public var label: String
    public var appealSuffix: String?
    public var decided: Bool
}

extension OutcomeInput {
    public var headerStatus: HeaderStatus? {
        let ceased = status == Status.assessmentCeased
        let (determination, suffix) = Status.effectiveDetermination(determination, appeal)
        if status == Status.assessmentCompleted || ceased {
            if let determination, Status.decided.contains(determination) {
                return HeaderStatus(label: determination, appealSuffix: suffix, decided: true)
            }
            if ceased { return HeaderStatus(label: Status.assessmentCeased, appealSuffix: suffix, decided: true) }
        }
        guard let label = determination ?? status else { return nil }
        return HeaderStatus(label: label, appealSuffix: nil, decided: false)
    }

    /// "Approved with conditions", "Not approved · confirmed on appeal".
    public var outcomeText: String? {
        guard let h = headerStatus else { return nil }
        var s = h.label
        if hasConditions && determination == Status.approved { s += " with conditions" }
        if publicBenefitsDetermination != nil { s += " · after public benefit review" }
        if let suffix = h.appealSuffix { s += " · \(suffix)" }
        return s
    }

    /// "Phase 1", "Phase 2", "Public benefits", or nil where the line already says it.
    public var stageLabel: String? {
        guard let s = stage else { return nil }
        if isWaiver || s.hasPrefix("Waiver") { return nil }
        if publicBenefitsDetermination != nil { return nil }
        let short = Status.isPublicBenefitStage(s)
            ? "Public benefits"
            : (s.components(separatedBy: " - ").first ?? s).trimmingCharacters(in: .whitespaces)
        let label = headerStatus?.label ?? ""
        if label.lowercased().contains(short.lowercased()) { return nil }
        return short
    }

    /// Phase and status as one phrase, for notifications and sharing.
    public var phaseStatus: String? {
        guard let outcome = outcomeText else { return nil }
        let phase = isWaiver ? "Waiver" : stageLabel
        let status = phase.map { "\($0) \(outcome.prefix(1).lowercased() + outcome.dropFirst())" } ?? outcome
        return [status, underAppeal ? "Under appeal" : nil, underJudicialReview ? "Under judicial review" : nil]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

/// The merger list's phase filter, as on the site (utils/mergerFilters.js).
public enum PhaseFilter: String, Sendable, CaseIterable, Identifiable, Codable {
    case phase1, phase2, publicBenefit, waivers

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .phase1: "Phase 1"
        case .phase2: "Phase 2"
        case .publicBenefit: "Public benefit"
        case .waivers: "Waivers"
        }
    }

    public func test(_ m: MergerSummary) -> Bool {
        switch self {
        case .phase1: m.stage?.contains("Phase 1") ?? false
        case .phase2: m.reachedPhase2 || (m.stage?.contains("Phase 2") ?? false)
        case .publicBenefit: Status.isPublicBenefitStage(m.stage)
        case .waivers: m.isWaiver
        }
    }
}

/// The merger list's sort orders, as on the site (utils/mergerSort.js).
public enum SortOrder: String, Sendable, CaseIterable, Identifiable, Codable {
    case updated, notified, determined, name

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .updated: "Last updated"
        case .notified: "Notification date"
        case .determined: "Determination date"
        case .name: "Merger name"
        }
    }
}

extension Array where Element == MergerSummary {
    public func sorted(by order: SortOrder) -> [MergerSummary] {
        switch order {
        case .updated:
            // The ACCC stamps every event at a nominal midday, so a day's updates
            // tie on date; the page's own modified time is the real order within a day.
            let keyed = map { m in
                (m, String((m.latestEventDate ?? "").prefix(10)), Dates.instant(m.pageModifiedDatetime) ?? .distantPast)
            }
            return keyed.sorted { a, b in a.1 != b.1 ? a.1 > b.1 : a.2 > b.2 }.map(\.0)
        case .notified:
            return sorted { ($0.effectiveNotificationDatetime ?? "") > ($1.effectiveNotificationDatetime ?? "") }
        case .determined:
            return sorted { ($0.determinationPublicationDate ?? "") > ($1.determinationPublicationDate ?? "") }
        case .name:
            return sorted { $0.mergerName.lowercased() < $1.mergerName.lowercased() }
        }
    }
}

/// The merger list's search and filters, kept while you go in and out of mergers.
public struct ListFilter: Sendable, Hashable {
    public var query: String = ""
    public var phase: PhaseFilter?
    public var status: String?
    public var followedOnly: Bool = false
    public var sort: SortOrder = .updated

    public init(query: String = "", phase: PhaseFilter? = nil, status: String? = nil, followedOnly: Bool = false, sort: SortOrder = .updated) {
        self.query = query
        self.phase = phase
        self.status = status
        self.followedOnly = followedOnly
        self.sort = sort
    }

    /// Whether anything narrows the list, beyond the search.
    public var isFiltering: Bool { phase != nil || status != nil || followedOnly }
}

public enum Search {
    /// Lower-cased words of a query, each of which must appear.
    public static func tokens(_ query: String) -> [String] {
        query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Everything a merger can be found by: its name, id, every party (as the
    /// register names it and as the site tidies it) and its industries.
    public static func text(_ m: MergerSummary) -> String {
        var parts = [m.mergerName, m.mergerId]
        for p in m.acquirers + m.targets + m.otherParties {
            parts.append(p.name)
            if let tidied = p.partyPage?.name { parts.append(tidied) }
        }
        parts += m.anzsicCodes.map(\.name)
        return parts.joined(separator: " ").lowercased()
    }

    public static func apply(_ all: [MergerSummary], _ f: ListFilter, tracked: Set<String>) -> [MergerSummary] {
        let tokens = tokens(f.query)
        return all.filter { m in
            (f.phase?.test(m) ?? true)
                && (f.status == nil || Status.displayed(m.acccDetermination, m.status) == f.status)
                && (!f.followedOnly || tracked.contains(m.mergerId))
                && (tokens.isEmpty || { let t = text(m); return tokens.allSatisfy(t.contains) }())
        }.sorted(by: f.sort)
    }

    /// The industry list's search: name or code, every word, most mergers first.
    public static func industries(_ all: [IndustryEntry], _ query: String) -> [IndustryEntry] {
        let tokens = tokens(query)
        return all.filter { i in
            let text = "\(i.name) \(i.code)".lowercased()
            return tokens.allSatisfy(text.contains)
        }.sorted { $0.mergerCount > $1.mergerCount }
    }

    /// An industry's or a party's mergers matching every word.
    public static func mergers(_ all: [IndustryMerger], _ query: String) -> [IndustryMerger] {
        let tokens = tokens(query)
        guard !tokens.isEmpty else { return all }
        return all.filter { m in
            let text = [m.mergerName, m.mergerId, m.status, m.determination].compactMap { $0 }.joined(separator: " ").lowercased()
            return tokens.allSatisfy(text.contains)
        }
    }
}

/// The register's merger ids: "MN-" for a notification, "WA-" for a waiver
/// application, then five digits.
public enum MergerIds {
    /// `text` as a merger id in the register's form ("WA-01087"), or nil when
    /// it isn't one. Case, spaces and the hyphen are forgiven: "wa01087",
    /// "WA 01087" and "wa-01087" are all WA-01087.
    public static func parse(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard t.count >= 7 else { return nil }
        let prefix = String(t.prefix(2))
        guard prefix == "MN" || prefix == "WA" else { return nil }
        var rest = t.dropFirst(2).drop(while: { $0 == " " })
        if let first = rest.first, "-–—".contains(first) { rest = rest.dropFirst() }
        let digits = rest.drop(while: { $0 == " " })
        guard digits.count == 5, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return "\(prefix)-\(digits)"
    }
}
