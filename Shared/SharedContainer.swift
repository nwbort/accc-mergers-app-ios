import Foundation
import MergersKit

/// What the app and its widgets share: the app group's folder and defaults.
/// An unsigned build (the simulator in CI, or an IPA re-signed without the
/// group) has no group container, so each falls back to its own.
enum SharedContainer {
    static let appGroup = "group.fyi.mergers.app"

    static var groupURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static var defaults: UserDefaults {
        groupURL != nil ? (UserDefaults(suiteName: appGroup) ?? .standard) : .standard
    }

    /// Where the site's files are kept with their ETags.
    static var dataDirectory: URL {
        let base = groupURL?.appendingPathComponent("Library/Caches", isDirectory: true)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("data", isDirectory: true)
    }

    static func dataSource() -> HTTPDataSource { HTTPDataSource(cacheDir: dataDirectory) }

    /// The follow state as the app last saved it.
    static func trackingState() -> TrackingState {
        DefaultsPersistence(defaults: defaults).load() ?? TrackingState()
    }
}
