import MergersKit
import SwiftUI
import UserNotifications

/// What's followed and what's happened to it: new since you last looked,
/// what's coming up, the mergers and industries followed, and the rest.
struct FollowingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        let state = model.state
        let inbox = model.inbox
        let unread = model.unread
        let upcoming = inbox.filter(\.upcoming)
        let earlier = inbox.filter { !$0.upcoming && state.seen.contains($0.key) }.prefix(30)
        List {
            if state.followsNothing {
                ContentUnavailableView {
                    Label("You’re not following anything yet", systemImage: "bookmark")
                } description: {
                    Text("Follow a merger or an industry to hear when something happens: swipe a merger, or tap the bookmark on its page.")
                } actions: {
                    Button("Browse mergers") { model.openMergers() }.buttonStyle(.borderedProminent)
                    Button("Industries") { model.open(.industries) }
                }
                .listRowBackground(Color.clear)
            } else {
                if model.notificationStatus == .denied || model.notificationStatus == .notDetermined {
                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: "bell.slash.fill").foregroundStyle(.orange)
                            VStack(alignment: .leading) {
                                Text("Notifications are off").font(.subheadline.weight(.semibold))
                                Text("You’ll see what’s new here, but won’t be told.").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Turn on") {
                                if model.notificationStatus == .denied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                    openURL(url)
                                } else {
                                    Task { await model.askForNotifications() }
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                if !unread.isEmpty {
                    Section("New (\(unread.count))") {
                        ForEach(unread) { e in EventRow(event: e, unread: true) }
                    }
                }
                if !upcoming.isEmpty {
                    Section("Coming up") {
                        ForEach(upcoming) { e in EventRow(event: e, unread: false) }
                    }
                }
                if !state.tracked.isEmpty {
                    Section("Mergers you follow (\(state.tracked.count))") {
                        ForEach(state.tracked.reversed(), id: \.self) { id in FollowedMerger(id: id) }
                    }
                }
                if !state.industries.isEmpty {
                    Section("Industries you follow (\(state.industries.count))") {
                        ForEach(state.industries.reversed()) { ind in
                            NavigationLink(value: Route.industry(ind.code)) {
                                LabeledContent(ind.name, value: ind.code)
                            }
                            .swipeActions {
                                Button("Unfollow", systemImage: "bookmark.slash") { model.toggleFollowIndustry(ind.code, name: ind.name) }
                            }
                        }
                    }
                }
                if !earlier.isEmpty {
                    Section("Earlier") {
                        ForEach(Array(earlier)) { e in EventRow(event: e, unread: false) }
                    }
                }
                Section {
                    Button {
                        model.open(.settings)
                    } label: {
                        LabeledContent {
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        } label: {
                            Text("Alerts")
                            Text([
                                state.autoTrackPhase2 ? "Phase 2 matters followed" : "Phase 2 matters not followed",
                                state.notifyNewFilings ? "new filings on" : "new filings off",
                            ].joined(separator: " · "))
                        }
                    }
                    .foregroundStyle(.primary)
                } footer: {
                    if let error = model.lastSyncError { Text(error) }
                }
            }
        }
        .navigationTitle("Following")
        .toolbar {
            if !unread.isEmpty {
                ToolbarItem(placement: .topBarLeading) { Button("Mark all read") { model.markAllRead() } }
            }
            ToolbarItem(placement: .topBarTrailing) { SettingsButton() }
        }
        .refreshable { await model.pullFollowing() }
        .onAppear { model.followingShown() }
        .onChange(of: unread.map(\.key)) { if model.tab == .following && model.followingPath.isEmpty { model.followingShown() } }
        .task { if model.tracker.last == nil { await model.sync() } }
        .animation(.default, value: inbox)
    }
}

/// One event in the inbox: the merger (or industry), what happened, when.
private struct EventRow: View {
    var event: TrackedEvent
    var unread: Bool

    var body: some View {
        NavigationLink(value: Route.merger(event.mergerId)) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(unread ? Color.brand : .clear)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.mergerName).font(.subheadline.weight(unread ? .semibold : .regular)).lineLimit(2)
                    Text(Wording.line(event)).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                }
                Spacer(minLength: 4)
                if let when = event.upcoming ? Dates.upcoming(event.date, event.endDate) : Dates.format(event.date, compact: true) {
                    Text(when).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityLabel(unread ? "New: \(event.mergerName), \(Wording.line(event))" : "\(event.mergerName), \(Wording.line(event))")
    }
}

/// A followed merger by name, from the list (or its own file), or by number while it's awaited.
private struct FollowedMerger: View {
    @Environment(AppModel.self) private var model
    var id: String

    var body: some View {
        if let m = model.repo.list.value?.first(where: { $0.mergerId == id }) {
            MergerLink(data: MergerRowData(m))
        } else if let m = model.repo.details[id]?.value {
            MergerLink(data: MergerRowData(id: id, name: m.mergerName, outcome: m.outcomeInput, notified: m.effectiveNotificationDatetime, determined: m.determinationPublicationDate))
        } else {
            NavigationLink(value: Route.merger(id)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(id).font(.headline.monospaced())
                    Text(model.state.isAwaiting(id) ? "Not on the register yet" : "Loading…").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .followActions(id: id, name: id)
        }
    }
}
