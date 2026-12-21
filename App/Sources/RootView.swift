import MergersKit
import SwiftUI

/// The tabs: Dashboard, Mergers, Following, and Search (the system's search
/// tab). On iPad the tab bar becomes a sidebar.
struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let selection = Binding<AppTab>(
            get: { model.tab },
            set: { tab in
                if tab == model.tab { model.reselect(tab) } else { model.tab = tab }
            }
        )
        TabView(selection: selection) {
            Tab("Dashboard", systemImage: "square.grid.2x2", value: AppTab.dashboard) {
                NavigationStack(path: model.path(for: .dashboard)) { DashboardView().routes() }
            }
            Tab("Mergers", systemImage: "list.bullet.rectangle.portrait", value: AppTab.mergers) {
                NavigationStack(path: model.path(for: .mergers)) { MergersView().routes() }
            }
            Tab("Following", systemImage: "bookmark", value: AppTab.following) {
                NavigationStack(path: model.path(for: .following)) { FollowingView().routes() }
            }
            .badge(model.unread.count)
            Tab(value: AppTab.search, role: .search) {
                NavigationStack(path: model.path(for: .search)) { SearchView().routes() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(.brand)
        .environment(\.openURL, OpenURLAction { url in
            // A mergers.fyi page the app has a screen for opens there; anything
            // else (documents, the ACCC) in Safari's sheet.
            if let link = SiteLink.from(url), url.scheme != "mailto" {
                _ = link
                model.handle(url)
            } else if url.scheme == "https" || url.scheme == "http" {
                model.browse(url)
            } else {
                return .systemAction
            }
            return .handled
        })
        .sheet(item: $model.browsing) { item in
            SafariView(url: item.url).ignoresSafeArea()
        }
        .task {
            await model.refreshNotificationStatus()
            async let listTask: Void = model.repo.refreshList()
            async let industriesTask: Void = model.repo.refreshIndustries()
            _ = await (listTask, industriesTask)
            await model.indexSystemContent()
            MergersShortcuts.updateAppShortcutParameters()
        }
    }
}

extension View {
    /// Every screen a tab's stack can push.
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case let .merger(id): MergerDetailView(id: id)
            case let .industry(code): IndustryView(code: code)
            case let .party(id): PartyView(id: id)
            case .industries: IndustriesView()
            case .digest: DigestView()
            case .settings: SettingsView()
            }
        }
    }
}

/// The cog that opens Settings.
struct SettingsButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            model.open(.settings)
        } label: {
            Label("Settings", systemImage: "gearshape")
        }
    }
}
