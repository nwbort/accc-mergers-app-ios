import AppIntents
import MergersKit
import SwiftUI
import WidgetKit

@main
struct MergersWidgetBundle: WidgetBundle {
    var body: some Widget {
        UpcomingWidget()
        SearchWidget()
    }
}

// MARK: - Coming up

/// The kinds of date a Coming up widget can leave out.
enum DateKind: String, AppEnum {
    case determination, consultation, concerns, publicBenefit, hearing

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kind of date"
    static let caseDisplayRepresentations: [DateKind: DisplayRepresentation] = [
        .determination: "Determinations due",
        .consultation: "Consultation responses due",
        .concerns: "Notices of competition concerns",
        .publicBenefit: "Public benefit assessments",
        .hearing: "Tribunal and court hearings",
    ]

    var kind: EventKind { EventKind(rawValue: rawValue) ?? .other }
}

struct UpcomingIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Coming up"
    static let description = IntentDescription("Dates coming up on the ACCC's merger register.")

    @Parameter(title: "Only mergers I follow", default: false)
    var followedOnly: Bool

    @Parameter(title: "Leave out", default: [])
    var hidden: [DateKind]

    var config: UpcomingConfig {
        UpcomingConfig(followedOnly: followedOnly, hidden: Set(hidden.map(\.kind)))
    }
}

struct UpcomingEntry: TimelineEntry {
    var date: Date
    var events: [UpcomingEvent]
    var loaded: Bool
    var config: UpcomingConfig
    var followed: Set<String>
}

struct UpcomingProvider: AppIntentTimelineProvider {
    static let path = "upcoming-events.json"

    func placeholder(in context: Context) -> UpcomingEntry {
        UpcomingEntry(date: .now, events: [], loaded: false, config: UpcomingConfig(), followed: [])
    }

    func snapshot(for configuration: UpcomingIntent, in context: Context) async -> UpcomingEntry {
        await entry(configuration, context, network: !context.isPreview)
    }

    func timeline(for configuration: UpcomingIntent, in context: Context) async -> Timeline<UpcomingEntry> {
        let e = await entry(configuration, context, network: true)
        // Hourly: the app also asks for a redraw whenever its copy or the follow list changes.
        return Timeline(entries: [e], policy: .after(Date(timeIntervalSinceNow: 3600)))
    }

    private func entry(_ configuration: UpcomingIntent, _ context: Context, network: Bool) async -> UpcomingEntry {
        let source = SharedContainer.dataSource()
        let data: Data? = if network { try? await source.fetch(Self.path) } else { await source.cached(Self.path) }
        let all = data.flatMap { try? MergersJSON.decode(UpcomingEvents.self, from: $0).events }
        let followed = SharedContainer.trackingState().trackedSet
        let limit = switch context.family {
        case .systemSmall: 2
        case .systemMedium: 3
        case .systemExtraLarge: 12
        default: 8
        }
        return UpcomingEntry(
            date: .now,
            events: Upcoming.events(all ?? [], config: configuration.config, followed: followed, limit: limit),
            loaded: all != nil, config: configuration.config, followed: followed
        )
    }
}

struct UpcomingWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "upcoming", intent: UpcomingIntent.self, provider: UpcomingProvider()) { entry in
            UpcomingWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(light: 0xF7F9F8, dark: 0x101613) }
        }
        .configurationDisplayName("Coming up")
        .description("Determinations, consultations and hearings due on the merger register.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct UpcomingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: UpcomingEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("Coming up").font(.headline).foregroundStyle(Color.brand)
                if let summary = entry.config.summary, family != .systemSmall {
                    Text("· \(summary)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if entry.events.isEmpty {
                Spacer(minLength: 0)
                Text(Upcoming.emptyText(loaded: entry.loaded, config: entry.config, followed: entry.followed))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(Upcoming.byDay(entry.events), id: \.day) { day in
                    Text(Upcoming.dayLabel(day.day))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    ForEach(day.events, id: \.self) { e in
                        Link(destination: SiteLink.merger(e.mergerId).appURL) { row(e) }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(entry.events.first.map { SiteLink.merger($0.mergerId).appURL } ?? SiteLink.dashboard.appURL)
    }

    private func row(_ e: UpcomingEvent) -> some View {
        let style = EventKindStyle.of(type: e.type)
        return HStack(spacing: 8) {
            Image(systemName: style.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(style.color)
                .frame(width: 24, height: 24)
                .background(style.color.opacity(0.14), in: .rect(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 0) {
                Text(e.mergerName).font(.caption.weight(.semibold)).lineLimit(1)
                if family != .systemSmall {
                    Text(Upcoming.detail(e)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Search

struct SearchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "search", provider: SearchProvider()) { _ in
            SearchWidgetView()
                .containerBackground(for: .widget) { Color(light: 0xD4E8DC, dark: 0x335145) }
        }
        .configurationDisplayName("Search mergers")
        .description("Straight to search: mergers, parties and industries.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct SearchEntry: TimelineEntry { var date: Date }

struct SearchProvider: TimelineProvider {
    func placeholder(in context: Context) -> SearchEntry { SearchEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (SearchEntry) -> Void) { completion(SearchEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SearchEntry>) -> Void) {
        completion(Timeline(entries: [SearchEntry(date: .now)], policy: .never))
    }
}

struct SearchWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "magnifyingglass").font(.title2.weight(.semibold))
                }
            } else {
                VStack(alignment: .leading) {
                    Image(systemName: "magnifyingglass")
                        .font(.title.weight(.semibold))
                    Spacer()
                    Text("Search mergers").font(.headline)
                    Text("mergers.fyi").font(.caption).opacity(0.7)
                }
                .foregroundStyle(Color.onBrandContainer)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(SiteLink.search.appURL)
        .accessibilityLabel("Search mergers")
    }
}
