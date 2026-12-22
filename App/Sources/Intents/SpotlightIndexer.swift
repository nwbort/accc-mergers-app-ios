import AppIntents
@preconcurrency import CoreSpotlight
import Foundation
import MergersKit

/// Keeps Spotlight (and Apple Intelligence's on-device semantic index) up to date
/// with the ACCC merger register and ANZSIC industries using a named `CSSearchableIndex`.
///
/// Followed mergers and matters currently under assessment get higher priority so
/// Spotlight ranks the user's active interests first.
final class SpotlightIndexer: NSObject, @unchecked Sendable {
    static let shared = SpotlightIndexer()

    nonisolated static let indexName = "fyi.mergers.app"
    nonisolated static let mergerDomain = "fyi.mergers.app.merger"
    nonisolated static let industryDomain = "fyi.mergers.app.industry"

    private let index: CSSearchableIndex
    private var lastMergerFingerprint: String?
    private var lastIndustryFingerprint: String?

    private override init() {
        self.index = CSSearchableIndex(name: Self.indexName)
        super.init()
        self.index.indexDelegate = self
    }

    /// Indexes all known mergers from `list.json` as `IndexedEntity` items,
    /// skipping redundant writes when nothing relevant changed.
    func indexMergers(_ mergers: [MergerSummary], followed: Set<String>, force: Bool = false) async {
        guard CSSearchableIndex.isIndexingAvailable(), !mergers.isEmpty else { return }
        let fingerprint = mergerFingerprint(mergers, followed: followed)
        if !force && fingerprint == lastMergerFingerprint { return }
        lastMergerFingerprint = fingerprint

        var followedEntities: [MergerEntity] = []
        var activeEntities: [MergerEntity] = []
        var archiveEntities: [MergerEntity] = []

        for m in mergers {
            let isFollowed = followed.contains(m.mergerId)
            let entity = MergerEntity(summary: m, following: isFollowed)
            if isFollowed {
                followedEntities.append(entity)
            } else if m.status == Status.underAssessment || m.underAppeal {
                activeEntities.append(entity)
            } else {
                archiveEntities.append(entity)
            }
        }

        // Index in priority tiers: followed > active/under-appeal > decided archive.
        if !followedEntities.isEmpty {
            try? await index.indexAppEntities(followedEntities, priority: 3)
        }
        if !activeEntities.isEmpty {
            try? await index.indexAppEntities(activeEntities, priority: 2)
        }
        if !archiveEntities.isEmpty {
            try? await index.indexAppEntities(archiveEntities, priority: 1)
        }
    }

    /// Updates a single merger in Spotlight (e.g. after viewing its full detail or toggling follow).
    func indexMerger(_ detail: MergerDetail, following: Bool) async {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let entity = MergerEntity(detail: detail, following: following)
        let priority = following ? 3 : (detail.status == Status.underAssessment || detail.underAppeal ? 2 : 1)
        try? await index.indexAppEntities([entity], priority: priority)
    }

    /// Indexes all ANZSIC industries from `industries.json` as `IndexedEntity` items.
    func indexIndustries(_ entries: [IndustryEntry], followed: Set<String>, force: Bool = false) async {
        guard CSSearchableIndex.isIndexingAvailable(), !entries.isEmpty else { return }
        let fingerprint = industryFingerprint(entries, followed: followed)
        if !force && fingerprint == lastIndustryFingerprint { return }
        lastIndustryFingerprint = fingerprint

        let followedEntities = entries.filter { followed.contains($0.code) }.map { IndustryEntity(entry: $0, following: true) }
        let otherEntities = entries.filter { !followed.contains($0.code) }.map { IndustryEntity(entry: $0, following: false) }

        if !followedEntities.isEmpty {
            try? await index.indexAppEntities(followedEntities, priority: 3)
        }
        if !otherEntities.isEmpty {
            try? await index.indexAppEntities(otherEntities, priority: 1)
        }
    }

    private func mergerFingerprint(_ mergers: [MergerSummary], followed: Set<String>) -> String {
        let latest = mergers.compactMap(\.pageModifiedDatetime).max() ?? ""
        let followedSorted = followed.sorted().joined(separator: ",")
        return "\(mergers.count)|\(latest)|\(followedSorted)"
    }

    private func industryFingerprint(_ entries: [IndustryEntry], followed: Set<String>) -> String {
        let total = entries.reduce(0) { $0 + $1.mergerCount }
        let followedSorted = followed.sorted().joined(separator: ",")
        return "\(entries.count)|\(total)|\(followedSorted)"
    }
}

extension SpotlightIndexer: CSSearchableIndexDelegate {
    nonisolated func searchableIndex(_ searchableIndex: CSSearchableIndex, reindexAllSearchableItemsWithAcknowledgementHandler acknowledgementHandler: @escaping () -> Void) {
        nonisolated(unsafe) let done = acknowledgementHandler
        Task { @MainActor in
            let mergers = await IntentData.loadList()
            await SpotlightIndexer.shared.indexMergers(mergers.mergers, followed: mergers.followed, force: true)
            let industries = await IntentData.loadIndustries()
            await SpotlightIndexer.shared.indexIndustries(industries.industries, followed: industries.followedCodes, force: true)
            done()
        }
    }

    nonisolated func searchableIndex(_ searchableIndex: CSSearchableIndex, reindexSearchableItemsWithIdentifiers identifiers: [String], acknowledgementHandler: @escaping () -> Void) {
        nonisolated(unsafe) let done = acknowledgementHandler
        Task { @MainActor in
            let mergers = await IntentData.loadList()
            let wanted = Set(identifiers)
            let matchedMergers = mergers.mergers.filter { wanted.contains($0.mergerId) }
            if !matchedMergers.isEmpty {
                await SpotlightIndexer.shared.indexMergers(matchedMergers, followed: mergers.followed, force: true)
            }
            let industries = await IntentData.loadIndustries()
            let matchedIndustries = industries.industries.filter { wanted.contains($0.code) }
            if !matchedIndustries.isEmpty {
                await SpotlightIndexer.shared.indexIndustries(matchedIndustries, followed: industries.followedCodes, force: true)
            }
            done()
        }
    }
}
