import Foundation
import Testing
@testable import MergersKit

@Suite(.serialized)
struct BriefsTests {
    init() { Fixtures.pinToday() }

    func detail(_ id: String) throws -> MergerDetail { try Fixtures.decode(MergerDetail.self, "mergers/\(id).json") }

    @Test func civilDateConvertsToMiddaySydneyDate() {
        let d = Dates.date("2026-11-09T12:00:00Z")
        #expect(d != nil)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = Dates.sydney
        let comps = cal.dateComponents([.year, .month, .day, .hour], from: d!)
        #expect(comps.year == 2026)
        #expect(comps.month == 11)
        #expect(comps.day == 9)
        #expect(comps.hour == 12)
        #expect(Dates.date("not-a-date") == nil)
    }

    @Test func mergerStatusAndBriefIncludeKeyFacts() throws {
        let live = try detail("MN-20046")
        let spoken = Briefs.mergerStatusSpoken(live, following: true)
        #expect(spoken.contains(live.mergerName))
        #expect(spoken.contains("MN-20046"))
        #expect(spoken.contains("You are following this merger."))

        let brief = Briefs.mergerBrief(live, following: false)
        #expect(brief.contains(mergerPageURL("MN-20046")))
        #expect(brief.contains("Key dates"))
        #expect(brief.contains("Coming up"))

        let decided = try detail("MN-01016")
        let decidedSpoken = Briefs.mergerStatusSpoken(decided, following: false)
        #expect(decidedSpoken.contains("Phase 1 approved"))
        #expect(!decidedSpoken.contains("You are following"))
    }

    @Test func digestAndStatsBriefsFormatCleanly() throws {
        let digest = try Fixtures.decode(Digest.self, "digest.json")
        #expect(Briefs.digestSpoken(digest).contains(Digests.headline(digest)))
        let text = Briefs.digestBrief(digest)
        #expect(text.contains(digestPageURL))
        #expect(text.contains(Digests.headline(digest)))

        let stats = try Fixtures.decode(Stats.self, "stats.json")
        let analysis = try Fixtures.decode(Analysis.self, "analysis.json")
        let window = analysis.currentStatus?.windows.first { $0.days == 30 }
        let statsSpoken = Briefs.statsSpoken(stats, window: window)
        #expect(statsSpoken.contains("under assessment"))
        #expect(statsSpoken.contains("business days"))
    }

    @Test func upcomingEventsFilterByDaysAndKind() throws {
        let all = try Fixtures.decode(UpcomingEvents.self, "upcoming-events.json").events
        let nextWeek = Briefs.upcomingEvents(all, followedOnly: false, followed: [], days: 7)
        let allDeterminations = Briefs.upcomingEvents(all, followedOnly: false, followed: [], kind: .determination)
        #expect(allDeterminations.allSatisfy { EventKind.of($0.type) == .determination })
        #expect(nextWeek.count <= all.count)
        #expect(!Briefs.upcomingSpoken(nextWeek, followedOnly: false, days: 7).isEmpty)
        #expect(Briefs.upcomingSpoken([], followedOnly: true, days: 14).contains("mergers you follow"))
    }
}
