import MergersKit
import SwiftUI

/// The site's dashboard: how many matters are under assessment, how long
/// decisions are taking, last week's digest, what's just been decided and
/// filed, what's coming up and what's just happened.
struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let repo = model.repo
        List {
            Section {
                Hero(stats: repo.stats.value)
                DecisionTimes(window: repo.currentStatus.value)
                if let digest = repo.digest.value { DigestCard(digest: digest) }
            }
            .listRowSeparator(.hidden)

            if let stats = repo.stats.value {
                if !stats.recentDeterminations.isEmpty {
                    Section("Recent determinations") {
                        ForEach(stats.recentDeterminations.prefix(8), id: \.mergerId) { d in
                            MergerLink(data: MergerRowData(
                                id: d.mergerId, name: d.mergerName,
                                outcome: OutcomeInput(
                                    status: Status.assessmentCompleted, determination: d.determination, hasConditions: d.hasConditions,
                                    isWaiver: d.isWaiver, stage: d.stage, appeal: nil, underAppeal: false
                                ),
                                determined: d.determinationDate
                            ))
                        }
                    }
                }
                if !stats.recentMergers.isEmpty {
                    Section("Recently notified") {
                        ForEach(stats.recentMergers.prefix(8), id: \.mergerId) { m in
                            MergerLink(data: MergerRowData(
                                id: m.mergerId, name: m.mergerName,
                                outcome: OutcomeInput(
                                    status: m.status, determination: m.acccDetermination, hasConditions: false,
                                    isWaiver: m.isWaiver, stage: nil, appeal: nil, underAppeal: false
                                ),
                                notified: m.effectiveNotificationDatetime
                            ))
                        }
                    }
                }
            } else if repo.stats.error != nil {
                Section {
                    LoadedContent(loaded: repo.stats, retry: repo.refreshDashboard) { _ in EmptyView() }
                }
            }

            let soon = Upcoming.byDay(Upcoming.soon(repo.upcoming.value ?? []))
            if !soon.isEmpty {
                ForEach(soon, id: \.day) { day in
                    Section(day.day == soon.first?.day ? "Coming up · \(Upcoming.longDayLabel(day.day))" : Upcoming.longDayLabel(day.day)) {
                        ForEach(day.events, id: \.self) { e in UpcomingRow(event: e) }
                    }
                }
            }

            let recent = RecentEventDays.of(repo.recent.value ?? [])
            if !recent.isEmpty {
                ForEach(recent, id: \.day) { day in
                    let label = Upcoming.longDayLabel(Dates.day(day.day))
                    Section(day.day == recent.first?.day ? "Recent events · \(label)" : label) {
                        ForEach(day.events, id: \.self) { e in RecentEventRow(event: e) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("mergers.fyi")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SettingsButton() }
        }
        .refreshable { await repo.refreshDashboard() }
        .task { await repo.refreshDashboard() }
    }
}

private struct Hero: View {
    @Environment(AppModel.self) private var model
    var stats: Stats?

    var body: some View {
        Button {
            model.openMergers(status: Status.underAssessment)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Australian merger tracker")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.onBrandContainer.opacity(0.8))
                // "38 under assessment" on one line; at large text sizes, the words under the number.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { count; label }
                    VStack(alignment: .leading, spacing: 0) { count; label }
                }
                .foregroundStyle(Color.onBrandContainer)
                if let stats {
                    Text("\(stats.totalMergers) notified and \(stats.totalWaivers) waivers")
                        .font(.footnote)
                        .foregroundStyle(Color.onBrandContainer.opacity(0.8))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Large and faint behind the words, as the Android hero has its outcome shape.
            .background(alignment: .trailing) {
                Image(systemName: "hourglass")
                    .font(.system(size: 96, weight: .semibold))
                    .foregroundStyle(Color.onBrandContainer.opacity(0.09))
                    .offset(x: -12)
                    .accessibilityHidden(true)
            }
            .background(Color.brandContainer, in: .rect(cornerRadius: 22))
            .clipShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        .listRowBackground(Color.clear)
        .accessibilityHint("Shows the mergers under assessment")
    }

    private var count: some View {
        Text(stats.map { "\($0.byStatus[Status.underAssessment] ?? 0)" } ?? "–")
            .font(.system(size: 52, weight: .bold, design: .rounded).monospacedDigit())
            .contentTransition(.numericText())
    }

    private var label: some View {
        Text("under assessment").font(.title3.weight(.semibold)).lineLimit(1)
    }
}

/// "Decision times · last 30 days": the site's /current-status headline.
private struct DecisionTimes: View {
    @Environment(AppModel.self) private var model
    var window: StatusWindow?

    var body: some View {
        if let window {
            VStack(alignment: .leading, spacing: 8) {
                Text("Decision times · last \(window.days) days")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                HStack(alignment: .top, spacing: 10) {
                    DurationCard(title: "Waiver", d: window.waivers)
                    DurationCard(title: "Notification – phase 1", d: window.notifications)
                }
            }
            .onTapGesture { model.browse(URL.site("/current-status")) }
            .accessibilityAddTraits(.isButton)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }
}

private struct DurationCard: View {
    var title: String
    var d: WindowDurations

    static func days(_ v: Double) -> String {
        v.rounded() == v ? "\(Int(v))" : String(format: "%.1f", v)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if let median = d.median {
                let tint: Color = (d.medianDelta ?? 0) > 0 ? .slower : (d.medianDelta ?? 0) < 0 ? .faster : .primary
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Self.days(median)).font(.title.weight(.bold).monospacedDigit()).foregroundStyle(tint)
                    Text("business days").font(.caption).foregroundStyle(.secondary)
                }
                if let delta = d.medianDelta, delta != 0 {
                    Text("\(Self.days(abs(delta))) business days \(delta > 0 ? "slower" : "faster") than usual")
                        .font(.caption2)
                        .foregroundStyle(tint)
                }
                if let p90 = d.p90 {
                    Text("90% within \(p90) business days").font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Text("No decisions").font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

private struct DigestCard: View {
    @Environment(AppModel.self) private var model
    var digest: Digest

    var body: some View {
        Button {
            model.openDigest()
        } label: {
            HStack(spacing: 12) {
                EventTile(symbol: "newspaper.fill", color: DigestColor.newMerger.color, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Catch me up" + (Digests.period(digest).map { " · \($0)" } ?? ""))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(Digests.headline(digest))
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        .listRowBackground(Color.clear)
    }
}

/// A date coming up: its kind as a tile, the merger, and what's due.
struct UpcomingRow: View {
    var event: UpcomingEvent

    var body: some View {
        let style = EventKindStyle.of(type: event.type)
        NavigationLink(value: Route.merger(event.mergerId)) {
            HStack(spacing: 12) {
                EventTile(symbol: style.symbol, color: style.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.mergerName).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Text(Upcoming.detail(event)).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .followActions(id: event.mergerId, name: event.mergerName)
    }
}

/// Something that just happened on the register.
struct RecentEventRow: View {
    var event: RecentEvent

    var body: some View {
        let type = RecentEventType.of(event.type)
        NavigationLink(value: Route.merger(event.mergerId)) {
            HStack(spacing: 12) {
                EventTile(symbol: type.symbol, color: type.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.label).font(.caption.weight(.semibold)).foregroundStyle(type.color)
                    Text(event.mergerName).font(.subheadline.weight(.semibold)).lineLimit(2)
                    if let title = event.title {
                        Text(Wording.short(title)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
        }
        .followActions(id: event.mergerId, name: event.mergerName)
    }
}
