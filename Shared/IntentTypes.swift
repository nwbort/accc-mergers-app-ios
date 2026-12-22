import AppIntents
import Foundation
import MergersKit

/// The kinds of date a Coming up widget or deadline query can filter by.
/// Shared between the app and its widget extension so Shortcuts and widgets speak the same type.
nonisolated enum DateKind: String, AppEnum, Sendable {
    case determination, consultation, concerns, publicBenefit, hearing

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kind of date"
    static let caseDisplayRepresentations: [DateKind: DisplayRepresentation] = [
        .determination: DisplayRepresentation(title: "Determinations due", image: .init(systemName: "checkmark.seal.fill")),
        .consultation: DisplayRepresentation(title: "Consultation responses due", image: .init(systemName: "bubble.left.and.bubble.right.fill")),
        .concerns: DisplayRepresentation(title: "Notices of competition concerns", image: .init(systemName: "exclamationmark.triangle.fill")),
        .publicBenefit: DisplayRepresentation(title: "Public benefit assessments", image: .init(systemName: "scalemass.fill")),
        .hearing: DisplayRepresentation(title: "Tribunal and court hearings", image: .init(systemName: "building.columns.fill")),
    ]

    var kind: EventKind { EventKind(rawValue: rawValue) ?? .other }
}

/// Top-level destinations in mergers.fyi, shared with Control Center controls and App Intents.
nonisolated enum AppSection: String, AppEnum, Sendable {
    case dashboard, mergers, following, search, industries, digest, settings

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Screen"
    static let caseDisplayRepresentations: [AppSection: DisplayRepresentation] = [
        .dashboard: DisplayRepresentation(title: "Dashboard", image: .init(systemName: "square.grid.2x2")),
        .mergers: DisplayRepresentation(title: "Mergers", image: .init(systemName: "list.bullet.rectangle.portrait")),
        .following: DisplayRepresentation(title: "Following", image: .init(systemName: "bookmark")),
        .search: DisplayRepresentation(title: "Search", image: .init(systemName: "magnifyingglass")),
        .industries: DisplayRepresentation(title: "Industries", image: .init(systemName: "building.2")),
        .digest: DisplayRepresentation(title: "Catch me up", subtitle: "Weekly digest", image: .init(systemName: "newspaper")),
        .settings: DisplayRepresentation(title: "Settings", image: .init(systemName: "gearshape")),
    ]

    var link: SiteLink {
        switch self {
        case .dashboard: .dashboard
        case .mergers: .mergers
        case .following: .following
        case .search: .search
        case .industries: .industries
        case .digest: .digest(section: nil)
        case .settings: .settings
        }
    }
}

/// Hook registered by the app on launch so shared intents (used by Control Center
/// controls and Shortcuts) can route straight into the live UI without needing
/// universal links.
@MainActor
enum IntentNavigation {
    static var handleURL: ((URL) -> Void)?
    static var pendingURL: URL?

    static func open(_ url: URL) {
        if let handleURL {
            handleURL(url)
        } else {
            pendingURL = url
        }
    }

    static func install(_ handler: @escaping (URL) -> Void) {
        handleURL = handler
        if let pending = pendingURL {
            pendingURL = nil
            handler(pending)
        }
    }
}

/// Opens a screen in mergers.fyi. Shared with the widget extension so Control Center
/// and Lock Screen controls can launch directly into Search, Catch me up or Following.
struct OpenSectionIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Open Screen"
    nonisolated static let description = IntentDescription("Opens a screen in mergers.fyi.")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Screen", default: .dashboard)
    var section: AppSection

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$section) in mergers.fyi")
    }

    nonisolated init() {}

    nonisolated init(section: AppSection) {
        self.section = section
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentNavigation.open(section.link.appURL)
        return .result()
    }
}
