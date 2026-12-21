import AppIntents
import CoreSpotlight
import MergersKit
import SwiftUI
import UserNotifications

@main
struct MergersApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(delegate.model)
                .preferredColorScheme(delegate.model.appearance.scheme)
                .onOpenURL { delegate.model.handle($0) }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { delegate.model.handle(url) }
                }
                .onContinueUserActivity(SystemContext.viewMergerActivity) { continueActivity($0) }
                .onContinueUserActivity(SystemContext.viewIndustryActivity) { continueActivity($0) }
                .onContinueUserActivity(SystemContext.viewPartyActivity) { continueActivity($0) }
                .onContinueUserActivity(SystemContext.viewDigestActivity) { continueActivity($0) }
                .onContinueUserActivity(CSSearchableItemActionType) { continueActivity($0) }
        }
        .onChange(of: phase) { _, now in
            let model = delegate.model
            switch now {
            case .active:
                Task {
                    await model.refreshNotificationStatus()
                    await model.sync()
                }
            case .background:
                BackgroundCheck.schedule(state: model.state)
            default:
                break
            }
        }
    }

    private func continueActivity(_ activity: NSUserActivity) {
        if let url = SystemContext.url(from: activity) {
            delegate.model.handle(url)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let model = AppModel(source: SharedContainer.dataSource(), defaults: SharedContainer.defaults)

    override init() {
        super.init()
        let liveModel = model
        IntentData.liveModel = liveModel
        IntentNavigation.install { url in liveModel.handle(url) }
        MergersShortcuts.updateAppShortcutParameters()
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BackgroundCheck.register(model)
        Push.shared.configure(state: model.state)
        BackgroundCheck.schedule(state: model.state)
        seedFromLaunchArguments()
        return true
    }

    /// For CI's screenshots: `-follow MN-01068,WA-01087` starts with these
    /// followed, and `-open mergersfyi://mergers/MN-01068` opens a screen
    /// (simctl's openurl asks "Open in mergers.fyi?" first, which nobody taps).
    private func seedFromLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        if let open = value("-open"), let url = URL(string: open) { model.handle(url) }
        guard let follow = value("-follow") else { return }
        let ids = follow.split(separator: ",").map(String.init)
        Task {
            for id in ids where !model.isFollowing(id) { await model.tracker.track(id) }
            await model.sync()
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Push.shared.apnsToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}

    /// A "check now" from mergers.fyi.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        await model.runCheck() ? .newData : .failed
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo["link"] as? String, let url = URL(string: link) else { return }
        await MainActor.run { self.model.handle(url) }
    }
}
