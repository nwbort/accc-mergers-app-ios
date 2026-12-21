import MergersKit
import SwiftUI

/// Self-contained SwiftUI views rendered by Siri and Shortcuts for App Intent results.
/// Value-driven (no `@Environment(AppModel.self)`), because system snippets render
/// outside the app's view hierarchy.

struct MergerStatusSnippetView: View {
    var snapshot: MergerSnapshot
    var nextEvent: String?
    var descriptionExcerpt: String?

    var body: some View {
        let style = OutcomeStyle.of(snapshot.headerLabel)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: snapshot.underAppeal ? "building.columns.fill" : style.symbol)
                    .font(.headline)
                    .foregroundStyle(snapshot.underAppeal ? Color.appealIndigo : style.color)
                Text(snapshot.status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(snapshot.underAppeal ? Color.appealIndigo : style.color)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if snapshot.isFollowing {
                    Label("Following", systemImage: "bookmark.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.brand)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(snapshot.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            if !snapshot.acquirers.isEmpty || !snapshot.targets.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    if !snapshot.acquirers.isEmpty {
                        Text("Acquirer: \(snapshot.acquirers.prefix(2).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if !snapshot.targets.isEmpty {
                        Text("Target: \(snapshot.targets.prefix(2).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            HStack(spacing: 12) {
                if let notified = snapshot.notifiedFormatted {
                    dateChip(title: snapshot.isWaiver ? "Applied" : "Notified", value: notified)
                }
                if let determined = snapshot.determinedFormatted {
                    dateChip(title: "Determined", value: determined)
                } else if let due = snapshot.dueFormatted {
                    dateChip(title: "Due", value: due)
                }
            }

            if let nextEvent {
                Label(nextEvent, systemImage: "calendar")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.brand)
                    .lineLimit(2)
            } else if let descriptionExcerpt {
                Text(descriptionExcerpt)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    private func dateChip(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption.weight(.semibold))
        }
    }
}

struct UpcomingDeadlinesSnippetView: View {
    var events: [UpcomingEvent]
    var followedOnly: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Coming up").font(.headline).foregroundStyle(Color.brand)
                if followedOnly {
                    Text("· Following").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(events.count)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.secondary)
            }
            if events.isEmpty {
                Text(followedOnly ? "Nothing coming up for mergers you follow." : "Nothing coming up.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Upcoming.byDay(Array(events.prefix(6))), id: \.day) { group in
                    Text(Upcoming.dayLabel(group.day))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    ForEach(group.events, id: \.self) { e in
                        let style = EventKindStyle.of(type: e.type)
                        HStack(spacing: 8) {
                            Image(systemName: style.symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(style.color)
                                .frame(width: 24, height: 24)
                                .background(style.color.opacity(0.14), in: .rect(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.mergerName).font(.caption.weight(.semibold)).lineLimit(1)
                                Text(Upcoming.detail(e)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

struct DigestSnippetView: View {
    var digest: Digest

    var body: some View {
        let sections = Digests.sections(digest)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "newspaper.fill")
                    .foregroundStyle(DigestColor.newMerger.color)
                Text("Catch me up" + (Digests.period(digest).map { " · \($0)" } ?? ""))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Digests.moved(digest))")
                    .font(.title.weight(.bold).monospacedDigit())
                Text("filings and decisions")
                    .font(.subheadline.weight(.semibold))
            }
            Text(Digests.headline(digest))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !sections.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(sections.prefix(5), id: \.section) { entry in
                        HStack {
                            Circle().fill(entry.section.color.color).frame(width: 7, height: 7)
                            Text(entry.section.chip).font(.caption)
                            Spacer()
                            Text("\(entry.mergers.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(entry.section.color.color)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

struct RegisterStatsSnippetView: View {
    var stats: Stats
    var window: StatusWindow?

    var body: some View {
        let active = stats.byStatus[Status.underAssessment] ?? 0
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ACCC merger register")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.onBrandContainer.opacity(0.8))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(active)")
                        .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                    Text("under assessment")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Color.onBrandContainer)
                Text("\(stats.totalMergers) notified · \(stats.totalWaivers) waivers")
                    .font(.caption)
                    .foregroundStyle(Color.onBrandContainer.opacity(0.8))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.brandContainer, in: .rect(cornerRadius: 14))

            if let window {
                HStack(spacing: 8) {
                    durationTile(title: "Waiver (\(window.days)d)", d: window.waivers)
                    durationTile(title: "Phase 1 (\(window.days)d)", d: window.notifications)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    private func durationTile(title: String, d: WindowDurations) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            if let median = d.median {
                let tint: Color = (d.medianDelta ?? 0) > 0 ? .slower : (d.medianDelta ?? 0) < 0 ? .faster : .primary
                Text("\(Briefs.businessDays(median)) business days")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
                if let p90 = d.p90 {
                    Text("90% within \(p90)d").font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Text("No decisions").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.fill.quaternary, in: .rect(cornerRadius: 10))
    }
}

struct RecentActivitySnippetView: View {
    var events: [RecentEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent register activity")
                .font(.headline)
                .foregroundStyle(Color.brand)
            if events.isEmpty {
                Text("No notable events in the last two weeks.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(events.prefix(5)), id: \.self) { e in
                    let type = RecentEventType.of(e.type)
                    HStack(spacing: 8) {
                        Image(systemName: type.symbol)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(type.color)
                            .frame(width: 24, height: 24)
                            .background(type.color.opacity(0.14), in: .rect(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.mergerName).font(.caption.weight(.semibold)).lineLimit(1)
                            HStack(spacing: 4) {
                                Text(type.label).foregroundStyle(type.color)
                                if let d = Dates.format(e.date, compact: true) {
                                    Text("· \(d)").foregroundStyle(.secondary)
                                }
                            }
                            .font(.caption2)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

struct FollowedUpdatesSnippetView: View {
    var unread: [TrackedEvent]
    var upcoming: [TrackedEvent]
    var trackedCount: Int
    var industryCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Following", systemImage: "bookmark.fill")
                    .font(.headline)
                    .foregroundStyle(Color.brand)
                Spacer()
                Text("\(trackedCount) mergers" + (industryCount > 0 ? " · \(industryCount) industries" : ""))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if unread.isEmpty {
                Text(trackedCount == 0 && industryCount == 0
                    ? "You aren’t following any mergers or industries yet."
                    : "All caught up — no new updates.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(unread.prefix(5)) { e in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(Color.brand).frame(width: 7, height: 7).padding(.top, 5)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.mergerName).font(.caption.weight(.semibold)).lineLimit(1)
                            Text(Wording.short(e)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if let d = Dates.format(e.date, compact: true) {
                            Text(d).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let next = upcoming.first {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "calendar").font(.caption).foregroundStyle(Color.brand)
                    Text("Next: \(next.mergerName) — \(Wording.line(next))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}

struct FollowedListSnippetView: View {
    var mergers: [MergerSnapshot]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Followed mergers", systemImage: "bookmark.fill")
                    .font(.headline)
                    .foregroundStyle(Color.brand)
                Spacer()
                Text("\(mergers.count)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.secondary)
            }
            if mergers.isEmpty {
                Text("You aren’t following any mergers yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(mergers.prefix(6), id: \.id) { m in
                    let style = OutcomeStyle.of(m.headerLabel)
                    HStack(spacing: 8) {
                        Image(systemName: m.symbolName)
                            .font(.subheadline)
                            .foregroundStyle(m.underAppeal ? Color.appealIndigo : style.color)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.name).font(.caption.weight(.semibold)).lineLimit(1)
                            Text("\(m.id) · \(m.status)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}
