import AppIntents
import CoreSpotlight
import Foundation
import MergersKit

/// Wires onscreen awareness (`NSUserActivity` + `appEntityIdentifier`), Handoff,
/// and `IntentDonationManager` donations so Siri, Apple Intelligence, Spotlight,
/// and proactive suggestions understand what the user is viewing and doing.
@MainActor
enum SystemContext {
    static let viewMergerActivity = "fyi.mergers.app.viewMerger"
    static let viewIndustryActivity = "fyi.mergers.app.viewIndustry"
    static let viewPartyActivity = "fyi.mergers.app.viewParty"
    static let viewDigestActivity = "fyi.mergers.app.viewDigest"

    // MARK: - NSUserActivity configuration (Onscreen awareness + Handoff)

    static func configure(_ activity: NSUserActivity, merger m: MergerDetail, following: Bool) {
        let entity = MergerEntity(detail: m, following: following)
        activity.title = m.mergerName
        activity.webpageURL = URL(string: mergerPageURL(m.mergerId))
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = true
        activity.isEligibleForPrediction = true
        activity.targetContentIdentifier = SiteLink.merger(m.mergerId).appURL.absoluteString
        activity.userInfo = ["link": SiteLink.merger(m.mergerId).appURL.absoluteString]
        activity.contentAttributeSet = entity.attributeSet
        if #available(iOS 18.2, *) {
            activity.appEntityIdentifier = EntityIdentifier(for: MergerEntity.self, identifier: m.mergerId)
        }
    }

    static func configure(_ activity: NSUserActivity, industry node: IndustryNode, following: Bool) {
        let entry = IndustryEntry(code: node.code, name: node.name, mergerCount: node.count)
        let entity = IndustryEntity(entry: entry, following: following)
        activity.title = node.name
        activity.webpageURL = URL(string: industryPageURL(node.code))
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = true
        activity.isEligibleForPrediction = true
        activity.targetContentIdentifier = SiteLink.industry(node.code).appURL.absoluteString
        activity.userInfo = ["link": SiteLink.industry(node.code).appURL.absoluteString]
        activity.contentAttributeSet = entity.attributeSet
        if #available(iOS 18.2, *) {
            activity.appEntityIdentifier = EntityIdentifier(for: IndustryEntity.self, identifier: node.code)
        }
    }

    static func configure(_ activity: NSUserActivity, party: PartyRecord) {
        activity.title = party.canonicalName
        activity.webpageURL = URL(string: partyPageURL(party.id))
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = true
        activity.isEligibleForPrediction = true
        activity.targetContentIdentifier = SiteLink.party(party.id).appURL.absoluteString
        activity.userInfo = ["link": SiteLink.party(party.id).appURL.absoluteString]
    }

    static func configureDigest(_ activity: NSUserActivity, digest: Digest?) {
        activity.title = digest.flatMap(Digests.period).map { "Weekly digest · \($0)" } ?? "Weekly digest"
        activity.webpageURL = URL(string: digestPageURL)
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = true
        activity.isEligibleForPrediction = true
        activity.targetContentIdentifier = SiteLink.digest(section: nil).appURL.absoluteString
        activity.userInfo = ["link": SiteLink.digest(section: nil).appURL.absoluteString]
    }

    /// Resolves a URL from a continued `NSUserActivity` (Handoff, Spotlight, or prediction).
    static func url(from activity: NSUserActivity) -> URL? {
        if let link = activity.userInfo?["link"] as? String, let url = URL(string: link) {
            return url
        }
        if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String {
            if MergerIds.parse(id) == id { return SiteLink.merger(id).appURL }
            return SiteLink.industry(id).appURL
        }
        return activity.webpageURL
    }

    // MARK: - Intent Donations (Siri Suggestions & proactive learning)

    static func donateOpenMerger(_ detail: MergerDetail, following: Bool) {
        let intent = OpenMergerIntent(target: MergerEntity(detail: detail, following: following))
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    static func donateFollowMerger(_ entity: MergerEntity) {
        let intent = FollowMergerIntent(merger: entity)
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    static func donateOpenIndustry(_ node: IndustryNode, following: Bool) {
        let entry = IndustryEntry(code: node.code, name: node.name, mergerCount: node.count)
        let intent = OpenIndustryIntent(target: IndustryEntity(entry: entry, following: following))
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    static func donateFollowIndustry(code: String, name: String, mergerCount: Int) {
        let entry = IndustryEntry(code: code, name: name, mergerCount: mergerCount)
        let intent = FollowIndustryIntent(industry: IndustryEntity(entry: entry, following: true))
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    static func donateWeeklyDigest() {
        let intent = GetWeeklyDigestIntent()
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }
}
