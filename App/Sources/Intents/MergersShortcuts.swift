import AppIntents

/// Curated Siri & Spotlight App Shortcuts for mergers.fyi (available immediately
/// on install with zero user setup; capped at Apple's 10-shortcut limit).
struct MergersShortcuts: AppShortcutsProvider {
    nonisolated static var shortcutTileColor: ShortcutTileColor { .teal }

    nonisolated static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetWeeklyDigestIntent(),
            phrases: [
                "Catch me up in \(.applicationName)",
                "Weekly digest in \(.applicationName)",
                "What happened on the merger register in \(.applicationName)",
                "Merger news in \(.applicationName)",
            ],
            shortTitle: "Catch Me Up",
            systemImageName: "newspaper.fill"
        )
        AppShortcut(
            intent: GetUpcomingDeadlinesIntent(),
            phrases: [
                "What's coming up in \(.applicationName)",
                "Upcoming merger deadlines in \(.applicationName)",
                "Check upcoming dates in \(.applicationName)",
            ],
            shortTitle: "Coming Up",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: CheckFollowedUpdatesIntent(),
            phrases: [
                "Check my followed mergers in \(.applicationName)",
                "Any merger updates in \(.applicationName)",
                "Check updates in \(.applicationName)",
            ],
            shortTitle: "Check Updates",
            systemImageName: "bookmark.fill"
        )
        AppShortcut(
            intent: GetRegisterStatsIntent(),
            phrases: [
                "Merger register stats in \(.applicationName)",
                "How many mergers are under assessment in \(.applicationName)",
                "ACCC decision times in \(.applicationName)",
            ],
            shortTitle: "Register Stats",
            systemImageName: "hourglass"
        )
        AppShortcut(
            intent: GetMergerStatusIntent(),
            phrases: [
                "Check merger status in \(.applicationName)",
                "Check \(\.$merger) in \(.applicationName)",
                "Status of \(\.$merger) in \(.applicationName)",
            ],
            shortTitle: "Merger Status",
            systemImageName: "checkmark.seal.fill"
        )
        AppShortcut(
            intent: GetMergerBriefIntent(),
            phrases: [
                "Brief me on \(\.$merger) in \(.applicationName)",
                "Summarise \(\.$merger) in \(.applicationName)",
                "Merger brief in \(.applicationName)",
            ],
            shortTitle: "Merger Brief",
            systemImageName: "doc.text.fill"
        )
        AppShortcut(
            intent: FollowMergerIntent(),
            phrases: [
                "Follow \(\.$merger) in \(.applicationName)",
                "Track \(\.$merger) in \(.applicationName)",
            ],
            shortTitle: "Follow Merger",
            systemImageName: "bookmark.badge.plus"
        )
        AppShortcut(
            intent: GetRecentActivityIntent(),
            phrases: [
                "Recent merger activity in \(.applicationName)",
                "What's new in \(.applicationName)",
            ],
            shortTitle: "Recent Activity",
            systemImageName: "clock.arrow.circlepath"
        )
        AppShortcut(
            intent: OpenMergerIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Show \(\.$target) in \(.applicationName)",
            ],
            shortTitle: "Open Merger",
            systemImageName: "arrow.up.forward.app"
        )
    }
}
