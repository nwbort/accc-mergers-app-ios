import Foundation

// MARK: - industries.json

/// Every ANZSIC code a merger has been tagged with, and how many it has.
public struct IndustryIndex: Sendable, Hashable, Decodable {
    public var industries: [IndustryEntry] = []
    /// Distinct mergers: a merger tagged with two codes counts once here, twice in the entries.
    public var totalMergers: Int = 0

    enum CodingKeys: String, CodingKey {
        case industries
        case totalMergers = "total_mergers"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        industries = c.list(.industries)
        totalMergers = c.value(.totalMergers, 0)
    }
}

public struct IndustryEntry: Sendable, Hashable, Identifiable, Decodable {
    public var code: String = ""
    public var name: String = ""
    public var mergerCount: Int = 0

    public var id: String { code }

    public init(code: String, name: String, mergerCount: Int) {
        self.code = code
        self.name = name
        self.mergerCount = mergerCount
    }

    enum CodingKeys: String, CodingKey {
        case code, name
        case mergerCount = "merger_count"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = c.value(.code, "")
        name = c.value(.name, "")
        mergerCount = c.value(.mergerCount, 0)
    }
}

// MARK: - industries/{division}.json

/// One ANZSIC division's file: every node under it, with each merger summary
/// stored once and referenced by id. See the site's utils/industryNode.js.
public struct IndustryDivisionFile: Sendable, Hashable, Decodable {
    public var division: String?
    public var nodes: [String: IndustryNodeEntry] = [:]
    public var mergers: [String: IndustryMerger] = [:]

    enum CodingKeys: String, CodingKey { case division, nodes, mergers }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        division = c.value(.division)
        nodes = c.value(.nodes, [:])
        mergers = (c.value(.mergers, [:]) as [String: Lenient<IndustryMerger>]).compactMapValues(\.value)
    }
}

public struct IndustryNodeEntry: Sendable, Hashable, Decodable {
    public var name: String?
    public var level: String?
    public var parent: String?
    public var children: [String] = []
    /// In display order: the summaries carry no sort keys.
    public var mergers: [String] = []
    public var count: Int = 0
    public var phase1Count: Int = 0
    public var phase2Count: Int = 0
    public var waiverCount: Int = 0
    public var activeCount: Int = 0

    enum CodingKeys: String, CodingKey {
        case name, level, parent, children, mergers, count
        case phase1Count = "phase_1_count"
        case phase2Count = "phase_2_count"
        case waiverCount = "waiver_count"
        case activeCount = "active_count"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.value(.name)
        level = c.value(.level)
        parent = c.value(.parent)
        children = c.value(.children, [])
        mergers = c.value(.mergers, [])
        count = c.value(.count, 0)
        phase1Count = c.value(.phase1Count, 0)
        phase2Count = c.value(.phase2Count, 0)
        waiverCount = c.value(.waiverCount, 0)
        activeCount = c.value(.activeCount, 0)
    }
}

/// The short summary a division file (or a party record) keeps of each merger.
public struct IndustryMerger: Sendable, Hashable, Identifiable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var isWaiver: Bool = false
    public var status: String?
    public var determination: String?
    public var hasConditions: Bool = false
    public var underAppeal: Bool = false
    /// "Phase 1", "Phase 2" or "Waiver".
    public var phase: String?
    public var notificationDate: String?
    public var determinationDate: String?

    public var id: String { mergerId }

    public init(
        mergerId: String, mergerName: String = "", isWaiver: Bool = false, status: String? = nil,
        determination: String? = nil, hasConditions: Bool = false, phase: String? = nil,
        notificationDate: String? = nil, determinationDate: String? = nil
    ) {
        self.mergerId = mergerId
        self.mergerName = mergerName
        self.isWaiver = isWaiver
        self.status = status
        self.determination = determination
        self.hasConditions = hasConditions
        self.phase = phase
        self.notificationDate = notificationDate
        self.determinationDate = determinationDate
    }

    enum CodingKeys: String, CodingKey {
        case status, determination, phase
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case isWaiver = "is_waiver"
        case hasConditions = "has_conditions"
        case underAppeal = "under_appeal"
        case notificationDate = "notification_date"
        case determinationDate = "determination_date"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        isWaiver = c.value(.isWaiver, false)
        status = c.value(.status)
        determination = c.value(.determination)
        hasConditions = c.value(.hasConditions, false)
        underAppeal = c.value(.underAppeal, false)
        phase = c.value(.phase)
        notificationDate = c.value(.notificationDate)
        determinationDate = c.value(.determinationDate)
    }

    /// As a list entry, for a card when list.json hasn't got (or hasn't loaded) the fuller one.
    public var summary: MergerSummary {
        MergerSummary(
            mergerId: mergerId, mergerName: mergerName, status: status, acccDetermination: determination,
            hasConditions: hasConditions, isWaiver: isWaiver, underAppeal: underAppeal,
            reachedPhase2: phase == IndustryPhase.phase2.key,
            effectiveNotificationDatetime: notificationDate, determinationPublicationDate: determinationDate
        )
    }
}

/// The industry pages' groups, most scrutiny first (the site's utils/industryGroups.js).
public enum IndustryPhase: String, Sendable, CaseIterable, Identifiable {
    case phase2, phase1, waiver

    public var id: String { rawValue }

    public var key: String {
        switch self {
        case .phase2: "Phase 2"
        case .phase1: "Phase 1"
        case .waiver: "Waiver"
        }
    }

    public var label: String {
        switch self {
        case .phase2: "Phase 2 – detailed assessment"
        case .phase1: "Phase 1 – initial assessment"
        case .waiver: "Waivers"
        }
    }

    public static func of(_ m: IndustryMerger) -> IndustryPhase {
        allCases.first { $0.key == m.phase } ?? (m.isWaiver ? .waiver : .phase1)
    }

    /// `mergers` grouped by phase, in this order, leaving out the empty groups.
    public static func groups(_ mergers: [IndustryMerger]) -> [(phase: IndustryPhase, mergers: [IndustryMerger])] {
        allCases.map { p in (p, mergers.filter { of($0) == p }) }.filter { !$0.1.isEmpty }
    }
}

/// A node as a link: to an ancestor (breadcrumb) or a child (with its merger count).
public struct IndustryRef: Sendable, Hashable, Identifiable {
    public var code: String
    public var name: String
    public var level: String?
    public var count: Int = 0
    public var id: String { code }
}

/// One ANZSIC node, unpacked from its division file into what the page shows.
public struct IndustryNode: Sendable, Hashable {
    public var code: String
    public var name: String
    public var level: String?
    /// Division first, down to the parent.
    public var ancestors: [IndustryRef]
    public var children: [IndustryRef]
    public var mergers: [IndustryMerger]
    public var count: Int
    public var phase2Count: Int
    public var waiverCount: Int
    public var activeCount: Int

    /// "Class", "Group", … as the site labels each level.
    public var levelLabel: String? { level.flatMap { Self.levelLabels[$0] } }

    public static let levelLabels = ["division": "Division", "subdivision": "Subdivision", "group": "Group", "class": "Class"]
}

/// Which file under industries/ holds a code's node. A port of the site's
/// utils/industryDivision.js (and scripts/industry_division.py, which writes
/// the files): if this disagrees, the app asks for the wrong file and the page
/// comes up empty. The tests check it against the site's golden fixture.
public enum IndustryDivisions {
    /// Division letter, first and last subdivision number, inclusive. ANZSIC 2006 is frozen.
    static let ranges: [(Character, ClosedRange<Int>)] = [
        ("A", 1...5), ("B", 6...10), ("C", 11...25), ("D", 26...29), ("E", 30...32), ("F", 33...38),
        ("G", 39...43), ("H", 44...45), ("I", 46...53), ("J", 54...60), ("K", 62...64), ("L", 66...67),
        ("M", 69...70), ("N", 72...73), ("O", 75...77), ("P", 80...82), ("Q", 84...87), ("R", 89...92),
        ("S", 94...96),
    ]

    /// Where a code no division can be derived for lives. Always published, even empty.
    public static let orphanStem = "_orphans"

    /// The division letter a code sits under, or nil if it isn't in the tree.
    public static func division(for code: String) -> String? {
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.count == 1 {
            return ranges.contains { String($0.0) == c } ? c : nil
        }
        guard (2...4).contains(c.count), c.allSatisfy({ $0.isASCII && $0.isNumber }), let sub = Int(c.prefix(2)) else { return nil }
        return ranges.first { $0.1.contains(sub) }.map { String($0.0) }
    }

    public static func stem(_ code: String) -> String { division(for: code) ?? orphanStem }

    /// Path under /data/, e.g. "industries/G.json".
    public static func path(_ code: String) -> String { "industries/\(stem(code)).json" }
}

extension IndustryDivisionFile {
    /// Unpack `code` from its division file, or nil if the file has no such node
    /// (a code that isn't an industry). Rebuilds what the file leaves out, as the
    /// site's readIndustryNode does: the breadcrumb, walked up the parents, and each
    /// child's count, read off the child's own entry.
    public func node(_ code: String) -> IndustryNode? {
        guard let n = nodes[code] else { return nil }
        var ancestors: [IndustryRef] = []
        var seen: Set<String> = [code]
        var parent = n.parent
        // The seen-set guards against a malformed parent cycle.
        while let p = parent, seen.insert(p).inserted, let entry = nodes[p] {
            ancestors.insert(IndustryRef(code: p, name: entry.name ?? p, level: entry.level), at: 0)
            parent = entry.parent
        }
        return IndustryNode(
            code: code,
            name: n.name ?? code,
            level: n.level,
            ancestors: ancestors,
            children: n.children.compactMap { c in nodes[c].map { IndustryRef(code: c, name: $0.name ?? c, level: $0.level, count: $0.count) } },
            // Ids without a summary are dropped rather than shown blank.
            mergers: n.mergers.compactMap { mergers[$0] },
            count: n.count,
            phase2Count: n.phase2Count,
            waiverCount: n.waiverCount,
            activeCount: n.activeCount
        )
    }
}
