import MergersKit
import SwiftUI

/// Markdown from the site (commentary, descriptions), inline only.
func markdown(_ s: String) -> AttributedString {
    (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
}

/// One merger: its outcome, dates, reasons, parties, industries and timeline,
/// with follow, share and open in the toolbar.
struct MergerDetailView: View {
    @Environment(AppModel.self) private var model
    var id: String

    var body: some View {
        let loaded = model.repo.detail(id)
        Group {
            if let m = loaded.value {
                MergerPage(m: m)
            } else if !loaded.loading, unlisted {
                NotOnRegister(id: id)
            } else if !loaded.loading, model.repo.list.value == nil, model.repo.list.loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List { LoadedContent(loaded: loaded, retry: { await model.repo.refreshDetail(id) }) { _ in EmptyView() } }
            }
        }
        .navigationTitle(loaded.value?.mergerName ?? id)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(loaded.value) }
        .task(id: id) {
            await model.repo.refreshDetail(id)
            if model.repo.detail(id).value == nil, model.repo.list.value == nil { await model.repo.refreshList() }
        }
    }

    /// Not a failure to load: a followed id still waiting, or a well-formed
    /// one the register doesn't list (a link to it, say). The site answers a
    /// missing file with its own page, not a 404, so the list decides.
    private var unlisted: Bool {
        if model.state.isAwaiting(id) { return true }
        guard MergerIds.parse(id) == id, let register = model.repo.list.value else { return false }
        return !register.contains { $0.mergerId == id }
    }

    @ToolbarContentBuilder
    private func toolbar(_ m: MergerDetail?) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            let following = model.isFollowing(id)
            Button {
                model.toggleFollow(id)
            } label: {
                Label(following ? "Unfollow" : "Follow", systemImage: following ? "bookmark.fill" : "bookmark")
            }
            .sensoryFeedback(.selection, trigger: following)
            if let m {
                let share = m.outcomeInput.phaseStatus.map { "\(m.mergerName): \($0)" } ?? m.mergerName
                ShareLink(item: URL(string: mergerPageURL(id))!, subject: Text(m.mergerName), message: Text(share)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                Menu {
                    Button { model.browse(mergerPageURL(id)) } label: { Label("Open on mergers.fyi", systemImage: "safari") }
                    if let url = m.url {
                        Button { model.browse(url) } label: { Label("Open on the ACCC register", systemImage: "building.columns") }
                    }
                } label: {
                    Label("Open", systemImage: "ellipsis.circle")
                }
            }
        }
    }
}

private struct MergerPage: View {
    @Environment(AppModel.self) private var model
    var m: MergerDetail
    @State private var allReasons: [Reasons.Block]?
    @State private var aboutExpanded = false

    var body: some View {
        let upcoming = TrackedEvents.upcoming(m)
        let reasons = latestReasons
        List {
            Header(m: m)

            Section("Key dates") { Facts(m: m) }

            if !upcoming.isEmpty {
                Section("Coming up") {
                    ForEach(upcoming) { e in
                        LabeledContent {
                            Text(Dates.upcoming(e.date, e.endDate) ?? "")
                        } label: {
                            Text(e.title)
                            if let span = Dates.span(e.date, e.endDate) { Text(span) }
                        }
                    }
                }
            }

            if let reasons, !reasons.blocks.isEmpty {
                Section("Why the ACCC decided") {
                    ReasonsText(blocks: Array(reasons.blocks.prefix(3)))
                    if reasons.blocks.count > 3 {
                        Button("Read all reasons") { allReasons = reasons.blocks }
                            .tint(m.outcomeInput.headerStatus?.label == Status.notApproved ? .slower : .brand)
                    }
                }
            }

            if let related = m.relatedMerger, let rid = related.mergerId {
                Section {
                    NavigationLink(value: Route.merger(rid)) {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.branch").foregroundStyle(Color.relatedInk)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(related.text).font(.subheadline.weight(.semibold))
                                Text([related.mergerName, rid].compactMap { $0 }.joined(separator: " · "))
                                    .font(.footnote)
                            }
                        }
                        .foregroundStyle(Color.relatedInk)
                    }
                    .listRowBackground(Color.relatedBackground)
                }
            }

            if let about = m.mergerDescription, !about.isEmpty {
                Section("About the acquisition") {
                    Text(markdown(about))
                        .lineLimit(aboutExpanded || about.count <= 600 ? nil : 8)
                    if about.count > 600 {
                        Button(aboutExpanded ? "Show less" : "Read more") { withAnimation { aboutExpanded.toggle() } }
                    }
                }
            }

            PartiesSection(title: "Acquirers", parties: m.acquirers)
            PartiesSection(title: "Targets", parties: m.targets)
            PartiesSection(title: "Other parties", parties: m.otherParties)

            if !m.anzsicCodes.isEmpty {
                Section("Industries") {
                    ForEach(m.anzsicCodes, id: \.code) { c in
                        NavigationLink(value: Route.industry(c.code)) {
                            LabeledContent(c.name, value: c.code)
                        }
                    }
                }
            }

            if !m.comments.isEmpty {
                Section("Commentary") {
                    ForEach(Array(m.comments.enumerated()), id: \.offset) { _, c in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(markdown(c.commentary))
                            let by = [c.author, Dates.format(c.date)].compactMap { $0 }.joined(separator: " · ")
                            if !by.isEmpty { Text(by).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }

            ForEach(Array(m.appeals.enumerated()), id: \.offset) { _, a in AppealSection(appeal: a) }
            ForEach(Array(m.judicialReviews.enumerated()), id: \.offset) { _, r in JudicialReviewSection(review: r) }

            if !m.events.isEmpty {
                Section("Timeline") {
                    ForEach(Array(m.events.sorted { ($0.date ?? "") > ($1.date ?? "") }.enumerated()), id: \.offset) { _, e in
                        TimelineRow(event: e) { allReasons = $0 }
                    }
                }
            }

            if !m.similarMergers.isEmpty {
                Section("Similar mergers") {
                    ForEach(m.similarMergers, id: \.mergerId) { s in
                        MergerLink(data: MergerRowData(
                            id: s.mergerId, name: s.mergerName,
                            outcome: OutcomeInput(
                                status: s.status, determination: s.acccDetermination, hasConditions: false,
                                isWaiver: s.mergerId.hasPrefix("WA-"), stage: nil, appeal: nil, underAppeal: false
                            )
                        ))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await model.repo.refreshDetail(m.mergerId) }
        .userActivity(SystemContext.viewMergerActivity, element: m) { merger, activity in
            SystemContext.configure(activity, merger: merger, following: model.isFollowing(merger.mergerId))
        }
        .task(id: m.mergerId) {
            let following = model.isFollowing(m.mergerId)
            await SpotlightIndexer.shared.indexMerger(m, following: following)
            SystemContext.donateOpenMerger(m, following: following)
        }
        .sheet(isPresented: Binding(get: { allReasons != nil }, set: { if !$0 { allReasons = nil } })) {
            NavigationStack {
                ScrollView {
                    ReasonsText(blocks: allReasons ?? []).padding()
                }
                .navigationTitle("Reasons")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { allReasons = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    /// The newest determination's reasons.
    private var latestReasons: (event: MergerEvent, blocks: [Reasons.Block])? {
        m.events.sorted { ($0.date ?? "") > ($1.date ?? "") }
            .lazy
            .map { (event: $0, blocks: Reasons.forEvent($0)) }
            .first { !$0.blocks.isEmpty }
    }
}

/// The outcome, coloured as the site colours a merger's header.
private struct Header: View {
    var m: MergerDetail

    var body: some View {
        let o = m.outcomeInput
        let h = o.headerStatus
        let style = OutcomeStyle.of(h?.label)
        let contested = m.underAppeal || m.underJudicialReview
        let deep = (h?.decided ?? false) || contested
        let fill: Color = contested ? .appealIndigo : style.fill
        let line = [
            o.outcomeText, o.stageLabel, m.isWaiver ? "Waiver" : nil,
            m.underAppeal ? "Under appeal" : nil, m.underJudicialReview ? "Under judicial review" : nil,
        ].compactMap { $0 }.joined(separator: " · ")
        ZStack(alignment: .topTrailing) {
            Image(systemName: contested ? "building.columns.fill" : style.symbol)
                .font(.system(size: 120))
                .foregroundStyle((deep ? Color.white : style.color).opacity(0.12))
                .offset(x: 24, y: -16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(line.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                Text(m.mergerName)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(m.mergerId)
                    .font(.subheadline.monospaced())
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(deep ? Color.white : Color.primary)
            .padding(20)
        }
        .background(deep ? AnyShapeStyle(fill) : AnyShapeStyle(style.color.opacity(0.12)), in: .rect(cornerRadius: 24))
        .clipShape(.rect(cornerRadius: 24))
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .accessibilityElement(children: .combine)
    }
}

private struct Facts: View {
    var m: MergerDetail

    var body: some View {
        let waiver = m.isWaiver
        if let d = Dates.format(m.effectiveNotificationDatetime) {
            LabeledContent(waiver ? "Applied" : "Notified", value: d)
        }
        if let first = Dates.format(m.originalNotificationDatetime), first != Dates.format(m.effectiveNotificationDatetime) {
            LabeledContent("First notified", value: first)
        }
        if (Dates.daysUntil(m.consultationResponseDueDate) ?? -1) >= 0, let d = Dates.format(m.consultationResponseDueDate) {
            LabeledContent("Consultation responses due", value: d)
        }
        if let d = Dates.format(m.determinationPublicationDate) {
            LabeledContent("Determined", value: d)
        } else if let d = Dates.format(m.endOfDeterminationPeriod), m.status != Status.assessmentCeased {
            LabeledContent("Determination due", value: d)
        }
        if m.acccDetermination == nil, !waiver, let e = m.phase1Estimate, let days = e.expectedBusinessDays {
            let range = e.rangeBusinessDays.count == 2 ? " (\(e.rangeBusinessDays[0])–\(e.rangeBusinessDays[1]))" : ""
            LabeledContent("Typical phase 1", value: "\(days) business days\(range)")
        }
        if let p2 = m.phase2Determination {
            LabeledContent("Phase 2 determination", value: [p2, Dates.format(m.phase2DeterminationDate)].compactMap { $0 }.joined(separator: " · "))
        }
        if let d = Dates.format(m.ceasedDate) { LabeledContent("Ceased", value: d) }
        if let stage = m.stage { LabeledContent("Stage", value: stage) }
    }
}

/// Reasons as the register sets them out: headings, numbered paragraphs, bullets, lettered items.
struct ReasonsText: View {
    var blocks: [Reasons.Block]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                switch b {
                case let .heading(t):
                    Text(t).font(.headline)
                case let .paragraph(t, number):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let number { Text(number).font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
                        Text(t).font(.callout)
                    }
                case let .bullets(items):
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•")
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.text)
                                    ForEach(item.children, id: \.self) { c in
                                        HStack(alignment: .firstTextBaseline, spacing: 6) { Text("◦"); Text(c) }
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .font(.callout)
                        }
                    }
                case let .lettered(items):
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(item.letter).monospacedDigit().foregroundStyle(.secondary)
                                Text(item.text)
                            }
                            .font(.callout)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

private struct PartiesSection: View {
    var title: String
    var parties: [Party]

    var body: some View {
        let names = parties.displayParties()
        if !names.isEmpty {
            Section(title) {
                ForEach(names, id: \.self) { p in
                    if let page = p.pageId {
                        NavigationLink(p.name, value: Route.party(page))
                    } else {
                        Text(p.name)
                    }
                }
            }
        }
    }
}

private struct TimelineRow: View {
    @Environment(AppModel.self) private var model
    var event: MergerEvent
    var showReasons: ([Reasons.Block]) -> Void

    var body: some View {
        let reasons = Reasons.forEvent(event)
        let document = documentURL(urlGh: event.urlGh, url: event.url)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(event.isDeterminationEvent ? Color.brand : Color.secondary.opacity(0.5))
                    .frame(width: 10, height: 10)
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.label).font(.subheadline)
                    if let d = Dates.format(event.date) { Text(d).font(.caption).foregroundStyle(.secondary) }
                }
            }
            if document != nil || !reasons.isEmpty {
                HStack(spacing: 16) {
                    if let document {
                        Button("Open document", systemImage: "doc.richtext") { model.browse(document) }
                    }
                    if !reasons.isEmpty {
                        Button("Show reasons", systemImage: "text.alignleft") { showReasons(reasons) }
                    }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
                .padding(.leading, 20)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct AppealSection: View {
    @Environment(AppModel.self) private var model
    var appeal: AppealSummary

    var body: some View {
        Section("Tribunal review") {
            if let type = appeal.appealType { LabeledContent("Appeal", value: Digests.appealLabel(type)) }
            if let who = appeal.appellant { LabeledContent("Lodged by", value: who) }
            if let n = appeal.tribunalNumber { LabeledContent("Matter", value: n) }
            if let d = Dates.format(appeal.filedDate) { LabeledContent("Filed", value: d) }
            if let span = Dates.span(appeal.hearingDate, appeal.hearingEndDate) { LabeledContent("Hearing", value: span) }
            if let status = appeal.status { LabeledContent("Status", value: status.capitalized) }
            if let outcome = appeal.outcome { LabeledContent("Outcome", value: outcome.replacingOccurrences(of: "_", with: " ").capitalized) }
            if let url = appeal.tribunalUrl {
                Button("Open on the Tribunal's site", systemImage: "building.columns") { model.browse(url) }
            }
        }
    }
}

private struct JudicialReviewSection: View {
    @Environment(AppModel.self) private var model
    var review: JudicialReview

    var body: some View {
        Section("Federal Court judicial review") {
            if let who = review.applicant { LabeledContent("Applicant", value: who) }
            if let n = review.caseNumber { LabeledContent("File", value: n) }
            if let d = Dates.format(review.filedDate) { LabeledContent("Filed", value: d) }
            if let status = review.status { LabeledContent("Status", value: status.capitalized) }
            if let outcome = review.outcome { LabeledContent("Outcome", value: outcome) }
            ForEach(Array(review.listings.filter { $0.hearing && (Dates.daysUntil($0.date) ?? -1) >= 0 }.enumerated()), id: \.offset) { _, l in
                LabeledContent("Hearing", value: [Dates.format(l.date), l.time].compactMap { $0 }.joined(separator: ", "))
            }
            if let url = review.caseUrl {
                Button("Open on the Commonwealth Courts Portal", systemImage: "building.columns") { model.browse(url) }
            }
        }
    }
}

/// A well-formed number the register doesn't have (yet): it can still be followed.
private struct NotOnRegister: View {
    @Environment(AppModel.self) private var model
    var id: String

    var body: some View {
        let following = model.isFollowing(id)
        ContentUnavailableView {
            Label(following ? "Following \(id)" : "\(id) isn’t on the register", systemImage: following ? "bookmark.fill" : "magnifyingglass")
        } description: {
            Text(following
                ? "You’ll be told when the ACCC publishes it."
                : "The ACCC hasn’t published this matter yet. Follow it to be told when it appears.")
        } actions: {
            Button(following ? "Unfollow" : "Follow anyway") { model.toggleFollow(id) }
                .buttonStyle(.borderedProminent)
        }
    }
}
