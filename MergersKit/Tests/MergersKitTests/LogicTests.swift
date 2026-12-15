import Foundation
import Testing
@testable import MergersKit

/// The rules ported from the site, checked against the real data snapshot. A
/// port of the Android app's LogicTest, so the two apps agree. Serialized:
/// several tests move the pinned clock.
@Suite(.serialized)
struct LogicTests {
    init() { Fixtures.pinToday() }

    func detail(_ id: String) throws -> MergerDetail { try Fixtures.decode(MergerDetail.self, "mergers/\(id).json") }
    func division(_ stem: String) throws -> IndustryDivisionFile { try Fixtures.decode(IndustryDivisionFile.self, "industries/\(stem).json") }
    func list() throws -> [MergerSummary] { try Fixtures.decode(MergerList.self, "mergers/list.json").mergers }

    @Test func everyFixtureParses() throws {
        #expect(try list().count == 40)
        for id in ["MN-01016", "MN-01068", "MN-20046", "MN-01072", "MN-65005", "WA-01087", "MN-20013"] {
            #expect(try detail(id).mergerId == id)
        }
    }

    @Test func outcomeReadsAsOnTheSite() throws {
        let approved = try detail("MN-01016").outcomeInput
        #expect(approved.headerStatus?.label == Status.approved)
        #expect(approved.headerStatus?.decided == true)
        #expect(approved.phaseStatus == "Phase 1 approved")

        let live = try detail("MN-20046").outcomeInput
        #expect(live.headerStatus?.decided == false)
        #expect(live.outcomeText == Status.underAssessment)
        #expect(live.phaseStatus == "Phase 1 under assessment")

        #expect(try detail("MN-01068").outcomeInput.phaseStatus == "Phase 2 not approved · Under appeal")
        #expect(try detail("WA-01087").outcomeInput.phaseStatus == "Waiver not approved")
    }

    @Test func eventKeysMatchTheSites() throws {
        let e = try #require(TrackedEvents.timeline(try detail("MN-01016")).first { $0.title.hasPrefix("Phase 1") })
        // TrackingContext.jsx: `${merger_id}_${date}_${display_title}`
        #expect(e.key == "MN-01016_2025-09-05T12:00:00Z_Phase 1 - initial assessment determination: Approved")
        // Tribunal documents are keyed by their link, not their editable title.
        let appealDoc = try #require(TrackedEvents.timeline(try detail("MN-01068")).first { $0.key.contains("_appeal_") })
        #expect(appealDoc.key.contains("competitiontribunal.gov.au"))
    }

    @Test func upcomingDeadlinesComeFromTheDetailFile() throws {
        let live = TrackedEvents.upcoming(try detail("MN-20046")).map { "\($0.title) \($0.date!.prefix(10))" }
        #expect(live == ["Determination due 2026-12-18", "Consultation responses due 2026-11-13"])
        #expect(TrackedEvents.upcoming(try detail("MN-01016")).isEmpty)
        #expect(TrackedEvents.upcoming(try detail("MN-01068")).map(\.title) == ["Tribunal hearing"])
    }

    @Test func recentEventsListAsOnTheSite() throws {
        let all = try Fixtures.decode(RecentEvents.self, "recent-events.json").events
        let days = RecentEventDays.of(all)
        #expect(days.map(\.day) == ["2026-11-05", "2026-11-04", "2026-11-02", "2026-10-29", "2026-10-25"])
        let shown = days.flatMap(\.events)
        #expect(all.contains { $0.type == "phase_1_determination" } && all.contains { $0.type == "questionnaire" })
        #expect(!shown.contains { ["notified", "questionnaire", "phase_1_determination", "waiver_determination"].contains($0.type) })
        #expect(
            days.first { $0.day == "2026-11-04" }?.events.map(\.type)
                == ["remedy_offer", "remedy_questionnaire", "materially_incomplete", "timeline_extension", "timeline_extension"]
        )
        #expect(RecentEventType.of("something_new") == .other)
        #expect(RecentEventType.of("something_new").shown)
    }

    @Test func aReDatedReUploadIsNotNewsAgain() throws {
        var m = try detail("MN-01016")
        var remedy = MergerEvent(date: "2026-11-26T12:00:00Z", title: "Remedy offer", displayTitle: "Remedy offer")
        remedy.previousDates = ["2026-11-30T12:00:00Z"]
        m.events = [remedy]
        let e = try #require(TrackedEvents.timeline(m).first)
        let old = "MN-01016_2026-11-30T12:00:00Z_Remedy offer"
        #expect(e.previousKeys == [old])
        var r = TrackedEvents.carriedOver([e], seen: [old], notified: [old])
        #expect(r.seen == [e.key] && r.notified == [e.key])
        r = TrackedEvents.carriedOver([e], seen: [], notified: [old])
        #expect(r.seen.isEmpty && r.notified == [e.key])
        r = TrackedEvents.carriedOver([e], seen: [], notified: [])
        #expect(r.seen.isEmpty && r.notified.isEmpty)
    }

    @Test func aFollowedMergerIsNotifiedOnceNotAgainByItsIndustry() {
        func ev(_ id: String, _ industry: String?, _ key: String) -> TrackedEvent {
            TrackedEvent(key: key, mergerId: id, mergerName: id, date: "2026-11-10", title: "Merger notified to ACCC", upcoming: false, industryCode: industry)
        }
        let fresh = [ev("MN-20100", nil, "MN-20100-null"), ev("MN-20100", "C", "ind_C_MN-20100"), ev("MN-20101", "C", "ind_C_MN-20101")]
        let again = ev("MN-20101", "G", "ind_G_MN-20101")
        #expect(TrackedEvents.toNotify(fresh + [again], followed: ["MN-20100"]).map(\.key) == ["MN-20100-null", "ind_C_MN-20101"])
        var state = TrackingState()
        state.tracked = ["MN-20100"]
        state.industries = [FollowedIndustry(code: "C", name: "Manufacturing"), FollowedIndustry(code: "G", name: "Retail Trade")]
        #expect(TrackedEvents.inbox(fresh + [again], state).map(\.key) == ["MN-20100-null", "ind_C_MN-20101"])
    }

    @Test func onlyForwardRefilingsAreFollowed() throws {
        #expect(TrackedEvents.forwardRefile(try detail("WA-01087")) == "MN-20013")
        #expect(TrackedEvents.forwardRefile(try detail("MN-20013")) == nil)
    }

    @Test func listSortsLikeTheSite() throws {
        let all = try list()
        let byName = all.sorted(by: .name).map { $0.mergerName.lowercased() }
        #expect(byName == byName.sorted())
        let updated = all.sorted(by: .updated).map { $0.latestEventDate ?? "" }
        #expect(updated == updated.sorted(by: >))
    }

    @Test func documentLinks() {
        #expect(
            documentURL(urlGh: "/mergers/MN-01016/Asahi warehouse lease.pdf", url: "https://accc.gov.au/x.pdf")
                == "https://mergers.fyi/mergers/MN-01016/Asahi%20warehouse%20lease.pdf?raw=1"
        )
        #expect(documentURL(urlGh: nil, url: "https://accc.gov.au/x.pdf") == "https://accc.gov.au/x.pdf")
    }

    struct DivisionCases: Decodable { var cases: [DivisionCase] }
    struct DivisionCase: Decodable { var code: String; var file: String }

    /// The site's golden fixture (accc-mergers: fixtures/industry-division-cases.json).
    @Test func industryFilesAreFoundAsTheSiteFindsThem() throws {
        let data = try Data(contentsOf: Fixtures.root.appendingPathComponent("fixtures/industry-division-cases.json"))
        let cases = try JSONDecoder().decode(DivisionCases.self, from: data).cases
        #expect(cases.count > 50)
        for c in cases { #expect(IndustryDivisions.path(c.code) == "industries/\(c.file)", "\(c.code)") }
        for d in "ABCDEFGHIJKLMNOPQRS" {
            let file = try division(String(d))
            #expect(file.division == String(d))
            for code in file.nodes.keys { #expect(IndustryDivisions.stem(code) == String(d), "\(code)") }
        }
    }

    struct ShardCases: Decodable {
        var shard_count: Int
        var cases: [ShardCase]
    }
    struct ShardCase: Decodable { var id: String; var shard: Int; var file: String }

    /// The site's golden fixture (accc-mergers: fixtures/shard-cases.json).
    @Test func partyFilesAreFoundAsTheSiteFindsThem() throws {
        let data = try Data(contentsOf: Fixtures.root.appendingPathComponent("fixtures/shard-cases.json"))
        let fixture = try JSONDecoder().decode(ShardCases.self, from: data)
        #expect(fixture.shard_count == PartyShards.count)
        #expect(fixture.cases.count > 10)
        for c in fixture.cases {
            #expect(PartyShards.shard(c.id) == c.shard, "\(c.id)")
            #expect(PartyShards.path(c.id) == "parties/\(c.file)", "\(c.id)")
        }
        for n in ["9d", "52"] {
            let file = try Fixtures.decode(PartyShardFile.self, "parties/shard-\(n).json")
            #expect(!file.parties.isEmpty)
            for id in file.parties.keys { #expect(PartyShards.path(id) == "parties/shard-\(n).json", "\(id)") }
        }
    }

    @Test func aPartyListsItsMergersByRole() throws {
        let file = try Fixtures.decode(PartyShardFile.self, "parties/shard-9d.json")
        let coles = try #require(file.parties["coles"])
        #expect(coles.canonicalName == "Coles Group")
        #expect(coles.mergers.byRole.map(\.label) == ["As acquirer"])
        #expect(coles.mergerCount == coles.mergers.acquirer.count)
        #expect(coles.mergers.acquirer.contains { $0.mergerId == "MN-01068" })
        let others = coles.otherNames
        #expect(Set(others.map { $0.lowercased() }).count == others.count)
        #expect(!others.contains { $0.lowercased() == "coles group" })
        #expect(others.contains("COLES SUPERMARKETS AUSTRALIA PTY LTD"))

        let m = try detail("MN-65005")
        #expect((m.targets + m.otherParties).displayParties() == [PartyName(name: "RAC", pageId: "rac")])
        #expect([Party(name: "ABP"), Party(name: "abp")].displayParties() == [PartyName(name: "ABP", pageId: nil)])
    }

    @Test func anIndustryNodeIsUnpackedLikeTheSite() throws {
        let g = try division("G")
        let supermarkets = try #require(g.node("4110"))
        #expect(supermarkets.name == "Supermarket and Grocery Stores")
        #expect(supermarkets.levelLabel == "Class")
        #expect(supermarkets.ancestors.map(\.code) == ["G", "41", "411"])
        #expect(supermarkets.ancestors.first?.name == "Retail Trade")
        #expect(supermarkets.mergers.count == 26)
        #expect(supermarkets.mergers.first?.mergerId == "MN-40049")
        let counts: [Int] = [supermarkets.phase2Count, supermarkets.waiverCount, supermarkets.activeCount]
        #expect(counts == [2, 15, 2])

        let retail = try #require(g.node("G"))
        #expect(retail.ancestors.isEmpty)
        #expect(retail.children.map(\.code) == ["39", "40", "41", "42", "43"])
        #expect(retail.children.first { $0.code == "41" }?.count == 47)

        let phases = Dictionary(grouping: supermarkets.mergers, by: IndustryPhase.of).mapValues(\.count)
        #expect(phases[.waiver] == 15)
        #expect(phases[.phase2] == 2)

        #expect(g.node("9999") == nil)
        #expect(try division("_orphans").node("4110") == nil)

        let index = try Fixtures.decode(IndustryIndex.self, "industries.json")
        #expect(index.industries.first { $0.code == "4110" }?.mergerCount == 26)
    }

    @Test func industryEventKeysMatchTheSites() throws {
        let node = try #require(try division("G").node("4110"))
        let events = TrackedEvents.industry(node)
        let filed = try #require(events.first { $0.mergerId == "MN-40049" })
        #expect(filed.key == "ind_4110_MN-40049_2026-10-30T12:00:00Z_New merger filed")
        #expect(filed.industryCode == "4110")
        let decidedWaivers = node.mergers.filter { $0.isWaiver && $0.determinationDate != nil }.count
        #expect(events.count == node.mergers.count + node.mergers.filter { $0.determinationDate != nil }.count - decidedWaivers)
        #expect(events.allSatisfy { !$0.upcoming })
        #expect(filed.short == "New merger: \(filed.mergerName)")
    }

    @Test func aWaiverIsNewsForItsOutcomeNotItsFiling() throws {
        let waivers = try list().filter(\.isWaiver)
        #expect(Set(waivers.map(Wording.newFiling)) == ["Waiver approved", "Waiver not approved"])
        var merger = waivers[0]
        merger.isWaiver = false
        #expect(Wording.newFiling(merger) == "New merger notified")

        var node = try #require(try division("G").node("4110"))
        node.mergers = [IndustryMerger(
            mergerId: "WA-01234", mergerName: "Acme – Widgets", isWaiver: true, status: Status.assessmentCompleted,
            determination: Status.notApproved, phase: "Waiver",
            notificationDate: "2026-11-01T12:00:00Z", determinationDate: "2026-11-04T12:00:00Z"
        )]
        let events = TrackedEvents.industry(node)
        #expect(events.map(\.title) == [TrackedEvents.industryDetermination])
        #expect(events.first?.short == "Waiver not approved: Acme – Widgets")
    }

    @Test func notificationsUseShortWording() throws {
        let cases: [(String, String)] = [
            ("Phase 1 - initial assessment determination: Approved", "Phase 1: Approved"),
            ("Phase 2 - detailed assessment determination: Not approved", "Phase 2: Not approved"),
            ("Waiver application determination: Approved", "Waiver: Approved"),
            ("Merger notified to ACCC", "Merger notified"),
            ("Timeline extended by 15 business days – following request by parties", "Extended by 15 business days"),
            ("Timeline extended by 15 business days – following request by Notifying Party to extend the period to respond to the ACCC's Notice of Competition Concerns", "Extended by 15 business days"),
            ("Questionnaire released for Coles acquisition of supermarket and liquor site in Kalgoorlie, WA", "Questionnaire released"),
            ("Remedy Offer Questionnaire - IAG - RACI", "Remedy questionnaire"),
            ("Remedy Offer - 1 July 2026 - IAG - RACI", "Remedy offered"),
            ("ACCC decided notification is subject to Phase 2 review", "Referred to Phase 2"),
            ("Trescal - TR Calibration - Phase 2 Notice", "Referred to Phase 2"),
            ("Summary of Notice of Competition Concerns", "Notice of competition concerns"),
            ("Phase 1 consulation", "Phase 1 consultation"),
            ("Consideration of Notification ceased – Phase 2 fee not paid by due date", "Assessment ceased"),
            ("Tribunal appeal – Determination", "Tribunal: Determination"),
            ("Federal Court – Orders", "Federal Court: Orders"),
            ("IAG-RACI - Phase 2 Annexure A", "IAG-RACI - Phase 2 Annexure A"),
        ]
        for (title, short) in cases { #expect(Wording.short(title) == short, "\(title)") }

        let node = try #require(try division("G").node("4110"))
        let determined = try #require(TrackedEvents.industry(node).first { $0.title == TrackedEvents.industryDetermination })
        let s = determined.short ?? ""
        #expect(s.range(of: #"^(Phase \d|Waiver) (not )?approved( with conditions)?: .+$"#, options: .regularExpression) != nil, "\(s)")
    }

    @Test func siteLinks() {
        #expect(SiteLink.from("https://mergers.fyi") == .dashboard)
        #expect(SiteLink.from("https://mergers.fyi/") == .dashboard)
        #expect(SiteLink.from("https://mergers.fyi/mergers") == .mergers)
        #expect(SiteLink.from("https://mergers.fyi/mergers/?status=under_assessment") == .mergers)
        #expect(SiteLink.from("https://www.mergers.fyi/industries") == .industries)
        #expect(SiteLink.from("https://www.mergers.fyi/mergers/mn-01016#event-3") == .merger("MN-01016"))
        #expect(SiteLink.from("https://mergers.fyi/mergers/MN-01016/asahi-warehouse") == .merger("MN-01016"))
        #expect(SiteLink.from("https://mergers.fyi/industries/4110/") == .industry("4110"))
        #expect(SiteLink.from("https://mergers.fyi/industries/4110/supermarket-and-grocery-stores") == .industry("4110"))
        #expect(SiteLink.from("https://mergers.fyi/industries/41?x=1") == .industry("41"))
        #expect(SiteLink.from("https://mergers.fyi/mergers/MN-01016/Asahi%20warehouse%20lease.pdf?raw=1") == nil)
        #expect(SiteLink.from("https://mergers.fyi/mergers/MN-01016/notice.PDF") == nil)
        #expect(SiteLink.from("https://mergers.fyi/mergers/not-a-matter") == nil)
        #expect(SiteLink.from("https://mergers.fyi/industriesx") == nil)
        #expect(SiteLink.from("https://mergers.fyi/industries/4110/a/b") == nil)
        #expect(SiteLink.from("https://mergers.fyi/digest") == .digest(section: nil))
        #expect(SiteLink.from("https://mergers.fyi/digest?utm_source=email#mergers-referred") == .digest(section: "mergers-referred"))
        #expect(SiteLink.from("https://mergers.fyi/phase-2") == nil)
        #expect(SiteLink.from("https://mergers.fyi/parties/coles/coles-group") == .party("coles"))
        #expect(SiteLink.from("https://mergers.fyi/parties/Eli-Lilly-and-Company/") == .party("eli-lilly-and-company"))
        #expect(SiteLink.from("https://mergers.fyi/parties") == nil)
        #expect(SiteLink.from("https://mergers.fyi/parties/coles/coles-group/more") == nil)
        #expect(SiteLink.from("https://mergers.fyi/parties/caf%C3%A9") == nil)
        #expect(SiteLink.from("https://mergers.fyi.example.com/mergers/MN-01016") == nil)
        #expect(SiteLink.from("https://example.com/mergers/MN-01016") == nil)
        // The app's own scheme, as the widgets and notifications use it.
        for link: SiteLink in [.merger("MN-01016"), .industry("4110"), .party("coles"), .search, .following, .digest(section: "mergers-referred")] {
            #expect(SiteLink.from(link.appURL) == link, "\(link)")
        }
    }

    @Test func reasonsDropTheBoilerplateAndKeepTheFindings() throws {
        let event = try #require(try detail("MN-01016").events.first { !$0.determinationTableContent.isEmpty })
        let blocks = Reasons.forEvent(event)
        #expect(blocks.first == .paragraph(
            "The ACCC has determined that the Acquisition may be put into effect as it considers that the "
                + "Acquisition is unlikely to have the effect of substantially lessening competition in any market. "
                + "In reaching its decision, and based on the material before it, the ACCC makes the following findings:"
        ))
        guard blocks.count == 2, case let .bullets(items) = blocks[1] else {
            Issue.record("Expected a paragraph then bullets: \(blocks)")
            return
        }
        #expect(items.map(\.text) == [
            "there is no horizontal competitive overlap",
            "there are sufficient suitable alternative sites available for Asahi’s competitors",
            "the acquisition does not otherwise limit or prevent competition from rivals.",
        ])
    }

    @Test func waiverReasonsKeepLetteredItems() throws {
        let event = try #require(try detail("WA-01087").events.first { !$0.determinationTableContent.isEmpty })
        let blocks = Reasons.forEvent(event)
        for b in blocks { if case let .paragraph(t, _) = b { #expect(!Reasons.isBoilerplate(t)) } }
        guard case let .paragraph(first, _) = blocks.first else { Issue.record("No paragraph first"); return }
        #expect(first.hasPrefix("Based on the information provided"))
        let lettered = blocks.compactMap { b -> [(letter: String, text: String)]? in if case let .lettered(l) = b { l } else { nil } }
        #expect(lettered.count == 1)
        #expect(lettered.first?.first?.letter == "a.")
    }

    @Test func pdfLineBreaksAreToldApart() {
        #expect(
            Reasons.clean("A post-\nacquisition\nfirm.\n• one\no sub point\nb. lettered")
                == "A post-acquisition firm.\n\n• one\n\no sub point\n\nb. lettered"
        )
    }

    @Test func statementOfReasonsIsShownOverThePlaceholderRow() throws {
        let json = """
            {"title": "Determination", "determination_table_content": [
              {"item": "Reasons for determination", "details": "The reasons are set out in section 2."}],
             "determination_statement_of_reasons": [
              {"type": "paragraph", "number": "2.1", "text": "When making a determination in Phase 1, the Australian Competition and Consumer Commission (ACCC) undertakes"},
              {"type": "heading", "text": "Industry background"},
              {"type": "paragraph", "number": "2.2", "text": "Komatsu supplies trucks."},
              {"type": "bullet_list", "items": ["one", "two"], "sub_items": [["a sub"], []]},
              {"type": "lettered_list", "items": [{"letter": "a", "text": "Large haul trucks"}]}]}
            """
        var event = try MergersJSON.decode(MergerEvent.self, from: Data(json.utf8))
        #expect(Reasons.forEvent(event) == [
            .heading("Industry background"),
            .paragraph("Komatsu supplies trucks.", number: "2.2"),
            .bullets([Reasons.Bullet(text: "one", children: ["a sub"]), Reasons.Bullet(text: "two")]),
            .lettered([(letter: "(a)", text: "Large haul trucks")]),
        ])
        event.determinationStatementOfReasons = []
        #expect(Reasons.forEvent(event).isEmpty)
        var other = MergerEvent()
        other.determinationTableContent = [TableItem(item: "Other", details: "x")]
        #expect(Reasons.forEvent(other).isEmpty)
    }

    @Test func manifestHashMatchesTheSite() {
        // Pinned by test_file_hash_is_pinned in the site's scripts/tests/test_data_manifest.py.
        #expect(ManifestHash.of("{\"merger_id\":\"MN-01016\",\"merger_name\":\"Asahi – Warehouse\"}") == "5161c4b975b1")
        // And the hash itself, against known SHA-256 values.
        #expect(SHA256.hex(Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA256.hex(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(SHA256.hex(Data(String(repeating: "a", count: 1000).utf8)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    }

    @Test func manifestParsesTheSiteShape() throws {
        let m = try MergersJSON.decode(Manifest.self, from: Data(#"{"format":1,"mergers":{"MN-01016":"38a5f2df2aea"},"phase2_current":["MN-01072"],"industries":{"G":"0123456789ab"},"later":true}"#.utf8))
        #expect(m.format == Manifest.supportedFormat)
        #expect(m.mergers == ["MN-01016": "38a5f2df2aea"])
        #expect(m.phase2Current == ["MN-01072"])
        #expect(m.industries == ["G": "0123456789ab"])
    }

    @Test func pushTopicsFollowWhatIsFollowed() {
        #expect(PushTopics.topics(TrackingState()).isEmpty)
        var state = TrackingState()
        state.tracked = ["MN-01016", "WA-01087"]
        state.industries = [
            FollowedIndustry(code: "4511", name: "Cafes and Restaurants"),
            FollowedIndustry(code: "H", name: "Accommodation and Food Services"),
            FollowedIndustry(code: "9999", name: "Not an industry"),
        ]
        #expect(PushTopics.topics(state) == ["all", "merger-MN-01016", "merger-WA-01087", "industry-H", "industry-_orphans"])
        var filings = TrackingState()
        filings.notifyNewFilings = true
        #expect(PushTopics.topics(filings) == ["all", "list"])
        var phase2 = state
        phase2.autoTrackPhase2 = true
        #expect(PushTopics.topics(phase2).contains("list"))
        var waiting = state
        waiting.awaiting = ["WA-01087"]
        #expect(PushTopics.topics(waiting) == PushTopics.topics(state))
        for t in PushTopics.topics(phase2) {
            #expect(t.range(of: #"^[A-Za-z0-9_.~%-]+$"#, options: .regularExpression) != nil, "\(t)")
        }
    }

    @Test func mergerIdsAreReadHoweverTheyAreTyped() {
        for s in ["WA-01087", "wa-01087", "WA01087", "wa 01087", " WA – 01087 "] { #expect(MergerIds.parse(s) == "WA-01087", "\(s)") }
        #expect(MergerIds.parse("mn20013") == "MN-20013")
        for s in ["", "WA-0108", "WA-010877", "XX-01087", "MN-01087x", "01087", "MN--01087", "asahi"] { #expect(MergerIds.parse(s) == nil, "\(s)") }
    }

    @Test func comingUpWidgetShowsWhatItWasSetTo() throws {
        let all = try Fixtures.decode(UpcomingEvents.self, "upcoming-events.json").events
        let everything = Upcoming.events(all, config: UpcomingConfig(), followed: [])
        #expect(everything.count == Upcoming.max)
        #expect(everything.map { $0.date ?? "" } == everything.map { $0.date ?? "" }.sorted())
        let days = Upcoming.byDay(everything)
        #expect(days.prefix(3).map { Upcoming.dayLabel($0.day) } == ["Today", "Mon 9 Nov", "Tue 10 Nov"])
        let hearing = try #require(everything.first { $0.type == "tribunal_hearing" })
        #expect(Upcoming.detail(hearing) == "Tribunal hearing · until 19 Nov")

        let quiet = UpcomingConfig(hidden: [.consultation])
        let shown = Upcoming.events(all, config: quiet, followed: [])
        #expect(!shown.contains { $0.type == "consultation_due" })
        #expect(shown.contains { $0.type == "determination_due" } && shown.contains { $0.type == "tribunal_hearing" })
        #expect(quiet.summary == nil)

        let mine = UpcomingConfig(followedOnly: true, hidden: Set(EventKind.choices).subtracting([.hearing]))
        #expect(Upcoming.events(all, config: mine, followed: ["MN-65005"]).map { "\($0.mergerId) \($0.type ?? "")" } == ["MN-65005 tribunal_hearing"])
        #expect(mine.summary == "Mergers you follow")
        #expect(UpcomingConfig().summary == nil)
        #expect(Upcoming.emptyText(loaded: true, config: mine, followed: []) == "You aren't following any mergers yet.")

        Fixtures.pinToday("2026-11-12T01:00:00Z")
        let later = Upcoming.events(all, config: UpcomingConfig(), followed: [])
        let laterDays = Upcoming.byDay(later)
        #expect(Upcoming.dayLabel(laterDays.first?.day) == "Today")
        #expect(laterDays.first?.events.first?.mergerId == "MN-01068")
        #expect(!later.contains { ($0.date ?? "") < "2026-11-09" })
        #expect(EventKind.of("something_new") == .other)
    }

    @Test func aHearingUnderWaySaysUntilWhenNotWhenItBegan() throws {
        let m = try detail("MN-01068")
        func hearing() throws -> TrackedEvent { try #require(TrackedEvents.upcoming(m).first { $0.title == "Tribunal hearing" }) }

        var h = try hearing()
        #expect(Dates.upcoming(h.date, h.endDate) == "in 3 days")
        #expect(Dates.span(h.date, h.endDate, compact: true) == "9 – 19 Nov")
        #expect(Wording.short(h) == "Tribunal hearing 9 Nov")

        Fixtures.pinToday("2026-11-10T01:00:00Z")
        h = try hearing()
        #expect(h.endDate == "2026-11-19")
        #expect(Dates.upcoming(h.date, h.endDate) == "under way, until 19 Nov")
        #expect(Wording.short(h) == "Tribunal hearing until 19 Nov")
        #expect(h.key == TrackedEvents.key("MN-01068", "2026-11-09", "Tribunal hearing"))

        Fixtures.pinToday("2026-11-20T01:00:00Z")
        #expect(!TrackedEvents.upcoming(m).contains { $0.title == "Tribunal hearing" })
    }

    @Test func partiesTidiedToTheSameNameAreListedOnce() {
        let octopus = PartyPage(id: "octopus", name: "Octopus Australia")
        let parties = [
            Party(name: "OCTOPUS CAPITAL AUST PTY LTD", identifierType: "ABN", identifier: "72 627 019 096", partyPage: octopus),
            Party(name: "Octopus Aust Oasis Manager Pty Ltd", identifierType: "ABN", identifier: "52 660 429 087", partyPage: octopus),
            Party(name: "ABP"),
            Party(name: "abp "),
            Party(name: "Telopea Real Estate Partners Pty Ltd"),
        ]
        #expect(parties.displayNames() == ["Octopus Australia", "ABP", "Telopea Real Estate Partners Pty Ltd"])
    }

    // MARK: The weekly digest

    @Test func digestAsTheSiteLaysItOut() throws {
        let d = try Fixtures.decode(Digest.self, "digest.json")
        #expect(Digests.period(d) == "26 October to 1 November 2026")
        #expect(Digests.headline(d) == "11 notified · 33 cleared")
        #expect(Digests.moved(d) == 44)
        #expect(Digests.sections(d).map(\.section) == [.new, .cleared, .ongoingPhase1, .ongoingPhase2, .ongoingPublicBenefit, .ongoingAppeals])
        let cleared = Digests.groups(.cleared, d.dealsCleared)
        #expect(cleared.map(\.label) == ["Phase 1 · initial assessment", "Waiver"])
        #expect(cleared.reduce(0) { $0 + $1.rows.count } == 33)
        let waiver = try #require(cleared.last?.rows.first)
        #expect(waiver.merger.isWaiver)
        #expect(waiver.outcome == nil)
        #expect(waiver.facts == ["Determined 26 Oct 2026"])
        let document = try #require(waiver.document)
        #expect(document.hasPrefix("https://mergers.fyi/mergers/WA-") && document.hasSuffix("?raw=1"), "\(document)")
        let coles = try #require(Digests.groups(.ongoingAppeals, d.ongoingTribunalAppeals).first?.rows.first { $0.merger.mergerId == "MN-01068" })
        #expect(coles.facts == ["Filed 15 July 2026", "Hearing 9 Nov 2026"])
        #expect(coles.outcome == "Appeal against refusal")
        #expect(coles.outcomeNote == "Lodged by Coles · ACT 1 of 2026")
        let fresh = try #require(Digests.groups(.new, d.newDealsNotified).first?.rows.first)
        #expect(fresh.outcome == nil)
        #expect((fresh.summary ?? "").split(separator: " ").count > 1)
    }

    @Test func digestRows() throws {
        func merger(_ json: String) throws -> DigestMerger { try MergersJSON.decode(DigestMerger.self, from: Data(json.utf8)) }
        let m = try merger(#"{"merger_id":"MN-1","phase_1_determination":"Referred to phase 2","phase_2_determination":"Not approved"}"#)
        #expect(Digests.groups(.declined, [m]).map(\.label) == ["Phase 2 · detailed assessment"])
        #expect(Digests.row(.ceased, m).facts.first == "Ceased N/A")
        #expect(Digests.row(.declined, m).outcome == nil)
        var conditional = m
        conditional.hasConditions = true
        #expect(Digests.row(.cleared, conditional).facts.last == "With conditions")
        #expect(Digests.row(.toPublicBenefit, m).outcome == "Not approved")
        #expect(Digests.row(.appealed, m).outcome == "Under review at the Competition Tribunal")
        #expect(Digests.row(.ongoingAppeals, m).facts.last == "Hearing TBC")
        let docs = try merger(#"""
            {"merger_id":"MN-1","events":[
              {"date":"2026-01-01T12:00:00Z","display_title":"Phase 1 determination","url_gh":"/a.pdf"},
              {"date":"2026-03-01T12:00:00Z","display_title":"Phase 2 determination","url_gh":"/b.pdf"},
              {"date":"2026-04-01T12:00:00Z","display_title":"Notice","url_gh":"/c.pdf"}]}
            """#)
        #expect(Digests.determinationDocument(docs) == "https://mergers.fyi/b.pdf?raw=1")
        #expect(Digests.firstParagraph("**Short**\n\nSecond para here") == "Second para here")
        #expect(Digests.headline(Digest()) == "A quiet week: nothing filed or decided")
        var week = Digest()
        week.periodStart = "2026-11-02T00:00:00+11:00"
        week.periodEnd = "2026-11-08T23:59:59+11:00"
        #expect(Digests.period(week) == "2–8 November 2026")
        #expect(DigestSection.byId("mergers-referred") == .referred)
    }

    @Test func signupPromptStaysAwayAWhile() throws {
        let defaults = try #require(UserDefaults(suiteName: "signup-\(UUID().uuidString)"))
        let prompt = SignupPrompt(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(prompt.shows(now: now))
        prompt.dismiss(now: now)
        #expect(!prompt.shows(now: now.addingTimeInterval(59 * 86_400)))
        #expect(prompt.shows(now: now.addingTimeInterval(60 * 86_400)))
        prompt.signedUp()
        #expect(!prompt.shows(now: now.addingTimeInterval(600 * 86_400)))
        #expect(HTTPDigestSignup.isValid("a@b.co"))
        #expect(!HTTPDigestSignup.isValid("a@b"))
        #expect(!HTTPDigestSignup.isValid("a b@c.d"))
    }
}
