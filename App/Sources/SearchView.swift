import MergersKit
import SwiftUI

/// Search everything: industries, then mergers by name, party or number.
struct SearchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let query = model.searchText.trimmingCharacters(in: .whitespaces)
        let mergers = Search.apply(model.repo.list.value ?? [], ListFilter(query: query), tracked: [])
        let industries = Search.industries(model.repo.industries.value?.industries ?? [], query)
        let typedId = MergerIds.parse(query)
        List {
            if query.isEmpty {
                Section {
                    NavigationLink(value: Route.industries) { Label("Browse industries", systemImage: "building.2") }
                    Button { model.openDigest() } label: { Label("Catch me up", systemImage: "newspaper") }
                    Button { model.openMergers() } label: { Label("All mergers", systemImage: "list.bullet.rectangle.portrait") }
                } footer: {
                    Text("Search by merger or party name, industry, or a merger number like MN-01016.")
                }
            } else {
                if let typedId, !mergers.contains(where: { $0.mergerId == typedId }) {
                    Section("Merger number") {
                        NavigationLink(value: Route.merger(typedId)) {
                            Label("\(typedId) — not in the list yet", systemImage: "number")
                        }
                    }
                }
                if !industries.isEmpty {
                    Section("Industries") {
                        ForEach(industries.prefix(4)) { i in
                            NavigationLink(value: Route.industry(i.code)) {
                                LabeledContent(i.name, value: "\(i.mergerCount)")
                            }
                        }
                        if industries.count > 4 {
                            NavigationLink("Show all \(industries.count) industries", value: Route.industries)
                        }
                    }
                }
                if !mergers.isEmpty {
                    Section("Mergers") {
                        ForEach(mergers.prefix(10)) { m in MergerLink(data: MergerRowData(m)) }
                        if mergers.count > 10 {
                            Button("See all \(mergers.count) mergers") { model.openMergers(query: query) }
                        }
                    }
                }
                if mergers.isEmpty && industries.isEmpty && typedId == nil {
                    ContentUnavailableView.search(text: query)
                        .listRowBackground(Color.clear)
                }
            }
        }
        .navigationTitle("Search")
        .searchable(text: $model.searchText, placement: .automatic, prompt: "Mergers, parties, industries")
        .task {
            if model.repo.industries.value == nil { await model.repo.refreshIndustries() }
            if model.repo.list.value == nil { await model.repo.refreshList() }
        }
    }
}
