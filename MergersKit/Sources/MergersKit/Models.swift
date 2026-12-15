import Foundation

// The JSON mergers.fyi publishes under /data/, field for field as the
// generator (accc-mergers: scripts/generate/static_data/) writes it. Only what
// the app shows is declared. Each type reads leniently (see Decoding.swift).

// MARK: - Shared pieces

public struct Party: Sendable, Hashable, Decodable {
    public var name: String = ""
    public var identifierType: String?
    public var identifier: String?
    public var partyPage: PartyPage?

    public init(name: String = "", identifierType: String? = nil, identifier: String? = nil, partyPage: PartyPage? = nil) {
        self.name = name
        self.identifierType = identifierType
        self.identifier = identifier
        self.partyPage = partyPage
    }

    enum CodingKeys: String, CodingKey {
        case name, identifier
        case identifierType = "identifier_type"
        case partyPage = "party_page"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.value(.name, "")
        identifierType = c.value(.identifierType)
        identifier = c.value(.identifier)
        partyPage = c.value(.partyPage)
    }

    /// The site's tidied name where it has one: the register shouts in capitals.
    public var displayName: String { partyPage?.name ?? name }
}

public struct PartyPage: Sendable, Hashable, Decodable {
    public var id: String = ""
    public var name: String = ""

    public init(id: String = "", name: String = "") {
        self.id = id
        self.name = name
    }

    enum CodingKeys: String, CodingKey { case id, name }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, "")
        name = c.value(.name, "")
    }
}

/// A party as a merger's page lists it: its name, and its page on the site if it has one.
public struct PartyName: Sendable, Hashable {
    public var name: String
    public var pageId: String?
}

extension Array where Element == Party {
    /// The names to show, each once, with the id of its party page. The
    /// register lists a company under each of its entities and spellings, and
    /// those that share a site page tidy to the same name. Of the entities that
    /// tidy to one name, the first with a page gives the link.
    public func displayParties() -> [PartyName] {
        var order: [String] = []
        var byName: [String: PartyName] = [:]
        for p in self {
            let name = p.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let page = p.partyPage?.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let pageId = (page?.isEmpty ?? true) ? nil : page
            let key = name.lowercased()
            if var existing = byName[key] {
                if existing.pageId == nil, let pageId { existing.pageId = pageId; byName[key] = existing }
            } else {
                order.append(key)
                byName[key] = PartyName(name: name, pageId: pageId)
            }
        }
        return order.compactMap { byName[$0] }
    }

    public func displayNames() -> [String] { displayParties().map(\.name) }
}

public struct AnzsicCode: Sendable, Hashable, Decodable {
    public var code: String = ""
    public var name: String = ""

    public init(code: String = "", name: String = "") {
        self.code = code
        self.name = name
    }

    enum CodingKeys: String, CodingKey { case code, name }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = c.value(.code, "")
        name = c.value(.name, "")
    }
}

public struct AppealSummary: Sendable, Hashable, Decodable {
    public var tribunalNumber: String?
    public var tribunalUrl: String?
    public var appealType: String?
    public var appellant: String?
    public var status: String?
    public var outcome: String?
    public var effectiveDetermination: String?
    public var filedDate: String?
    public var hearingDate: String?
    public var hearingEndDate: String?
    public var concludedDate: String?

    public init(
        tribunalNumber: String? = nil, tribunalUrl: String? = nil, appealType: String? = nil, appellant: String? = nil,
        status: String? = nil, outcome: String? = nil, effectiveDetermination: String? = nil, filedDate: String? = nil,
        hearingDate: String? = nil, hearingEndDate: String? = nil, concludedDate: String? = nil
    ) {
        self.tribunalNumber = tribunalNumber
        self.tribunalUrl = tribunalUrl
        self.appealType = appealType
        self.appellant = appellant
        self.status = status
        self.outcome = outcome
        self.effectiveDetermination = effectiveDetermination
        self.filedDate = filedDate
        self.hearingDate = hearingDate
        self.hearingEndDate = hearingEndDate
        self.concludedDate = concludedDate
    }

    enum CodingKeys: String, CodingKey {
        case appellant, status, outcome
        case tribunalNumber = "tribunal_number"
        case tribunalUrl = "tribunal_url"
        case appealType = "appeal_type"
        case effectiveDetermination = "effective_determination"
        case filedDate = "filed_date"
        case hearingDate = "hearing_date"
        case hearingEndDate = "hearing_end_date"
        case concludedDate = "concluded_date"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tribunalNumber = c.value(.tribunalNumber)
        tribunalUrl = c.value(.tribunalUrl)
        appealType = c.value(.appealType)
        appellant = c.value(.appellant)
        status = c.value(.status)
        outcome = c.value(.outcome)
        effectiveDetermination = c.value(.effectiveDetermination)
        filedDate = c.value(.filedDate)
        hearingDate = c.value(.hearingDate)
        hearingEndDate = c.value(.hearingEndDate)
        concludedDate = c.value(.concludedDate)
    }
}

// MARK: - mergers/list.json

public struct MergerList: Sendable, Decodable {
    public var mergers: [MergerSummary] = []

    enum CodingKeys: String, CodingKey { case mergers }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergers = c.list(.mergers)
    }
}

public struct MergerSummary: Sendable, Hashable, Identifiable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var status: String?
    public var acccDetermination: String?
    public var hasConditions: Bool = false
    public var isWaiver: Bool = false
    public var underAppeal: Bool = false
    public var isRefiled: Bool = false
    public var reachedPhase2: Bool = false
    public var effectiveNotificationDatetime: String?
    public var determinationPublicationDate: String?
    public var endOfDeterminationPeriod: String?
    public var latestEventDate: String?
    public var pageModifiedDatetime: String?
    public var stage: String?
    public var acquirers: [Party] = []
    public var targets: [Party] = []
    public var otherParties: [Party] = []
    public var anzsicCodes: [AnzsicCode] = []
    public var appeal: AppealSummary?

    public var id: String { mergerId }

    public init(
        mergerId: String, mergerName: String = "", status: String? = nil, acccDetermination: String? = nil,
        hasConditions: Bool = false, isWaiver: Bool = false, underAppeal: Bool = false, isRefiled: Bool = false,
        reachedPhase2: Bool = false, effectiveNotificationDatetime: String? = nil,
        determinationPublicationDate: String? = nil, endOfDeterminationPeriod: String? = nil,
        latestEventDate: String? = nil, pageModifiedDatetime: String? = nil, stage: String? = nil,
        acquirers: [Party] = [], targets: [Party] = [], otherParties: [Party] = [], anzsicCodes: [AnzsicCode] = [],
        appeal: AppealSummary? = nil
    ) {
        self.mergerId = mergerId
        self.mergerName = mergerName
        self.status = status
        self.acccDetermination = acccDetermination
        self.hasConditions = hasConditions
        self.isWaiver = isWaiver
        self.underAppeal = underAppeal
        self.isRefiled = isRefiled
        self.reachedPhase2 = reachedPhase2
        self.effectiveNotificationDatetime = effectiveNotificationDatetime
        self.determinationPublicationDate = determinationPublicationDate
        self.endOfDeterminationPeriod = endOfDeterminationPeriod
        self.latestEventDate = latestEventDate
        self.pageModifiedDatetime = pageModifiedDatetime
        self.stage = stage
        self.acquirers = acquirers
        self.targets = targets
        self.otherParties = otherParties
        self.anzsicCodes = anzsicCodes
        self.appeal = appeal
    }

    enum CodingKeys: String, CodingKey {
        case status, stage, acquirers, targets, appeal
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case acccDetermination = "accc_determination"
        case hasConditions = "has_conditions"
        case isWaiver = "is_waiver"
        case underAppeal = "under_appeal"
        case isRefiled = "is_refiled"
        case reachedPhase2 = "reached_phase_2"
        case effectiveNotificationDatetime = "effective_notification_datetime"
        case determinationPublicationDate = "determination_publication_date"
        case endOfDeterminationPeriod = "end_of_determination_period"
        case latestEventDate = "latest_event_date"
        case pageModifiedDatetime = "page_modified_datetime"
        case otherParties = "other_parties"
        case anzsicCodes = "anzsic_codes"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        status = c.value(.status)
        acccDetermination = c.value(.acccDetermination)
        hasConditions = c.value(.hasConditions, false)
        isWaiver = c.value(.isWaiver, false)
        underAppeal = c.value(.underAppeal, false)
        isRefiled = c.value(.isRefiled, false)
        reachedPhase2 = c.value(.reachedPhase2, false)
        effectiveNotificationDatetime = c.value(.effectiveNotificationDatetime)
        determinationPublicationDate = c.value(.determinationPublicationDate)
        endOfDeterminationPeriod = c.value(.endOfDeterminationPeriod)
        latestEventDate = c.value(.latestEventDate)
        pageModifiedDatetime = c.value(.pageModifiedDatetime)
        stage = c.value(.stage)
        acquirers = c.list(.acquirers)
        targets = c.list(.targets)
        otherParties = c.list(.otherParties)
        anzsicCodes = c.list(.anzsicCodes)
        appeal = c.value(.appeal)
    }
}

// MARK: - mergers/{id}.json

public struct MergerDetail: Sendable, Hashable, Identifiable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var url: String?
    public var status: String?
    public var stage: String?
    public var acccDetermination: String?
    public var hasConditions: Bool = false
    public var isWaiver: Bool = false
    public var effectiveNotificationDatetime: String?
    public var originalNotificationDatetime: String?
    public var endOfDeterminationPeriod: String?
    public var determinationPublicationDate: String?
    public var consultationResponseDueDate: String?
    public var competitionConcernsNoticeDate: String?
    public var ceasedDate: String?
    public var assessmentRecommencedDate: String?
    public var phase1Determination: String?
    public var phase1DeterminationDate: String?
    public var phase2Determination: String?
    public var phase2DeterminationDate: String?
    public var publicBenefitApplicationDate: String?
    public var publicBenefitInProgress: Bool = false
    public var publicBenefitAssessmentDate: String?
    public var publicBenefitResponseDate: String?
    public var publicBenefitsDetermination: String?
    public var publicBenefitsDeterminationDate: String?
    public var acquirers: [Party] = []
    public var targets: [Party] = []
    public var otherParties: [Party] = []
    public var anzsicCodes: [AnzsicCode] = []
    public var mergerDescription: String?
    public var events: [MergerEvent] = []
    public var similarMergers: [SimilarMerger] = []
    public var relatedMerger: RelatedMerger?
    public var comments: [Comment] = []
    public var phase1Estimate: Phase1Estimate?
    public var underAppeal: Bool = false
    public var appeal: AppealSummary?
    public var appeals: [AppealSummary] = []
    public var underJudicialReview: Bool = false
    public var judicialReviews: [JudicialReview] = []

    public var id: String { mergerId }

    public init(mergerId: String, mergerName: String = "") {
        self.mergerId = mergerId
        self.mergerName = mergerName
    }

    enum CodingKeys: String, CodingKey {
        case url, status, stage, acquirers, targets, events, comments, appeal, appeals
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case acccDetermination = "accc_determination"
        case hasConditions = "has_conditions"
        case isWaiver = "is_waiver"
        case effectiveNotificationDatetime = "effective_notification_datetime"
        case originalNotificationDatetime = "original_notification_datetime"
        case endOfDeterminationPeriod = "end_of_determination_period"
        case determinationPublicationDate = "determination_publication_date"
        case consultationResponseDueDate = "consultation_response_due_date"
        case competitionConcernsNoticeDate = "competition_concerns_notice_date"
        case ceasedDate = "ceased_date"
        case assessmentRecommencedDate = "assessment_recommenced_date"
        case phase1Determination = "phase_1_determination"
        case phase1DeterminationDate = "phase_1_determination_date"
        case phase2Determination = "phase_2_determination"
        case phase2DeterminationDate = "phase_2_determination_date"
        case publicBenefitApplicationDate = "public_benefit_application_date"
        case publicBenefitInProgress = "public_benefit_in_progress"
        case publicBenefitAssessmentDate = "public_benefit_assessment_date"
        case publicBenefitResponseDate = "public_benefit_response_date"
        case publicBenefitsDetermination = "public_benefits_determination"
        case publicBenefitsDeterminationDate = "public_benefits_determination_date"
        case otherParties = "other_parties"
        case anzsicCodes = "anzsic_codes"
        case mergerDescription = "merger_description"
        case similarMergers = "similar_mergers"
        case relatedMerger = "related_merger"
        case phase1Estimate = "phase_1_estimate"
        case underAppeal = "under_appeal"
        case underJudicialReview = "under_judicial_review"
        case judicialReviews = "judicial_reviews"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        url = c.value(.url)
        status = c.value(.status)
        stage = c.value(.stage)
        acccDetermination = c.value(.acccDetermination)
        hasConditions = c.value(.hasConditions, false)
        isWaiver = c.value(.isWaiver, false)
        effectiveNotificationDatetime = c.value(.effectiveNotificationDatetime)
        originalNotificationDatetime = c.value(.originalNotificationDatetime)
        endOfDeterminationPeriod = c.value(.endOfDeterminationPeriod)
        determinationPublicationDate = c.value(.determinationPublicationDate)
        consultationResponseDueDate = c.value(.consultationResponseDueDate)
        competitionConcernsNoticeDate = c.value(.competitionConcernsNoticeDate)
        ceasedDate = c.value(.ceasedDate)
        assessmentRecommencedDate = c.value(.assessmentRecommencedDate)
        phase1Determination = c.value(.phase1Determination)
        phase1DeterminationDate = c.value(.phase1DeterminationDate)
        phase2Determination = c.value(.phase2Determination)
        phase2DeterminationDate = c.value(.phase2DeterminationDate)
        publicBenefitApplicationDate = c.value(.publicBenefitApplicationDate)
        publicBenefitInProgress = c.value(.publicBenefitInProgress, false)
        publicBenefitAssessmentDate = c.value(.publicBenefitAssessmentDate)
        publicBenefitResponseDate = c.value(.publicBenefitResponseDate)
        publicBenefitsDetermination = c.value(.publicBenefitsDetermination)
        publicBenefitsDeterminationDate = c.value(.publicBenefitsDeterminationDate)
        acquirers = c.list(.acquirers)
        targets = c.list(.targets)
        otherParties = c.list(.otherParties)
        anzsicCodes = c.list(.anzsicCodes)
        mergerDescription = c.value(.mergerDescription)
        events = c.list(.events)
        similarMergers = c.list(.similarMergers)
        relatedMerger = c.value(.relatedMerger)
        comments = c.list(.comments)
        phase1Estimate = c.value(.phase1Estimate)
        underAppeal = c.value(.underAppeal, false)
        appeal = c.value(.appeal)
        appeals = c.list(.appeals)
        underJudicialReview = c.value(.underJudicialReview, false)
        judicialReviews = c.list(.judicialReviews)
    }
}

public struct MergerEvent: Sendable, Hashable, Decodable {
    public var date: String?
    public var title: String?
    public var displayTitle: String?
    public var url: String?
    public var urlGh: String?
    public var phase: String?
    public var status: String?
    public var isDeterminationEvent: Bool = false
    public var isQuestionnaireEvent: Bool = false
    public var isAppeal: Bool = false
    public var appealBaseTitle: String?
    /// Dates the event carried before a re-upload re-dated it (the site's `previous_dates`).
    public var previousDates: [String] = []
    public var determinationTableContent: [TableItem] = []
    public var determinationStatementOfReasons: [StatementBlock] = []

    public init(
        date: String? = nil, title: String? = nil, displayTitle: String? = nil, url: String? = nil,
        urlGh: String? = nil, isDeterminationEvent: Bool = false, isAppeal: Bool = false, previousDates: [String] = [],
        determinationTableContent: [TableItem] = [], determinationStatementOfReasons: [StatementBlock] = []
    ) {
        self.date = date
        self.title = title
        self.displayTitle = displayTitle
        self.url = url
        self.urlGh = urlGh
        self.isDeterminationEvent = isDeterminationEvent
        self.isAppeal = isAppeal
        self.previousDates = previousDates
        self.determinationTableContent = determinationTableContent
        self.determinationStatementOfReasons = determinationStatementOfReasons
    }

    enum CodingKeys: String, CodingKey {
        case date, title, url, phase, status
        case displayTitle = "display_title"
        case urlGh = "url_gh"
        case isDeterminationEvent = "is_determination_event"
        case isQuestionnaireEvent = "is_questionnaire_event"
        case isAppeal = "is_appeal"
        case appealBaseTitle = "appeal_base_title"
        case previousDates = "previous_dates"
        case determinationTableContent = "determination_table_content"
        case determinationStatementOfReasons = "determination_statement_of_reasons"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = c.value(.date)
        title = c.value(.title)
        displayTitle = c.value(.displayTitle)
        url = c.value(.url)
        urlGh = c.value(.urlGh)
        phase = c.value(.phase)
        status = c.value(.status)
        isDeterminationEvent = c.value(.isDeterminationEvent, false)
        isQuestionnaireEvent = c.value(.isQuestionnaireEvent, false)
        isAppeal = c.value(.isAppeal, false)
        appealBaseTitle = c.value(.appealBaseTitle)
        previousDates = c.list(.previousDates)
        determinationTableContent = c.list(.determinationTableContent)
        determinationStatementOfReasons = c.list(.determinationStatementOfReasons)
    }

    /// What the timeline calls it: the site's tidied title, else the register's.
    public var label: String { displayTitle ?? title ?? "" }
}

public struct TableItem: Sendable, Hashable, Decodable {
    public var item: String?
    public var details: String?

    public init(item: String? = nil, details: String? = nil) {
        self.item = item
        self.details = details
    }

    enum CodingKeys: String, CodingKey { case item, details }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        item = c.value(.item)
        details = c.value(.details)
    }
}

/// One item of a statement block's list: a bullet's text, or a lettered item.
public enum StatementItem: Sendable, Hashable, Decodable {
    case text(String)
    case lettered(letter: String, text: String)
    case other

    enum CodingKeys: String, CodingKey { case letter, text }

    public init(from decoder: Decoder) throws {
        if let s = try? decoder.singleValueContainer().decode(String.self) {
            self = .text(s)
        } else if let c = try? decoder.container(keyedBy: CodingKeys.self),
                  let letter: String = c.value(.letter), let text: String = c.value(.text) {
            self = .lettered(letter: letter, text: text)
        } else {
            self = .other
        }
    }
}

/// One block of a detailed determination's "Statement of reasons", as the
/// site's parser (scripts/parse/parse_determination.py) classifies it:
/// `heading`, `paragraph` (with an optional `number`), `bullet_list` (`items`
/// are strings, `sub_items` aligned with them) or `lettered_list` (`items` are
/// `{letter, text}` objects).
public struct StatementBlock: Sendable, Hashable, Decodable {
    public var type: String?
    public var text: String?
    public var number: String?
    public var items: [StatementItem] = []
    public var subItems: [[String]] = []

    public init(type: String? = nil, text: String? = nil, number: String? = nil, items: [StatementItem] = [], subItems: [[String]] = []) {
        self.type = type
        self.text = text
        self.number = number
        self.items = items
        self.subItems = subItems
    }

    enum CodingKeys: String, CodingKey {
        case type, text, number, items
        case subItems = "sub_items"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.value(.type)
        text = c.value(.text)
        // A paragraph's number is sometimes written as a number.
        number = c.value(.number) ?? (c.value(.number) as Int?).map(String.init)
        items = c.list(.items)
        subItems = c.value(.subItems, [])
    }
}

public struct SimilarMerger: Sendable, Hashable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var acccDetermination: String?
    public var status: String?

    enum CodingKeys: String, CodingKey {
        case status
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case acccDetermination = "accc_determination"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        acccDetermination = c.value(.acccDetermination)
        status = c.value(.status)
    }
}

public struct RelatedMerger: Sendable, Hashable, Decodable {
    public var mergerId: String?
    public var relationship: String?
    public var mergerName: String?
    /// A pair's hand-written wording (related_mergers.json's from_label / to_label), over `relatedMergerLabels`.
    public var label: String?

    public init(mergerId: String? = nil, relationship: String? = nil, mergerName: String? = nil, label: String? = nil) {
        self.mergerId = mergerId
        self.relationship = relationship
        self.mergerName = mergerName
        self.label = label
    }

    enum CodingKeys: String, CodingKey {
        case relationship, label
        case mergerId = "merger_id"
        case mergerName = "merger_name"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = c.value(.mergerId)
        relationship = c.value(.relationship)
        mergerName = c.value(.mergerName)
        label = c.value(.label)
    }

    /// What the link says, as the site's relatedMergerLabel (pages/MergerDetail.jsx).
    public var text: String {
        if let label, !label.trimmingCharacters(in: .whitespaces).isEmpty { return label }
        return relationship.flatMap { relatedMergerLabels[$0] } ?? relatedMergerLabels["refiled_from"]!
    }
}

/// The site's RELATED_MERGER_LABELS (pages/MergerDetail.jsx), by `relationship`: keep the two in step.
public let relatedMergerLabels: [String: String] = [
    "refiled_as": "Waiver declined – subsequently notified",
    "refiled_from": "Originally filed as a waiver application",
    "suspended_refiled_as": "Assessment suspended – subsequently refiled",
    "suspended_refiled_from": "Refiled after an earlier assessment was suspended",
    "resubmitted_as": "Subsequently resubmitted as a separate matter",
    "resubmitted_from": "Resubmission of an earlier application",
]

public struct Comment: Sendable, Hashable, Decodable {
    public var commentary: String = ""
    public var date: String?
    public var author: String?

    enum CodingKeys: String, CodingKey { case commentary, date, author }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commentary = c.value(.commentary, "")
        date = c.value(.date)
        author = c.value(.author)
    }
}

public struct Phase1Estimate: Sendable, Hashable, Decodable {
    public var expectedBusinessDays: Int?
    public var rangeBusinessDays: [Int] = []
    public var sampleSize: Int?

    enum CodingKeys: String, CodingKey {
        case expectedBusinessDays = "expected_business_days"
        case rangeBusinessDays = "range_business_days"
        case sampleSize = "sample_size"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        expectedBusinessDays = c.value(.expectedBusinessDays)
        rangeBusinessDays = c.value(.rangeBusinessDays, [])
        sampleSize = c.value(.sampleSize)
    }
}

public struct JudicialReview: Sendable, Hashable, Decodable {
    public var caseNumber: String?
    public var caseUrl: String?
    public var applicant: String?
    public var filedDate: String?
    public var status: String?
    public var outcome: String?
    public var concludedDate: String?
    public var court: String?
    public var listings: [CourtListing] = []

    public init(status: String? = nil, listings: [CourtListing] = []) {
        self.status = status
        self.listings = listings
    }

    enum CodingKeys: String, CodingKey {
        case applicant, status, outcome, court, listings
        case caseNumber = "case_number"
        case caseUrl = "case_url"
        case filedDate = "filed_date"
        case concludedDate = "concluded_date"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        caseNumber = c.value(.caseNumber)
        caseUrl = c.value(.caseUrl)
        applicant = c.value(.applicant)
        filedDate = c.value(.filedDate)
        status = c.value(.status)
        outcome = c.value(.outcome)
        concludedDate = c.value(.concludedDate)
        court = c.value(.court)
        listings = c.list(.listings)
    }
}

public struct CourtListing: Sendable, Hashable, Decodable {
    public var date: String?
    public var time: String?
    public var reason: String?
    public var location: String?
    public var outcome: String?
    public var hearing: Bool = false

    public init(date: String? = nil, hearing: Bool = false) {
        self.date = date
        self.hearing = hearing
    }

    enum CodingKeys: String, CodingKey { case date, time, reason, location, outcome, hearing }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = c.value(.date)
        time = c.value(.time)
        reason = c.value(.reason)
        location = c.value(.location)
        outcome = c.value(.outcome)
        hearing = c.value(.hearing, false)
    }
}

// MARK: - stats.json

public struct Stats: Sendable, Hashable, Decodable {
    public var totalMergers: Int = 0
    public var totalWaivers: Int = 0
    public var byStatus: [String: Int] = [:]
    public var byDetermination: [String: Int] = [:]
    public var recentMergers: [RecentMerger] = []
    public var recentDeterminations: [RecentDetermination] = []

    enum CodingKeys: String, CodingKey {
        case totalMergers = "total_mergers"
        case totalWaivers = "total_waivers"
        case byStatus = "by_status"
        case byDetermination = "by_determination"
        case recentMergers = "recent_mergers"
        case recentDeterminations = "recent_determinations"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalMergers = c.value(.totalMergers, 0)
        totalWaivers = c.value(.totalWaivers, 0)
        byStatus = c.value(.byStatus, [:])
        byDetermination = c.value(.byDetermination, [:])
        recentMergers = c.list(.recentMergers)
        recentDeterminations = c.list(.recentDeterminations)
    }
}

public struct RecentMerger: Sendable, Hashable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var status: String?
    public var acccDetermination: String?
    public var effectiveNotificationDatetime: String?
    public var isWaiver: Bool = false

    enum CodingKeys: String, CodingKey {
        case status
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case acccDetermination = "accc_determination"
        case effectiveNotificationDatetime = "effective_notification_datetime"
        case isWaiver = "is_waiver"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        status = c.value(.status)
        acccDetermination = c.value(.acccDetermination)
        effectiveNotificationDatetime = c.value(.effectiveNotificationDatetime)
        isWaiver = c.value(.isWaiver, false)
    }
}

public struct RecentDetermination: Sendable, Hashable, Decodable {
    public var mergerId: String
    public var mergerName: String = ""
    public var determination: String?
    public var determinationDate: String?
    public var isWaiver: Bool = false
    public var stage: String?
    public var hasConditions: Bool = false

    enum CodingKeys: String, CodingKey {
        case determination, stage
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case determinationDate = "determination_date"
        case isWaiver = "is_waiver"
        case hasConditions = "has_conditions"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mergerId = try c.decode(String.self, forKey: .mergerId)
        mergerName = c.value(.mergerName, "")
        determination = c.value(.determination)
        determinationDate = c.value(.determinationDate)
        isWaiver = c.value(.isWaiver, false)
        stage = c.value(.stage)
        hasConditions = c.value(.hasConditions, false)
    }
}

// MARK: - analysis.json (only current_status, the /current-status page)

public struct Analysis: Sendable, Decodable {
    public var currentStatus: CurrentStatus?

    enum CodingKeys: String, CodingKey { case currentStatus = "current_status" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        currentStatus = c.value(.currentStatus)
    }
}

public struct CurrentStatus: Sendable, Decodable {
    public var asAt: String?
    public var windows: [StatusWindow] = []

    enum CodingKeys: String, CodingKey {
        case windows
        case asAt = "as_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        asAt = c.value(.asAt)
        windows = c.list(.windows)
    }
}

/// Decision times for the matters decided in the last `days` days.
public struct StatusWindow: Sendable, Hashable, Decodable {
    public var days: Int = 0
    public var notifications = WindowDurations()
    public var waivers = WindowDurations()

    enum CodingKeys: String, CodingKey { case days, notifications, waivers }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = c.value(.days, 0)
        notifications = c.value(.notifications, WindowDurations())
        waivers = c.value(.waivers, WindowDurations())
    }
}

/// Business days; `medianDelta` is against the all-time median (positive is slower).
public struct WindowDurations: Sendable, Hashable, Decodable {
    public var median: Double?
    public var p90: Int?
    public var count: Int = 0
    public var medianDelta: Double?

    public init() {}

    enum CodingKeys: String, CodingKey {
        case median, p90, count
        case medianDelta = "median_delta"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        median = c.value(.median)
        p90 = c.value(.p90) ?? (c.value(.p90) as Double?).map { Int($0) }
        count = c.value(.count, 0)
        medianDelta = c.value(.medianDelta)
    }
}

// MARK: - upcoming-events.json

public struct UpcomingEvents: Sendable, Decodable {
    public var events: [UpcomingEvent] = []

    enum CodingKeys: String, CodingKey { case events }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        events = c.list(.events)
    }
}

public struct UpcomingEvent: Sendable, Hashable, Decodable {
    public var type: String?
    public var eventTypeDisplay: String?
    public var date: String?
    public var endDate: String?
    public var mergerId: String = ""
    public var mergerName: String = ""
    public var stage: String?
    public var isWaiver: Bool = false

    public init(
        type: String? = nil, eventTypeDisplay: String? = nil, date: String? = nil, endDate: String? = nil,
        mergerId: String = "", mergerName: String = "", stage: String? = nil, isWaiver: Bool = false
    ) {
        self.type = type
        self.eventTypeDisplay = eventTypeDisplay
        self.date = date
        self.endDate = endDate
        self.mergerId = mergerId
        self.mergerName = mergerName
        self.stage = stage
        self.isWaiver = isWaiver
    }

    enum CodingKeys: String, CodingKey {
        case type, date, stage
        case eventTypeDisplay = "event_type_display"
        case endDate = "end_date"
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case isWaiver = "is_waiver"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.value(.type)
        eventTypeDisplay = c.value(.eventTypeDisplay)
        date = c.value(.date)
        endDate = c.value(.endDate)
        mergerId = c.value(.mergerId, "")
        mergerName = c.value(.mergerName, "")
        stage = c.value(.stage)
        isWaiver = c.value(.isWaiver, false)
    }
}

// MARK: - recent-events.json

public struct RecentEvents: Sendable, Decodable {
    public var events: [RecentEvent] = []

    enum CodingKeys: String, CodingKey { case events }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        events = c.list(.events)
    }
}

/// One register event from the last two weeks; `type` is the site's classify() (recent_events.py).
public struct RecentEvent: Sendable, Hashable, Decodable {
    public var type: String?
    public var title: String?
    public var date: String?
    public var mergerId: String = ""
    public var mergerName: String = ""
    public var stage: String?
    public var isWaiver: Bool = false

    public init(type: String? = nil, title: String? = nil, date: String? = nil, mergerId: String = "", mergerName: String = "") {
        self.type = type
        self.title = title
        self.date = date
        self.mergerId = mergerId
        self.mergerName = mergerName
    }

    enum CodingKeys: String, CodingKey {
        case type, title, date, stage
        case mergerId = "merger_id"
        case mergerName = "merger_name"
        case isWaiver = "is_waiver"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.value(.type)
        title = c.value(.title)
        date = c.value(.date)
        mergerId = c.value(.mergerId, "")
        mergerName = c.value(.mergerName, "")
        stage = c.value(.stage)
        isWaiver = c.value(.isWaiver, false)
    }
}

// MARK: - phase2.json (only which matters are current)

public struct Phase2Feed: Sendable, Decodable {
    public var current: [String] = []

    enum CodingKeys: String, CodingKey { case current }
    enum MatterKeys: String, CodingKey { case mergerId = "merger_id" }

    struct Matter: Decodable {
        var mergerId: String?
        init(from decoder: Decoder) throws {
            mergerId = try decoder.container(keyedBy: MatterKeys.self).value(.mergerId)
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        current = (c.list(.current) as [Matter]).compactMap(\.mergerId)
    }
}
