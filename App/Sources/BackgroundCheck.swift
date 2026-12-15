import BackgroundTasks
import MergersKit

/// The scheduled follow check: the fallback for push, every couple of hours
/// until push is known to work, twice a day after (iOS decides exactly when).
enum BackgroundCheck {
    static let identifier = "fyi.mergers.app.check"
    static let pollHours: Double = 2
    static let fallbackHours: Double = 12

    private static var running: Task<Void, Never>?

    /// Before the app finishes launching, as BGTaskScheduler requires.
    static func register(_ model: AppModel) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            // Delivered on the main queue (`using: .main`).
            nonisolated(unsafe) let refresh = task
            refresh.expirationHandler = { @Sendable in
                Task { @MainActor in BackgroundCheck.running?.cancel() }
            }
            Task { @MainActor in
                BackgroundCheck.schedule(state: model.state)
                let work = Task { @MainActor in _ = await model.runCheck() }
                BackgroundCheck.running = work
                await work.value
                refresh.setTaskCompleted(success: !work.isCancelled)
            }
        }
    }

    static func schedule(state: TrackingState) {
        guard state.wantsChecks else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        let hours = Push.shared.ready ? fallbackHours : pollHours
        request.earliestBeginDate = Date(timeIntervalSinceNow: hours * 3600)
        // Fails in the simulator, and with Background App Refresh off: the app still checks when opened.
        try? BGTaskScheduler.shared.submit(request)
    }

    /// The words Settings shows for how alerts are checked.
    static var scheduleText: String {
        if Push.shared.ready { return "mergers.fyi tells this iPhone when something you follow changes; it also checks about twice a day." }
        if Push.shared.configured { return "Checked every couple of hours, until mergers.fyi can send word straight away." }
        return "Checked every couple of hours in the background, and whenever you open the app. iOS decides exactly when."
    }
}
