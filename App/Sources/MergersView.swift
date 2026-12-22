import MergersKit
import SwiftUI

/// Every merger, searched, filtered and sorted on the phone, as the site's /mergers.
struct MergersView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let all = model.repo.list.value ?? []
        let shown = Search.apply(all, model.filter, tracked: model.state.trackedSet)
        List {
            if model.repo.list.value == nil {
                LoadedContent(loaded: model.repo.list, retry: model.repo.refreshList) { _ in EmptyView() }
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(shown) { m in MergerLink(data: MergerRowData(m)) }
                } header: {
                    HStack {
                        Text("\(shown.count) \(shown.count == 1 ? "matter" : "matters")")
                        Spacer()
                        Button("By industry") { model.open(.industries) }
                            .font(.footnote.weight(.semibold))
                            .textCase(nil)
                    }
                }
                if shown.isEmpty {
                    ContentUnavailableView.search(text: model.filter.query)
                        .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Mergers")
        .searchable(text: $model.filter.query, prompt: "Search mergers, parties, industries")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { FilterMenu(filter: $model.filter) }
        }
        .refreshable { await model.repo.refreshList() }
        .task { if model.repo.list.value == nil { await model.repo.refreshList() } }
        .animation(.default, value: model.filter)
    }
}

/// Following only, phase, status and sort, in one menu.
private struct FilterMenu: View {
    @Binding var filter: ListFilter

    var body: some View {
        Menu {
            Toggle(isOn: $filter.followedOnly) { Label("Following only", systemImage: "bookmark") }
            Picker(selection: $filter.phase) {
                Text("Any phase").tag(PhaseFilter?.none)
                ForEach(PhaseFilter.allCases) { Text($0.label).tag(Optional($0)) }
            } label: {
                Label("Phase", systemImage: "square.stack.3d.up")
            }
            .pickerStyle(.menu)
            Picker(selection: $filter.status) {
                Text("Any status").tag(String?.none)
                ForEach(Status.filterOptions, id: \.self) { Text($0).tag(Optional($0)) }
            } label: {
                Label("Status", systemImage: "checkmark.seal")
            }
            .pickerStyle(.menu)
            Picker(selection: $filter.sort) {
                ForEach(SortOrder.allCases) { Text($0.label).tag($0) }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .pickerStyle(.menu)
            if filter.isFiltering {
                Button("Clear filters", role: .destructive) {
                    filter = ListFilter(query: filter.query, sort: filter.sort)
                }
            }
        } label: {
            Label("Filter", systemImage: filter.isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}

/// Every industry with mergers in it, as the site's /industries.
struct IndustriesView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    var body: some View {
        let repo = model.repo
        List {
            if let index = repo.industries.value {
                let shown = Search.industries(index.industries, query)
                let reviews = shown.reduce(0) { $0 + $1.mergerCount }
                let top = max(index.industries.map(\.mergerCount).max() ?? 1, 1)
                Section("\(shown.count) of \(index.industries.count) industries · \(reviews) reviews") {
                    ForEach(shown) { i in
                        NavigationLink(value: Route.industry(i.code)) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(i.name).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    if model.state.isIndustryTracked(i.code) {
                                        Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(Color.brand)
                                    }
                                }
                                ProgressView(value: Double(i.mergerCount), total: Double(top))
                                    .tint(.brand)
                                HStack {
                                    Text(i.code)
                                    Spacer()
                                    let share = index.totalMergers > 0 ? Double(i.mergerCount) / Double(index.totalMergers) : 0
                                    Text("\(i.mergerCount) · \(share.formatted(.percent.precision(.fractionLength(0))))")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .swipeActions {
                            let following = model.state.isIndustryTracked(i.code)
                            Button(following ? "Unfollow" : "Follow", systemImage: following ? "bookmark.slash" : "bookmark") {
                                model.toggleFollowIndustry(i.code, name: i.name)
                            }
                            .tint(following ? .gray : .brand)
                        }
                    }
                }
            } else {
                LoadedContent(loaded: repo.industries, retry: repo.refreshIndustries) { _ in EmptyView() }
            }
        }
        .navigationTitle("Industries")
        .searchable(text: $query, prompt: "Search by industry name or code")
        .refreshable { await repo.refreshIndustries() }
        .task { await repo.refreshIndustries() }
    }
}

/// A row of stat cards.
struct StatGrid: View {
    var stats: [(String, String)]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(stats, id: \.1) { value, label in StatCard(value: value, label: label) }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
}

/// An ANZSIC industry: its place in the tree, its counts, its sub-industries
/// and its mergers by phase, as the site's IndustryDetail.
struct IndustryView: View {
    @Environment(AppModel.self) private var model
    var code: String
    @State private var query = ""

    var body: some View {
        let loaded = model.repo.division(code)
        List {
            if let file = loaded.value {
                if let node = file.node(code) {
                    content(node)
                } else {
                    ContentUnavailableView("No mergers in \(code)", systemImage: "building.2", description: Text("The register has no reviews in this industry yet."))
                }
            } else {
                LoadedContent(loaded: loaded, retry: { await model.repo.refreshDivision(code) }) { _ in EmptyView() }
            }
        }
        .navigationTitle(loaded.value?.node(code)?.name ?? code)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let node = loaded.value?.node(code) {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    let following = model.state.isIndustryTracked(code)
                    Button {
                        model.toggleFollowIndustry(code, name: node.name)
                    } label: {
                        Label(following ? "Unfollow" : "Follow", systemImage: following ? "bookmark.fill" : "bookmark")
                    }
                    .sensoryFeedback(.selection, trigger: following)
                    Menu {
                        ShareLink(item: URL(string: industryPageURL(code))!, subject: Text(node.name)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        Button { model.browse(industryPageURL(code)) } label: {
                            Label("Open on mergers.fyi", systemImage: "safari")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .refreshable { await model.repo.refreshDivision(code) }
        .searchable(text: $query, placement: .navigationBarDrawer, prompt: "Search these mergers")
        .userActivity(SystemContext.viewIndustryActivity, element: loaded.value?.node(code)) { node, activity in
            SystemContext.configure(activity, industry: node, following: model.state.isIndustryTracked(node.code))
        }
        .task(id: code) {
            await model.repo.refreshDivision(code)
            if let node = model.repo.division(code).value?.node(code) {
                SystemContext.donateOpenIndustry(node, following: model.state.isIndustryTracked(node.code))
            }
        }
    }

    /// "Retail Trade › Food Retailing › …", each step a link to its own page.
    static func breadcrumb(_ ancestors: [IndustryRef]) -> AttributedString {
        var out = AttributedString()
        for (i, a) in ancestors.enumerated() {
            if i > 0 {
                var gap = AttributedString("  ›  ")
                gap.foregroundColor = .secondary
                out += gap
            }
            var step = AttributedString(a.name)
            step.link = SiteLink.industry(a.code).appURL
            out += step
        }
        return out
    }

    @ViewBuilder
    private func content(_ node: IndustryNode) -> some View {
        // The title block is the section's header, not its first row: a first
        // row's rounded corners clip whatever is drawn in their curve.
        Section {
            StatGrid(stats: [
                ("\(node.count)", "Total reviews"), ("\(node.phase2Count)", "Phase 2 reviews"),
                ("\(node.waiverCount)", "Waivers"), ("\(node.activeCount)", "Under assessment"),
            ])
        } header: {
            VStack(alignment: .leading, spacing: 6) {
                if !node.ancestors.isEmpty {
                    // One run of text with a link per step, so it wraps like a sentence.
                    Text(Self.breadcrumb(node.ancestors))
                        .font(.caption.weight(.medium))
                        .environment(\.openURL, OpenURLAction { url in
                            model.handle(url)
                            return .handled
                        })
                }
                Text(node.name).font(.title2.weight(.bold))
                Text("ANZSIC \(node.levelLabel?.lowercased() ?? "code") \(node.code) · \(node.count) \(node.count == 1 ? "merger" : "mergers")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .textCase(nil)
            .padding(.bottom, 4)
        }
        if !node.children.isEmpty {
            Section("Sub-industries") {
                ForEach(node.children) { c in
                    NavigationLink(value: Route.industry(c.code)) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(c.name).font(.subheadline)
                                Text(c.code).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(c.count)")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(.fill.tertiary, in: .capsule)
                        }
                    }
                }
            }
        }
        let mergers = Search.mergers(node.mergers, query)
        ForEach(IndustryPhase.groups(mergers), id: \.phase) { group in
            Section("\(group.phase.label) (\(group.mergers.count))") {
                ForEach(group.mergers) { m in MergerLink(data: MergerRowData(m)) }
            }
        }
    }
}

/// A party: its names, its counts, and its mergers by role and phase, as the site's PartyDetail.
struct PartyView: View {
    @Environment(AppModel.self) private var model
    var id: String
    @State private var query = ""

    var body: some View {
        let loaded = model.repo.partyShard(id)
        List {
            if let file = loaded.value {
                if let party = file.parties[id] {
                    content(party)
                } else {
                    ContentUnavailableView("Party not found", systemImage: "person.crop.circle.badge.questionmark")
                }
            } else {
                LoadedContent(loaded: loaded, retry: { await model.repo.refreshParty(id) }) { _ in EmptyView() }
            }
        }
        .navigationTitle(loaded.value?.parties[id]?.canonicalName ?? "Party")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: URL(string: partyPageURL(id))!) { Label("Share", systemImage: "square.and.arrow.up") }
                    Button { model.browse(partyPageURL(id)) } label: { Label("Open on mergers.fyi", systemImage: "safari") }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .refreshable { await model.repo.refreshParty(id) }
        .searchable(text: $query, placement: .navigationBarDrawer, prompt: "Search these mergers")
        .userActivity(SystemContext.viewPartyActivity, element: loaded.value?.parties[id]) { party, activity in
            SystemContext.configure(activity, party: party)
        }
        .task { await model.repo.refreshParty(id) }
    }

    @ViewBuilder
    private func content(_ party: PartyRecord) -> some View {
        // In the header, as on an industry's page: a first row's corners clip.
        Section {
            StatGrid(stats: [
                ("\(party.mergerCount)", "Mergers"), ("\(party.phase2Count)", "Phase 2 reviews"),
                ("\(party.waiverCount)", "Waivers"), ("\(party.activeCount)", "Under assessment"),
            ])
        } header: {
            VStack(alignment: .leading, spacing: 6) {
                Text(party.canonicalName).font(.title2.weight(.bold))
                Text("\(party.mergerCount) \(party.mergerCount == 1 ? "merger" : "mergers")")
                    .font(.subheadline).foregroundStyle(.secondary)
                let others = party.otherNames
                if !others.isEmpty {
                    let shown = others.prefix(4).joined(separator: "; ")
                    Text("Also filed as \(shown)\(others.count > 4 ? "; and \(others.count - 4) more" : "")")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(.primary)
            .textCase(nil)
            .padding(.bottom, 4)
        }
        ForEach(party.mergers.byRole, id: \.label) { role in
            ForEach(IndustryPhase.groups(Search.mergers(role.mergers, query)), id: \.phase) { group in
                Section("\(role.label) · \(group.phase.key)") {
                    ForEach(group.mergers) { m in MergerLink(data: MergerRowData(m)) }
                }
            }
        }
    }
}
