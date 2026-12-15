import Foundation

/// The kinds of event recent-events.json carries, as the site's
/// frontend/src/constants/recentEventTypes.js: a label and whether the
/// dashboard's Recent events list shows it. Keep the two in step.
///
/// The feed publishes every type; hidden here, as on the site, are
/// notifications, phase 1 and waiver determinations (the dashboard already
/// lists them) and the routine phase 1 consultation every notification gets.
///
/// Declaration order is significance: within a day the most consequential
/// events come first (`rank`).
public enum RecentEventType: String, Sendable, CaseIterable {
    case tribunal
    case federalCourt = "federal_court"
    case phase2Determination = "phase_2_determination"
    case reasons
    case undertakingAccepted = "undertaking_accepted"
    case ceased
    case phase2Referral = "phase_2_referral"
    case competitionConcerns = "competition_concerns"
    case publicBenefit = "public_benefit"
    case remedyOffer = "remedy_offer"
    case remedyQuestionnaire = "remedy_questionnaire"
    case phase2Consultation = "phase_2_consultation"
    case materiallyIncomplete = "materially_incomplete"
    case notificationCompleted = "notification_completed"
    case timelineExtension = "timeline_extension"
    case other
    case phase1Determination = "phase_1_determination"
    case waiverDetermination = "waiver_determination"
    case notified
    case questionnaire

    public var label: String {
        switch self {
        case .tribunal: "Tribunal"
        case .federalCourt: "Federal Court"
        case .phase2Determination: "Phase 2 determination"
        case .reasons: "Reasons"
        case .undertakingAccepted: "Undertaking accepted"
        case .ceased: "Ceased"
        case .phase2Referral: "Phase 2 referral"
        case .competitionConcerns: "Concerns notice"
        case .publicBenefit: "Public benefit"
        case .remedyOffer: "Remedy offer"
        case .remedyQuestionnaire: "Remedy consultation"
        case .phase2Consultation: "Phase 2 consultation"
        case .materiallyIncomplete: "Materially incomplete"
        case .notificationCompleted: "Notification re-completed"
        case .timelineExtension: "Timeline extended"
        case .other: "Other"
        case .phase1Determination: "Phase 1 determination"
        case .waiverDetermination: "Waiver determination"
        case .notified: "Notified"
        case .questionnaire: "Consultation"
        }
    }

    public var shown: Bool {
        switch self {
        case .phase1Determination, .waiverDetermination, .notified, .questionnaire: false
        default: true
        }
    }

    public var rank: Int { Self.allCases.firstIndex(of: self)! }

    /// A type this app doesn't know yet (the site's classifier grew one) reads as Other rather than vanishing.
    public static func of(_ key: String?) -> RecentEventType { key.flatMap(Self.init(rawValue:)) ?? .other }
}

public enum RecentEventDays {
    /// The events the dashboard lists, a day at a time (YYYY-MM-DD), newest
    /// day first, and within a day the most significant type first, then by
    /// matter so the order is stable (RecentEventsTimeline.jsx).
    public static func of(_ events: [RecentEvent]) -> [(day: String, events: [RecentEvent])] {
        let shown = events
            .filter { RecentEventType.of($0.type).shown && Dates.day($0.date) != nil }
            .sorted { a, b in
                let da = String(a.date!.prefix(10)), db = String(b.date!.prefix(10))
                if da != db { return da > db }
                let ra = RecentEventType.of(a.type).rank, rb = RecentEventType.of(b.type).rank
                if ra != rb { return ra < rb }
                return a.mergerName < b.mergerName
            }
        var out: [(day: String, events: [RecentEvent])] = []
        for e in shown {
            let d = String(e.date!.prefix(10))
            if out.last?.day == d { out[out.count - 1].events.append(e) } else { out.append((d, [e])) }
        }
        return out
    }
}
