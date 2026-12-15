import Foundation
import Testing
@testable import MergersKit

/// The follow check against the snapshot, with the site changing under it.
/// In the LogicTests suite so it shares its serialized, pinned clock.
extension LogicTests {
    @MainActor
    struct Rig {
        let site = Fixtures()
        let store = TrackingStore(persistence: MemoryPersistence())
        let repo: Repository
        let tracker: Tracker

        init() {
            repo = Repository(source: site)
            tracker = Tracker(repo: repo, store: store)
        }
    }

    /// A fixture's JSON, changed.
    static func edited(_ path: String, _ change: (inout [String: Any]) -> Void) -> String {
        var json = try! JSONSerialization.jsonObject(with: Fixtures.read(path)!) as! [String: Any]
        change(&json)
        return String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
    }

    static func addingEvent(_ id: String, title: String, date: String = "2026-11-06T12:00:00Z") -> String {
        edited("mergers/\(id).json") { json in
            var events = json["events"] as? [[String: Any]] ?? []
            events.append(["date": date, "title": title, "display_title": title])
            json["events"] = events
        }
    }

    @MainActor @Test(arguments: [true, false])
    func aFollowedMergersNewEventIsNewsOnce(manifest: Bool) async throws {
        let rig = Rig()
        rig.site.serveManifest = manifest
        await rig.tracker.track("MN-20046")
        #expect(rig.store.state.tracked == ["MN-20046"])
        #expect(rig.store.state.awaiting.isEmpty)

        // Following doesn't announce its history.
        var r = await rig.tracker.sync()
        #expect(r.fresh.isEmpty)
        #expect(r.failed.isEmpty)
        #expect(r.events.contains { $0.title == "Determination due" && $0.upcoming })

        rig.site.override("mergers/MN-20046.json", Self.addingEvent("MN-20046", title: "Remedy offer"))
        r = await rig.tracker.sync()
        #expect(r.fresh.map(\.title) == ["Remedy offer"])
        #expect(rig.tracker.last == r)

        // Told once: marked notified, it isn't fresh again.
        rig.store.markNotified(r.fresh.map(\.key))
        r = await rig.tracker.sync()
        #expect(r.fresh.isEmpty)
    }

    @MainActor @Test func anUnchangedFileIsNotFetchedAgain() async throws {
        let rig = Rig()
        await rig.tracker.track("MN-20046")
        await rig.tracker.trackIndustry("4110", name: "Supermarket and Grocery Stores")
        _ = await rig.tracker.sync()
        rig.site.clearFetched()
        _ = await rig.tracker.sync()
        // One manifest, and nothing else: the kept copies hash to the manifest's values.
        #expect(rig.site.fetchedPaths == [Manifest.path])

        // Changed on the site: fetched, and only it.
        rig.site.override("mergers/MN-20046.json", Self.addingEvent("MN-20046", title: "Remedy offer"))
        rig.site.clearFetched()
        _ = await rig.tracker.sync()
        #expect(rig.site.fetchedPaths.sorted() == [Manifest.path, "mergers/MN-20046.json"].sorted())
    }

    @MainActor @Test func aDeclinedWaiverIsFollowedToItsRefiling() async throws {
        let rig = Rig()
        await rig.tracker.track("WA-01087")
        let r = await rig.tracker.sync()
        #expect(rig.store.state.tracked == ["WA-01087", "MN-20013"])
        #expect(rig.store.state.autoTrackLinks == ["WA-01087->MN-20013"])
        // Followed quietly: the re-filing's history is the news.
        #expect(!r.fresh.isEmpty)
        #expect(r.fresh.allSatisfy { $0.mergerId == "MN-20013" })

        // Unfollowed, it stays unfollowed.
        rig.tracker.untrack("MN-20013")
        _ = await rig.tracker.sync()
        #expect(rig.store.state.tracked == ["WA-01087"])
    }

    @MainActor @Test(arguments: [true, false])
    func aNumberNotOnTheRegisterIsAwaitedThenAnnounced(manifest: Bool) async throws {
        let rig = Rig()
        rig.site.serveManifest = manifest
        await rig.tracker.track("MN-99999")
        #expect(rig.store.state.isAwaiting("MN-99999"))

        var r = await rig.tracker.sync()
        #expect(r.failed.isEmpty)
        #expect(rig.store.state.isAwaiting("MN-99999"))

        // It arrives: all of it is news, and the list is fetched for its name.
        rig.site.override("mergers/MN-99999.json", Self.edited("mergers/MN-20046.json") { $0["merger_id"] = "MN-99999" })
        rig.site.clearFetched()
        r = await rig.tracker.sync()
        #expect(!rig.store.state.isAwaiting("MN-99999"))
        #expect(!r.fresh.isEmpty)
        #expect(r.fresh.allSatisfy { $0.mergerId == "MN-99999" })
        #expect(rig.site.fetchedPaths.contains("mergers/list.json"))
    }

    @MainActor @Test(arguments: [true, false])
    func newFilingsAreAnnouncedAfterTheFirstCheck(manifest: Bool) async throws {
        let rig = Rig()
        rig.site.serveManifest = manifest
        rig.store.setNotifyNewFilings(true)
        var r = await rig.tracker.sync()
        #expect(r.newFilings.isEmpty)
        #expect(rig.store.state.knownIds.count == 40 || manifest)
        #expect(!rig.store.state.knownIds.isEmpty)

        // Unchanged: nothing new, and with a manifest the list isn't even fetched.
        rig.site.clearFetched()
        r = await rig.tracker.sync()
        #expect(r.newFilings.isEmpty)
        #expect(rig.site.fetchedPaths.contains("mergers/list.json") == !manifest)

        rig.site.override("mergers/MN-99999.json", Self.edited("mergers/MN-20046.json") { $0["merger_id"] = "MN-99999" })
        rig.site.override("mergers/list.json", Self.edited("mergers/list.json") { json in
            var all = json["mergers"] as! [[String: Any]]
            var added = all[0]
            added["merger_id"] = "MN-99999"
            added["merger_name"] = "Newco – Oldco"
            all.insert(added, at: 0)
            json["mergers"] = all
        })
        r = await rig.tracker.sync()
        #expect(r.newFilings.map(\.mergerId) == ["MN-99999"])
        r = await rig.tracker.sync()
        #expect(r.newFilings.isEmpty)
    }

    @MainActor @Test func phase2MattersAreFollowedOnceEach() async throws {
        let rig = Rig()
        rig.store.setAutoTrackPhase2(true)
        _ = await rig.tracker.sync()
        let current = try Fixtures.decode(Phase2Feed.self, "phase2.json").current
        #expect(!current.isEmpty)
        #expect(Set(current).isSubset(of: rig.store.state.trackedSet))
        // Dropped, it stays dropped.
        rig.tracker.untrack(current[0])
        _ = await rig.tracker.sync()
        #expect(!rig.store.state.isTracked(current[0]))
    }

    @MainActor @Test func aFollowedIndustrysNewFilingIsNews() async throws {
        let rig = Rig()
        await rig.tracker.trackIndustry("4110", name: "Supermarket and Grocery Stores")
        var r = await rig.tracker.sync()
        #expect(r.fresh.isEmpty)
        #expect(r.events.contains { $0.industryCode == "4110" })

        rig.site.override("industries/G.json", Self.edited("industries/G.json") { json in
            var nodes = json["nodes"] as! [String: Any]
            var node = nodes["4110"] as! [String: Any]
            var ids = node["mergers"] as! [Any]
            ids.insert("MN-99999", at: 0)
            node["mergers"] = ids
            nodes["4110"] = node
            json["nodes"] = nodes
            var mergers = json["mergers"] as! [String: Any]
            mergers["MN-99999"] = ["merger_id": "MN-99999", "merger_name": "Newco – Grocer", "notification_date": "2026-11-06T12:00:00Z"]
            json["mergers"] = mergers
        })
        r = await rig.tracker.sync()
        #expect(r.fresh.map(\.key) == ["ind_4110_MN-99999_2026-11-06T12:00:00Z_New merger filed"])
        #expect(r.fresh.first.map(Wording.short) == "New merger: Newco – Grocer")
        #expect(PushTopics.topics(rig.store.state) == ["all", "industry-G"])
    }
}
