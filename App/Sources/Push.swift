import Foundation
import MergersKit
import Observation
import UIKit
#if canImport(FirebaseMessaging)
import FirebaseCore
import FirebaseMessaging
#endif

/// Push: mergers.fyi tells the phone when something it follows has changed,
/// rather than the phone asking every couple of hours.
///
/// Firebase Cloud Messaging topics, one per thing that can be followed, as
/// the Android app and the site's browser notifications use. The phone
/// subscribes to the topics for what it follows, so the follow list stays on
/// the phone. A message carries no news, only "check now": a silent push that
/// runs the same check as the schedule.
///
/// Inert until the app is built with a GoogleService-Info.plist (and signed
/// with a team that has push, which needs the paid Apple Developer Program).
@Observable
final class Push: NSObject {
    static let shared = Push()

    /// Firebase is set up in this build.
    private(set) var configured = false

    @ObservationIgnored private let defaults = SharedContainer.defaults
    @ObservationIgnored private var wanted: TrackingState?

    /// At least one topic subscription has gone through, so pushes can arrive.
    var ready: Bool { defaults.bool(forKey: "push.ready") }

    private var subscribed: Set<String> {
        get { Set(defaults.stringArray(forKey: "push.topics") ?? []) }
        set { defaults.set(Array(newValue).sorted(), forKey: "push.topics") }
    }

    func configure(state: TrackingState) {
        #if canImport(FirebaseMessaging)
        guard !configured, Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
        Messaging.messaging().delegate = self
        configured = true
        start(state: state)
        #endif
    }

    /// Ask APNs for a token (no prompt: silent pushes need no permission).
    func start(state: TrackingState) {
        guard configured else { return }
        wanted = state
        if !PushTopics.topics(state).isEmpty { UIApplication.shared.registerForRemoteNotifications() }
    }

    func apnsToken(_ token: Data) {
        #if canImport(FirebaseMessaging)
        Messaging.messaging().apnsToken = token
        if let wanted { syncTopics(wanted) }
        #endif
    }

    /// Subscribe to what's followed, and leave what isn't.
    func syncTopics(_ state: TrackingState) {
        wanted = state
        guard configured else { return }
        #if canImport(FirebaseMessaging)
        let want = PushTopics.topics(state)
        if !want.isEmpty && !UIApplication.shared.isRegisteredForRemoteNotifications {
            UIApplication.shared.registerForRemoteNotifications()
        }
        guard Messaging.messaging().apnsToken != nil else { return }
        for topic in want.subtracting(subscribed) {
            Messaging.messaging().subscribe(toTopic: topic) { @Sendable error in
                guard error == nil else { return }
                Task { @MainActor in
                    Push.shared.subscribed.insert(topic)
                    Push.shared.defaults.set(true, forKey: "push.ready")
                }
            }
        }
        for topic in subscribed.subtracting(want) {
            Messaging.messaging().unsubscribe(fromTopic: topic) { @Sendable error in
                guard error == nil else { return }
                Task { @MainActor in Push.shared.subscribed.remove(topic) }
            }
        }
        #endif
    }

    /// A new FCM token has no subscriptions: start again.
    fileprivate func tokenChanged(_ token: String?) {
        guard defaults.string(forKey: "push.token") != token else { return }
        defaults.set(token, forKey: "push.token")
        subscribed = []
        if let wanted { syncTopics(wanted) }
    }
}

#if canImport(FirebaseMessaging)
extension Push: MessagingDelegate {
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in Push.shared.tokenChanged(fcmToken) }
    }
}
#endif
