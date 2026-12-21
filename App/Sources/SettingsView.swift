import AppIntents
import MergersKit
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var copiedAddress = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                if model.notificationStatus == .denied {
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Notifications are off for mergers.fyi. Turn them on in Settings.", systemImage: "bell.slash")
                    }
                }
                Toggle(isOn: Binding(get: { model.state.autoTrackPhase2 }, set: { model.setAutoTrackPhase2($0) })) {
                    Text("Follow every phase 2 matter")
                    Text("Each matter referred to phase 2 is followed as it’s referred. Unfollow one and it stays unfollowed.")
                }
                Toggle(isOn: Binding(get: { model.state.notifyNewFilings }, set: { model.setNotifyNewFilings($0) })) {
                    Text("Every new filing")
                    Text("A notification for each merger notified to the ACCC, followed or not.")
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text(BackgroundCheck.scheduleText)
            }

            Section {
                SiriTipView(intent: GetWeeklyDigestIntent())
                    .siriTipViewStyle(.automatic)
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                ShortcutsLink()
            } header: {
                Text("Siri & Shortcuts")
            } footer: {
                Text("Ask Siri to catch you up, check a merger’s status, list upcoming dates, or search mergers.fyi — and build automations or Action Button shortcuts in the Shortcuts app.")
            }

            Section("Appearance") {
                Picker("Theme", selection: $model.appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("About") {
                Button { model.browse(URL.site("/")) } label: {
                    LabeledContent("mergers.fyi", value: "Australian merger tracker")
                }
                Button("Weekly email") { model.openDigestSignup() }
                Button("Send feedback") { sendFeedback() }
                Button("Made by Nick Twort") { model.browse(URL.site("/nick-twort")) }
                Button("Privacy policy") { model.browse(URL.site("/privacy")) }
                LabeledContent("Version", value: Feedback.version)
            }
        }
        .navigationTitle("Settings")
        .alert("No mail app", isPresented: $copiedAddress) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(Feedback.address) is copied.")
        }
    }

    private func sendFeedback() {
        guard let url = Feedback.mailURL() else { return }
        Task {
            if await !UIApplication.shared.open(url) {
                UIPasteboard.general.string = Feedback.address
                copiedAddress = true
            }
        }
    }
}

/// Feedback by email, with what the app is running on below the space to write.
enum Feedback {
    static let address = "ios@mergers.fyi"

    static var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// "iPhone12,8": the model, which UIDevice only gives as "iPhone".
    static var machine: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Enough to place a bug, nothing about the person.
    static var details: String {
        let device = UIDevice.current
        return "App: \(Bundle.main.bundleIdentifier ?? "") \(version)\nPhone: \(machine), \(device.systemName) \(device.systemVersion)"
    }

    static func mailURL() -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = address
        c.queryItems = [
            URLQueryItem(name: "subject", value: "mergers.fyi app feedback"),
            URLQueryItem(name: "body", value: "\n\n\n--\n\(details)"),
        ]
        return c.url
    }
}
