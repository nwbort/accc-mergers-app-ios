import AppIntents
import CoreSpotlight
import CoreTransferable
import Foundation
import MergersKit
import UniformTypeIdentifiers

// MARK: - Snapshots (nonisolated value bags so Swift 6 MainActor-default entities stay Sendable and race-free)

nonisolated struct MergerSnapshot: Sendable, Hashable {
    var id: String
    var name: String
    var status: String
    var headerLabel: String?
    var stage: String?
    var isWaiver: Bool
    var reachedPhase2: Bool
    var underAppeal: Bool
    var hasConditions: Bool
    var isFollowing: Bool
    var acquirers: [String]
    var targets: [String]
    var industries: [String]
    var industryCodes: [String]
    var notifiedDate: Date?
    var determinationDueDate: Date?
    var determinationDate: Date?
    var notifiedFormatted: String?
    var dueFormatted: String?
    var determinedFormatted: String?
    var webURL: URL
    var transferText: String

    init(summary m: MergerSummary, following: Bool) {
        id = m.mergerId
        name = m.mergerName.isEmpty ? m.mergerId : m.mergerName
        let o = m.outcomeInput
        status = o.phaseStatus ?? o.outcomeText ?? m.status ?? "Unknown"
        headerLabel = o.headerStatus?.label
        stage = m.isWaiver ? "Waiver" : (o.stageLabel ?? m.stage)
        isWaiver = m.isWaiver
        reachedPhase2 = m.reachedPhase2
        underAppeal = m.underAppeal
        hasConditions = m.hasConditions
        isFollowing = following
        acquirers = m.acquirers.displayNames()
        targets = m.targets.displayNames()
        industries = m.anzsicCodes.map(\.name)
        industryCodes = m.anzsicCodes.map(\.code)
        notifiedDate = Dates.date(m.effectiveNotificationDatetime)
        determinationDueDate = m.determinationPublicationDate == nil && m.status != Status.assessmentCeased
            ? Dates.date(m.endOfDeterminationPeriod) : nil
        determinationDate = Dates.date(m.determinationPublicationDate)
        notifiedFormatted = Dates.format(m.effectiveNotificationDatetime)
        dueFormatted = m.determinationPublicationDate == nil && m.status != Status.assessmentCeased
            ? Dates.format(m.endOfDeterminationPeriod) : nil
        determinedFormatted = Dates.format(m.determinationPublicationDate)
        webURL = URL(string: mergerPageURL(m.mergerId))!
        transferText = Briefs.mergerSummaryText(m, following: following)
    }

    init(detail m: MergerDetail, following: Bool) {
        id = m.mergerId
        name = m.mergerName.isEmpty ? m.mergerId : m.mergerName
        let o = m.outcomeInput
        status = o.phaseStatus ?? o.outcomeText ?? m.status ?? "Unknown"
        headerLabel = o.headerStatus?.label
        stage = m.isWaiver ? "Waiver" : (o.stageLabel ?? m.stage)
        isWaiver = m.isWaiver
        reachedPhase2 = m.phase2Determination != nil || (m.stage?.contains("Phase 2") ?? false)
        underAppeal = m.underAppeal
        hasConditions = m.hasConditions
        isFollowing = following
        acquirers = m.acquirers.displayNames()
        targets = m.targets.displayNames()
        industries = m.anzsicCodes.map(\.name)
        industryCodes = m.anzsicCodes.map(\.code)
        notifiedDate = Dates.date(m.effectiveNotificationDatetime)
        determinationDueDate = m.determinationPublicationDate == nil && m.status != Status.assessmentCeased
            ? Dates.date(m.endOfDeterminationPeriod) : nil
        determinationDate = Dates.date(m.determinationPublicationDate)
        notifiedFormatted = Dates.format(m.effectiveNotificationDatetime)
        dueFormatted = m.determinationPublicationDate == nil && m.status != Status.assessmentCeased
            ? Dates.format(m.endOfDeterminationPeriod) : nil
        determinedFormatted = Dates.format(m.determinationPublicationDate)
        webURL = URL(string: mergerPageURL(m.mergerId))!
        transferText = Briefs.mergerBrief(m, following: following)
    }

    init(unlistedId: String, following: Bool) {
        id = unlistedId
        name = unlistedId
        status = "Not on the register yet"
        headerLabel = nil
        stage = unlistedId.hasPrefix("WA-") ? "Waiver" : nil
        isWaiver = unlistedId.hasPrefix("WA-")
        reachedPhase2 = false
        underAppeal = false
        hasConditions = false
        isFollowing = following
        acquirers = []
        targets = []
        industries = []
        industryCodes = []
        notifiedDate = nil
        determinationDueDate = nil
        determinationDate = nil
        notifiedFormatted = nil
        dueFormatted = nil
        determinedFormatted = nil
        webURL = URL(string: mergerPageURL(unlistedId))!
        transferText = "\(unlistedId) — not on the ACCC register yet.\n\(mergerPageURL(unlistedId))"
    }

    var spotlightDescription: String {
        var parts = [status]
        if let determinedFormatted {
            parts.append("Determined \(determinedFormatted)")
        } else if let dueFormatted {
            parts.append("Determination due \(dueFormatted)")
        }
        if !acquirers.isEmpty { parts.append("Acquirer: \(acquirers.prefix(2).joined(separator: ", "))") }
        if !targets.isEmpty { parts.append("Target: \(targets.prefix(2).joined(separator: ", "))") }
        if isFollowing { parts.append("Following") }
        return parts.joined(separator: " · ")
    }

    var symbolName: String {
        if underAppeal { return "building.columns.fill" }
        switch headerLabel {
        case Status.approved, Status.notOpposed, Status.approvedWithConditions: return "checkmark.seal.fill"
        case Status.notApproved, Status.declined: return "xmark.octagon.fill"
        case Status.referredToPhase2: return "arrow.up.forward.circle.fill"
        case Status.underAssessment: return "hourglass.circle.fill"
        case Status.assessmentSuspended: return "pause.circle.fill"
        case Status.assessmentCeased: return "stop.circle.fill"
        default: return "doc.text"
        }
    }
}

nonisolated struct IndustrySnapshot: Sendable, Hashable {
    var code: String
    var name: String
    var mergerCount: Int
    var isFollowing: Bool
    var webURL: URL

    init(entry: IndustryEntry, following: Bool) {
        code = entry.code
        name = entry.name
        mergerCount = entry.mergerCount
        isFollowing = following
        webURL = URL(string: industryPageURL(entry.code))!
    }

    init(followed: FollowedIndustry, mergerCount: Int = 0) {
        code = followed.code
        name = followed.name
        self.mergerCount = mergerCount
        isFollowing = true
        webURL = URL(string: industryPageURL(followed.code))!
    }

    var transferText: String {
        let noun = mergerCount == 1 ? "merger" : "mergers"
        var lines = ["\(name) (ANZSIC \(code))"]
        if mergerCount > 0 { lines.append("\(mergerCount) \(noun) on the ACCC register") }
        if isFollowing { lines.append("Following: Yes") }
        lines.append(webURL.absoluteString)
        return lines.joined(separator: "\n")
    }
}

nonisolated struct UpcomingEventSnapshot: Sendable, Hashable {
    var id: String
    var mergerId: String
    var mergerName: String
    var detail: String
    var kind: DateKind?
    var rawType: String?
    var dateString: String?
    var endDateString: String?
    var date: Date?
    var endDate: Date?
    var isFollowing: Bool
    var webURL: URL

    init(event e: UpcomingEvent, following: Bool) {
        id = "\(e.mergerId)|\(e.type ?? "event")|\(e.date ?? "")"
        mergerId = e.mergerId
        mergerName = e.mergerName.isEmpty ? e.mergerId : e.mergerName
        detail = Upcoming.detail(e)
        rawType = e.type
        kind = DateKind(rawValue: EventKind.of(e.type).rawValue)
        dateString = e.date
        endDateString = e.endDate
        date = Dates.date(e.date)
        endDate = Dates.date(e.endDate)
        isFollowing = following
        webURL = URL(string: mergerPageURL(e.mergerId))!
    }

    var symbolName: String {
        switch EventKind.of(rawType) {
        case .determination: "checkmark.seal.fill"
        case .consultation: "bubble.left.and.bubble.right.fill"
        case .concerns: "exclamationmark.triangle.fill"
        case .publicBenefit: "scalemass.fill"
        case .hearing: "building.columns.fill"
        case .other: "calendar"
        }
    }

    var transferText: String {
        let when = Dates.span(dateString, endDateString) ?? Dates.format(dateString) ?? "TBC"
        return "\(mergerName) (\(mergerId))\n\(detail): \(when)\n\(webURL.absoluteString)"
    }
}

// MARK: - MergerEntity

/// A merger or waiver matter on the ACCC register, exposed to Siri, Shortcuts,
/// Spotlight (`IndexedEntity`), universal links (`URLRepresentableEntity`) and
/// cross-app sharing (`Transferable`).
struct MergerEntity: AppEntity, IndexedEntity, URLRepresentableEntity, Transferable {
    nonisolated static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Merger"),
        numericFormat: LocalizedStringResource("\(placeholder: .int) mergers")
    )

    nonisolated static let defaultQuery = MergerEntityQuery()

    nonisolated static var urlRepresentation: URLRepresentation {
        "https://mergers.fyi/mergers/\(.id)"
    }

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { entity in
            Data(entity.snapshot.transferText.utf8)
        }
        ProxyRepresentation(exporting: \.pageURL)
    }

    nonisolated let id: String
    nonisolated let snapshot: MergerSnapshot

    @Property(title: "Name")
    var name: String

    @Property(title: "Merger ID")
    var mergerId: String

    @Property(title: "Status")
    var status: String

    @Property(title: "Stage")
    var stage: String?

    @Property(title: "Is Waiver")
    var isWaiver: Bool

    @Property(title: "Reached Phase 2")
    var reachedPhase2: Bool

    @Property(title: "Under Appeal")
    var underAppeal: Bool

    @Property(title: "Has Conditions")
    var hasConditions: Bool

    @Property(title: "Following")
    var isFollowing: Bool

    @Property(title: "Acquirers")
    var acquirers: [String]

    @Property(title: "Targets")
    var targets: [String]

    @Property(title: "Industries")
    var industries: [String]

    @Property(title: "Notified Date")
    var notifiedDate: Date?

    @Property(title: "Determination Due")
    var determinationDueDate: Date?

    @Property(title: "Determination Date")
    var determinationDate: Date?

    @Property(title: "Web Page")
    var webURL: URL

    nonisolated var pageURL: URL { snapshot.webURL }

    nonisolated var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(snapshot.name)",
            subtitle: "\(snapshot.id) · \(snapshot.status)",
            image: .init(systemName: snapshot.symbolName)
        )
    }

    nonisolated var attributeSet: CSSearchableItemAttributeSet {
        let attrs = defaultAttributeSet
        attrs.title = snapshot.name
        attrs.displayName = snapshot.name
        attrs.alternateNames = [snapshot.id] + snapshot.acquirers + snapshot.targets
        attrs.contentDescription = snapshot.spotlightDescription
        attrs.url = snapshot.webURL
        attrs.domainIdentifier = SpotlightIndexer.mergerDomain
        attrs.contentCreationDate = snapshot.notifiedDate
        attrs.startDate = snapshot.determinationDueDate ?? snapshot.determinationDate
        var keywords = [snapshot.id, snapshot.status, "ACCC", "merger", "mergers.fyi"]
        if let stage = snapshot.stage { keywords.append(stage) }
        if snapshot.isWaiver { keywords.append("waiver") }
        if snapshot.reachedPhase2 { keywords.append("phase 2") }
        if snapshot.underAppeal { keywords.append("appeal") }
        if snapshot.isFollowing { keywords.append("following") }
        keywords.append(contentsOf: snapshot.acquirers)
        keywords.append(contentsOf: snapshot.targets)
        keywords.append(contentsOf: snapshot.industries)
        keywords.append(contentsOf: snapshot.industryCodes)
        attrs.keywords = keywords
        return attrs
    }

    init(snapshot: MergerSnapshot) {
        self.id = snapshot.id
        self.snapshot = snapshot
        self.name = snapshot.name
        self.mergerId = snapshot.id
        self.status = snapshot.status
        self.stage = snapshot.stage
        self.isWaiver = snapshot.isWaiver
        self.reachedPhase2 = snapshot.reachedPhase2
        self.underAppeal = snapshot.underAppeal
        self.hasConditions = snapshot.hasConditions
        self.isFollowing = snapshot.isFollowing
        self.acquirers = snapshot.acquirers
        self.targets = snapshot.targets
        self.industries = snapshot.industries
        self.notifiedDate = snapshot.notifiedDate
        self.determinationDueDate = snapshot.determinationDueDate
        self.determinationDate = snapshot.determinationDate
        self.webURL = snapshot.webURL
    }

    init(summary m: MergerSummary, following: Bool) {
        self.init(snapshot: MergerSnapshot(summary: m, following: following))
    }

    init(detail m: MergerDetail, following: Bool) {
        self.init(snapshot: MergerSnapshot(detail: m, following: following))
    }

    init(unlistedId: String, following: Bool) {
        self.init(snapshot: MergerSnapshot(unlistedId: unlistedId, following: following))
    }
}

// MARK: - MergerEntityQuery (String search + Shortcuts "Find Mergers" property query)

nonisolated enum MergerPredicate: Sendable {
    case nameEquals(String)
    case nameContains(String)
    case idEquals(String)
    case idContains(String)
    case statusEquals(String)
    case statusContains(String)
    case isWaiver(Bool)
    case reachedPhase2(Bool)
    case underAppeal(Bool)
    case isFollowing(Bool)
    case notifiedBefore(Date)
    case notifiedAfter(Date)
    case dueBefore(Date)
    case dueAfter(Date)

    func matches(_ s: MergerSnapshot) -> Bool {
        switch self {
        case let .nameEquals(v): s.name.localizedCaseInsensitiveCompare(v) == .orderedSame
        case let .nameContains(v): s.name.localizedCaseInsensitiveContains(v)
        case let .idEquals(v): s.id.caseInsensitiveCompare(v) == .orderedSame
        case let .idContains(v): s.id.localizedCaseInsensitiveContains(v)
        case let .statusEquals(v): s.status.localizedCaseInsensitiveCompare(v) == .orderedSame
        case let .statusContains(v): s.status.localizedCaseInsensitiveContains(v)
        case let .isWaiver(v): s.isWaiver == v
        case let .reachedPhase2(v): s.reachedPhase2 == v
        case let .underAppeal(v): s.underAppeal == v
        case let .isFollowing(v): s.isFollowing == v
        case let .notifiedBefore(d): s.notifiedDate.map { $0 < d } ?? false
        case let .notifiedAfter(d): s.notifiedDate.map { $0 > d } ?? false
        case let .dueBefore(d): s.determinationDueDate.map { $0 < d } ?? false
        case let .dueAfter(d): s.determinationDueDate.map { $0 > d } ?? false
        }
    }
}

struct MergerEntityQuery: EntityStringQuery, EntityPropertyQuery {
    nonisolated static var findIntentDescription: IntentDescription? {
        IntentDescription(
            "Find and filter ACCC mergers by name, ID, status, phase, follow state, or key dates.",
            categoryName: "Mergers"
        )
    }

    nonisolated static var properties: EntityQueryProperties<MergerEntity, MergerPredicate> {
        QueryProperties {
            Property(\MergerEntity.$name) {
                EqualToComparator { .nameEquals($0) }
                ContainsComparator { .nameContains($0) }
            }
            Property(\MergerEntity.$mergerId) {
                EqualToComparator { .idEquals($0) }
                ContainsComparator { .idContains($0) }
            }
            Property(\MergerEntity.$status) {
                EqualToComparator { .statusEquals($0) }
                ContainsComparator { .statusContains($0) }
            }
            Property(\MergerEntity.$isWaiver) {
                EqualToComparator { .isWaiver($0) }
            }
            Property(\MergerEntity.$reachedPhase2) {
                EqualToComparator { .reachedPhase2($0) }
            }
            Property(\MergerEntity.$underAppeal) {
                EqualToComparator { .underAppeal($0) }
            }
            Property(\MergerEntity.$isFollowing) {
                EqualToComparator { .isFollowing($0) }
            }
            Property(\MergerEntity.$notifiedDate) {
                LessThanComparator { .notifiedBefore($0) }
                GreaterThanComparator { .notifiedAfter($0) }
            }
            Property(\MergerEntity.$determinationDueDate) {
                LessThanComparator { .dueBefore($0) }
                GreaterThanComparator { .dueAfter($0) }
            }
        }
    }

    nonisolated static var sortingOptions: SortingOptions {
        SortingOptions {
            SortableBy(\MergerEntity.$name)
            SortableBy(\MergerEntity.$notifiedDate)
            SortableBy(\MergerEntity.$determinationDueDate)
            SortableBy(\MergerEntity.$determinationDate)
        }
    }

    nonisolated init() {}

    @MainActor
    func entities(for identifiers: [String]) async throws -> [MergerEntity] {
        let context = await IntentData.loadList()
        let byId = Dictionary(uniqueKeysWithValues: context.mergers.map { ($0.mergerId, $0) })
        var result: [MergerEntity] = []
        for id in identifiers {
            if let summary = byId[id] {
                result.append(MergerEntity(summary: summary, following: context.followed.contains(id)))
            } else if let detail = await context.repo.fetchDetail(id) {
                result.append(MergerEntity(detail: detail, following: context.followed.contains(id)))
            } else if MergerIds.parse(id) == id, context.followed.contains(id) {
                result.append(MergerEntity(unlistedId: id, following: true))
            }
        }
        return result
    }

    @MainActor
    func entities(matching string: String) async throws -> [MergerEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = await IntentData.loadList()
        let matches = Search.apply(context.mergers, ListFilter(query: query), tracked: context.followed)
        var entities = matches.prefix(25).map { MergerEntity(summary: $0, following: context.followed.contains($0.mergerId)) }
        if let typedId = MergerIds.parse(query), !entities.contains(where: { $0.id == typedId }) {
            entities.insert(MergerEntity(unlistedId: typedId, following: context.followed.contains(typedId)), at: 0)
        }
        return entities
    }

    @MainActor
    func suggestedEntities() async throws -> [MergerEntity] {
        let context = await IntentData.loadList()
        let byId = Dictionary(uniqueKeysWithValues: context.mergers.map { ($0.mergerId, $0) })
        var out: [MergerEntity] = []
        var seen: Set<String> = []
        // Followed mergers first (most recently followed at the top).
        for id in context.state.tracked.reversed() where seen.insert(id).inserted {
            if let summary = byId[id] {
                out.append(MergerEntity(summary: summary, following: true))
            } else {
                out.append(MergerEntity(unlistedId: id, following: true))
            }
        }
        // Then recently updated matters currently under assessment.
        let active = Search.apply(context.mergers, ListFilter(status: Status.underAssessment, sort: .updated), tracked: context.followed)
        for m in active where seen.insert(m.mergerId).inserted {
            out.append(MergerEntity(summary: m, following: false))
            if out.count >= 20 { break }
        }
        if out.count < 12 {
            for m in context.mergers.sorted(by: .updated) where seen.insert(m.mergerId).inserted {
                out.append(MergerEntity(summary: m, following: false))
                if out.count >= 12 { break }
            }
        }
        return out
    }

    nonisolated func entities(
        matching comparators: [MergerPredicate],
        mode: ComparatorMode,
        sortedBy: [EntityQuerySort<MergerEntity>],
        limit: Int?
    ) async throws -> [MergerEntity] {
        let sortSpec: (key: Int, ascending: Bool)? = sortedBy.first.flatMap { sort in
            let asc = sort.order == .ascending
            switch sort.by {
            case \MergerEntity.$name: return (0, asc)
            case \MergerEntity.$notifiedDate: return (1, asc)
            case \MergerEntity.$determinationDueDate: return (2, asc)
            case \MergerEntity.$determinationDate: return (3, asc)
            default: return nil
            }
        }
        return await Self.queryMergers(comparators: comparators, matchAll: mode == .and, sort: sortSpec, limit: limit)
    }

    @MainActor
    private static func queryMergers(
        comparators: [MergerPredicate],
        matchAll: Bool,
        sort: (key: Int, ascending: Bool)?,
        limit: Int?
    ) async -> [MergerEntity] {
        let context = await IntentData.loadList()
        var entities = context.mergers.sorted(by: .updated).map {
            MergerEntity(summary: $0, following: context.followed.contains($0.mergerId))
        }
        if !comparators.isEmpty {
            entities = entities.filter { entity in
                matchAll
                    ? comparators.allSatisfy { $0.matches(entity.snapshot) }
                    : comparators.contains { $0.matches(entity.snapshot) }
            }
        }
        if let sort {
            let asc = sort.ascending
            entities.sort { a, b in
                switch sort.key {
                case 0:
                    let cmp = a.snapshot.name.localizedCaseInsensitiveCompare(b.snapshot.name)
                    return asc ? cmp == .orderedAscending : cmp == .orderedDescending
                case 1:
                    let da = a.snapshot.notifiedDate ?? .distantPast
                    let db = b.snapshot.notifiedDate ?? .distantPast
                    return asc ? da < db : da > db
                case 2:
                    let da = a.snapshot.determinationDueDate ?? (asc ? .distantFuture : .distantPast)
                    let db = b.snapshot.determinationDueDate ?? (asc ? .distantFuture : .distantPast)
                    return asc ? da < db : da > db
                case 3:
                    let da = a.snapshot.determinationDate ?? .distantPast
                    let db = b.snapshot.determinationDate ?? .distantPast
                    return asc ? da < db : da > db
                default:
                    return false
                }
            }
        }
        if let limit { return Array(entities.prefix(limit)) }
        return entities
    }
}

// MARK: - IndustryEntity

/// An ANZSIC industry on the ACCC merger register, searchable in Spotlight and Shortcuts.
struct IndustryEntity: AppEntity, IndexedEntity, URLRepresentableEntity, Transferable {
    nonisolated static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Industry"),
        numericFormat: LocalizedStringResource("\(placeholder: .int) industries")
    )

    nonisolated static let defaultQuery = IndustryEntityQuery()

    nonisolated static var urlRepresentation: URLRepresentation {
        "https://mergers.fyi/industries/\(.id)"
    }

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { entity in
            Data(entity.snapshot.transferText.utf8)
        }
        ProxyRepresentation(exporting: \.pageURL)
    }

    nonisolated let id: String
    nonisolated let snapshot: IndustrySnapshot

    @Property(title: "Name")
    var name: String

    @Property(title: "ANZSIC Code")
    var code: String

    @Property(title: "Merger Count")
    var mergerCount: Int

    @Property(title: "Following")
    var isFollowing: Bool

    @Property(title: "Web Page")
    var webURL: URL

    nonisolated var pageURL: URL { snapshot.webURL }

    nonisolated var displayRepresentation: DisplayRepresentation {
        let noun = snapshot.mergerCount == 1 ? "merger" : "mergers"
        let subtitle = snapshot.mergerCount > 0
            ? "ANZSIC \(snapshot.code) · \(snapshot.mergerCount) \(noun)"
            : "ANZSIC \(snapshot.code)"
        return DisplayRepresentation(
            title: "\(snapshot.name)",
            subtitle: "\(subtitle)",
            image: .init(systemName: snapshot.isFollowing ? "building.2.fill" : "building.2")
        )
    }

    nonisolated var attributeSet: CSSearchableItemAttributeSet {
        let attrs = defaultAttributeSet
        attrs.title = snapshot.name
        attrs.displayName = snapshot.name
        attrs.alternateNames = [snapshot.code, "ANZSIC \(snapshot.code)"]
        let noun = snapshot.mergerCount == 1 ? "merger" : "mergers"
        attrs.contentDescription = "ANZSIC \(snapshot.code) · \(snapshot.mergerCount) \(noun) on the ACCC merger register"
        attrs.url = snapshot.webURL
        attrs.domainIdentifier = SpotlightIndexer.industryDomain
        attrs.keywords = [snapshot.name, snapshot.code, "ANZSIC", "industry", "ACCC", "merger", "mergers.fyi"]
            + (snapshot.isFollowing ? ["following"] : [])
        return attrs
    }

    init(snapshot: IndustrySnapshot) {
        self.id = snapshot.code
        self.snapshot = snapshot
        self.name = snapshot.name
        self.code = snapshot.code
        self.mergerCount = snapshot.mergerCount
        self.isFollowing = snapshot.isFollowing
        self.webURL = snapshot.webURL
    }

    init(entry: IndustryEntry, following: Bool) {
        self.init(snapshot: IndustrySnapshot(entry: entry, following: following))
    }

    init(followed: FollowedIndustry, mergerCount: Int = 0) {
        self.init(snapshot: IndustrySnapshot(followed: followed, mergerCount: mergerCount))
    }
}

nonisolated enum IndustryPredicate: Sendable {
    case nameContains(String)
    case codeEquals(String)
    case isFollowing(Bool)
    case mergerCountAtLeast(Int)

    func matches(_ s: IndustrySnapshot) -> Bool {
        switch self {
        case let .nameContains(v): s.name.localizedCaseInsensitiveContains(v)
        case let .codeEquals(v): s.code.caseInsensitiveCompare(v) == .orderedSame
        case let .isFollowing(v): s.isFollowing == v
        case let .mergerCountAtLeast(n): s.mergerCount >= n
        }
    }
}

struct IndustryEntityQuery: EntityStringQuery, EntityPropertyQuery {
    nonisolated static var findIntentDescription: IntentDescription? {
        IntentDescription(
            "Find ANZSIC industries on the ACCC merger register by name, code, merger count, or follow state.",
            categoryName: "Industries"
        )
    }

    nonisolated static var properties: EntityQueryProperties<IndustryEntity, IndustryPredicate> {
        QueryProperties {
            Property(\IndustryEntity.$name) {
                ContainsComparator { .nameContains($0) }
            }
            Property(\IndustryEntity.$code) {
                EqualToComparator { .codeEquals($0) }
            }
            Property(\IndustryEntity.$isFollowing) {
                EqualToComparator { .isFollowing($0) }
            }
            Property(\IndustryEntity.$mergerCount) {
                GreaterThanOrEqualToComparator { .mergerCountAtLeast($0) }
            }
        }
    }

    nonisolated static var sortingOptions: SortingOptions {
        SortingOptions {
            SortableBy(\IndustryEntity.$mergerCount)
            SortableBy(\IndustryEntity.$name)
        }
    }

    nonisolated init() {}

    @MainActor
    func entities(for identifiers: [String]) async throws -> [IndustryEntity] {
        let context = await IntentData.loadIndustries()
        let byCode = Dictionary(uniqueKeysWithValues: context.industries.map { ($0.code, $0) })
        let followedByCode = Dictionary(uniqueKeysWithValues: context.state.industries.map { ($0.code, $0) })
        return identifiers.compactMap { code in
            if let entry = byCode[code] {
                return IndustryEntity(entry: entry, following: context.followedCodes.contains(code))
            }
            if let followed = followedByCode[code] {
                return IndustryEntity(followed: followed)
            }
            return nil
        }
    }

    @MainActor
    func entities(matching string: String) async throws -> [IndustryEntity] {
        let context = await IntentData.loadIndustries()
        return Search.industries(context.industries, string).prefix(25).map {
            IndustryEntity(entry: $0, following: context.followedCodes.contains($0.code))
        }
    }

    @MainActor
    func suggestedEntities() async throws -> [IndustryEntity] {
        let context = await IntentData.loadIndustries()
        let byCode = Dictionary(uniqueKeysWithValues: context.industries.map { ($0.code, $0) })
        var out: [IndustryEntity] = []
        var seen: Set<String> = []
        for f in context.state.industries.reversed() where seen.insert(f.code).inserted {
            if let entry = byCode[f.code] {
                out.append(IndustryEntity(entry: entry, following: true))
            } else {
                out.append(IndustryEntity(followed: f))
            }
        }
        for i in context.industries.sorted(by: { $0.mergerCount > $1.mergerCount }) where seen.insert(i.code).inserted {
            out.append(IndustryEntity(entry: i, following: false))
            if out.count >= 15 { break }
        }
        return out
    }

    nonisolated func entities(
        matching comparators: [IndustryPredicate],
        mode: ComparatorMode,
        sortedBy: [EntityQuerySort<IndustryEntity>],
        limit: Int?
    ) async throws -> [IndustryEntity] {
        let sortSpec: (key: Int, ascending: Bool)? = sortedBy.first.flatMap { sort in
            let asc = sort.order == .ascending
            switch sort.by {
            case \IndustryEntity.$mergerCount: return (0, asc)
            case \IndustryEntity.$name: return (1, asc)
            default: return nil
            }
        }
        return await Self.queryIndustries(comparators: comparators, matchAll: mode == .and, sort: sortSpec, limit: limit)
    }

    @MainActor
    private static func queryIndustries(
        comparators: [IndustryPredicate],
        matchAll: Bool,
        sort: (key: Int, ascending: Bool)?,
        limit: Int?
    ) async -> [IndustryEntity] {
        let context = await IntentData.loadIndustries()
        var entities = context.industries.sorted { $0.mergerCount > $1.mergerCount }.map {
            IndustryEntity(entry: $0, following: context.followedCodes.contains($0.code))
        }
        if !comparators.isEmpty {
            entities = entities.filter { entity in
                matchAll
                    ? comparators.allSatisfy { $0.matches(entity.snapshot) }
                    : comparators.contains { $0.matches(entity.snapshot) }
            }
        }
        if let sort {
            let asc = sort.ascending
            entities.sort { a, b in
                switch sort.key {
                case 0:
                    return asc ? a.snapshot.mergerCount < b.snapshot.mergerCount : a.snapshot.mergerCount > b.snapshot.mergerCount
                case 1:
                    let cmp = a.snapshot.name.localizedCaseInsensitiveCompare(b.snapshot.name)
                    return asc ? cmp == .orderedAscending : cmp == .orderedDescending
                default:
                    return false
                }
            }
        }
        if let limit { return Array(entities.prefix(limit)) }
        return entities
    }
}

// MARK: - UpcomingEventEntity

/// A date coming up on the ACCC merger register (determination, consultation, hearing, etc.).
struct UpcomingEventEntity: AppEntity, Transferable {
    nonisolated static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Upcoming Merger Date"),
        numericFormat: LocalizedStringResource("\(placeholder: .int) upcoming dates")
    )

    nonisolated static let defaultQuery = UpcomingEventEntityQuery()

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { entity in
            Data(entity.snapshot.transferText.utf8)
        }
        ProxyRepresentation(exporting: \.pageURL)
    }

    nonisolated let id: String
    nonisolated let snapshot: UpcomingEventSnapshot

    @Property(title: "Merger")
    var mergerName: String

    @Property(title: "Merger ID")
    var mergerId: String

    @Property(title: "Event")
    var detail: String

    @Property(title: "Kind")
    var kind: DateKind?

    @Property(title: "Date")
    var date: Date?

    @Property(title: "End Date")
    var endDate: Date?

    @Property(title: "Following")
    var isFollowing: Bool

    @Property(title: "Web Page")
    var webURL: URL

    nonisolated var pageURL: URL { snapshot.webURL }

    nonisolated var displayRepresentation: DisplayRepresentation {
        let day = Upcoming.dayLabel(Dates.day(snapshot.dateString).map { max($0, Dates.today()) })
        return DisplayRepresentation(
            title: "\(snapshot.mergerName)",
            subtitle: "\(day) · \(snapshot.detail)",
            image: .init(systemName: snapshot.symbolName)
        )
    }

    init(snapshot: UpcomingEventSnapshot) {
        self.id = snapshot.id
        self.snapshot = snapshot
        self.mergerName = snapshot.mergerName
        self.mergerId = snapshot.mergerId
        self.detail = snapshot.detail
        self.kind = snapshot.kind
        self.date = snapshot.date
        self.endDate = snapshot.endDate
        self.isFollowing = snapshot.isFollowing
        self.webURL = snapshot.webURL
    }

    init(event: UpcomingEvent, following: Bool) {
        self.init(snapshot: UpcomingEventSnapshot(event: event, following: following))
    }
}

struct UpcomingEventEntityQuery: EntityStringQuery {
    nonisolated init() {}

    @MainActor
    func entities(for identifiers: [String]) async throws -> [UpcomingEventEntity] {
        let wanted = Set(identifiers)
        let context = await IntentData.loadUpcoming()
        return context.events.compactMap { e in
            let entity = UpcomingEventEntity(event: e, following: context.followed.contains(e.mergerId))
            return wanted.contains(entity.id) ? entity : nil
        }
    }

    @MainActor
    func entities(matching string: String) async throws -> [UpcomingEventEntity] {
        let tokens = Search.tokens(string)
        let context = await IntentData.loadUpcoming()
        let filtered = context.events.filter { e in
            guard !tokens.isEmpty else { return true }
            let text = "\(e.mergerName) \(e.mergerId) \(Upcoming.detail(e))".lowercased()
            return tokens.allSatisfy(text.contains)
        }
        return filtered.prefix(25).map { UpcomingEventEntity(event: $0, following: context.followed.contains($0.mergerId)) }
    }

    @MainActor
    func suggestedEntities() async throws -> [UpcomingEventEntity] {
        let context = await IntentData.loadUpcoming()
        return context.events.prefix(15).map { UpcomingEventEntity(event: $0, following: context.followed.contains($0.mergerId)) }
    }
}

// MARK: - Shared Intent Data Loader

/// Resolves the live `AppModel` if the app is running, or falls back to the shared
/// app-group cache and defaults so intents work seamlessly in the background.
@MainActor
enum IntentData {
    static weak var liveModel: AppModel?

    static func repository() -> Repository {
        if let liveModel { return liveModel.repo }
        return Repository(source: SharedContainer.dataSource())
    }

    static func trackingState() -> TrackingState {
        if let liveModel { return liveModel.state }
        return SharedContainer.trackingState()
    }

    static func loadList() async -> (repo: Repository, mergers: [MergerSummary], state: TrackingState, followed: Set<String>) {
        let repo = repository()
        let mergers = await repo.cachedOrFetchList()
        let state = trackingState()
        return (repo, mergers, state, state.trackedSet)
    }

    static func loadIndustries() async -> (repo: Repository, industries: [IndustryEntry], state: TrackingState, followedCodes: Set<String>) {
        let repo = repository()
        let index = await repo.cachedOrFetchIndustries()
        let state = trackingState()
        return (repo, index?.industries ?? [], state, state.industryCodes)
    }

    static func loadUpcoming() async -> (events: [UpcomingEvent], followed: Set<String>) {
        let repo = repository()
        let all: [UpcomingEvent] = if let fetched = await repo.fetchUpcoming() {
            fetched
        } else {
            repo.upcoming.value ?? []
        }
        let followed = trackingState().trackedSet
        let active = Upcoming.events(all, config: UpcomingConfig(), followed: followed, limit: Upcoming.max)
        return (active, followed)
    }
}
