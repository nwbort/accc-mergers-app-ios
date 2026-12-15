import MergersKit
import SafariServices
import SwiftUI

// MARK: - A merger as a list row

/// What a merger row shows, from whichever file the list came from.
struct MergerRowData: Identifiable, Hashable {
    var id: String
    var name: String
    var outcome: OutcomeInput
    var notified: String?
    var determined: String?
    var isRefiled = false

    init(_ m: MergerSummary) {
        id = m.mergerId
        name = m.mergerName
        outcome = m.outcomeInput
        notified = m.effectiveNotificationDatetime
        determined = m.determinationPublicationDate
        isRefiled = m.isRefiled
    }

    init(_ m: IndustryMerger) {
        self.init(m.summary)
        notified = m.notificationDate
        determined = m.determinationDate
    }

    init(id: String, name: String, outcome: OutcomeInput, notified: String? = nil, determined: String? = nil) {
        self.id = id
        self.name = name
        self.outcome = outcome
        self.notified = notified
        self.determined = determined
    }

    var label: String? { outcome.headerStatus?.label }

    var dates: String {
        var parts = [id]
        if let n = Dates.format(notified) { parts.append("\(outcome.isWaiver ? "Applied" : "Notified") \(n)") }
        if let d = Dates.format(determined) { parts.append("Determined \(d)") }
        return parts.joined(separator: " · ")
    }
}

/// The outcome's symbol in its colour: what leads each merger row.
struct StatusGlyph: View {
    var label: String?
    var size: CGFloat = 22

    var body: some View {
        let style = OutcomeStyle.of(label)
        Image(systemName: style.symbol)
            .font(.system(size: size))
            .foregroundStyle(style.color)
            .frame(width: size + 6)
            .accessibilityHidden(true)
    }
}

struct Flag: View {
    var text: String
    var color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: .capsule)
    }
}

struct MergerRow: View {
    @Environment(AppModel.self) private var model
    var data: MergerRowData

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StatusGlyph(label: data.label)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if let text = data.outcome.outcomeText {
                        Text(text)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(OutcomeStyle.of(data.label).color)
                            .lineLimit(1)
                    }
                    if data.outcome.isWaiver { Flag(text: "Waiver", color: .waiverAmber) }
                    if data.outcome.underAppeal { Flag(text: "Under appeal", color: .appealIndigo) }
                    if data.isRefiled { Flag(text: "Re-filed", color: .waiverAmber) }
                    Spacer(minLength: 0)
                    if model.isFollowing(data.id) {
                        Image(systemName: "bookmark.fill")
                            .font(.caption)
                            .foregroundStyle(Color.brand)
                            .accessibilityLabel("Following")
                    }
                }
                Text(data.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text(data.dates)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A tappable merger row with the follow swipe, menu and share.
struct MergerLink: View {
    @Environment(AppModel.self) private var model
    var data: MergerRowData

    var body: some View {
        NavigationLink(value: Route.merger(data.id)) {
            MergerRow(data: data)
        }
        .followActions(id: data.id, name: data.name)
    }
}

extension View {
    /// Swipe either way to follow or unfollow, the long-press menu, and the
    /// same as accessibility actions: the iOS take on the Android app's
    /// SwipeToFollow.
    func followActions(id: String, name: String) -> some View {
        modifier(FollowActions(id: id, name: name))
    }
}

private struct FollowActions: ViewModifier {
    @Environment(AppModel.self) private var model
    var id: String
    var name: String

    func body(content: Content) -> some View {
        let following = model.isFollowing(id)
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: true) { button(following) }
            .swipeActions(edge: .leading, allowsFullSwipe: true) { button(following) }
            .contextMenu {
                button(following)
                ShareLink(item: URL(string: mergerPageURL(id))!, subject: Text(name), message: Text(name)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                Button {
                    model.browse(mergerPageURL(id))
                } label: {
                    Label("Open on mergers.fyi", systemImage: "safari")
                }
            }
            .sensoryFeedback(.selection, trigger: following)
    }

    @ViewBuilder
    private func button(_ following: Bool) -> some View {
        Button {
            model.toggleFollow(id)
        } label: {
            Label(following ? "Unfollow" : "Follow", systemImage: following ? "bookmark.slash" : "bookmark")
        }
        .tint(following ? .gray : .brand)
    }
}

// MARK: - Loading and errors

/// A file loading: the spinner the first time, the error if it failed with nothing kept.
struct LoadedContent<T, Content: View>: View {
    var loaded: Loaded<T>
    var retry: () async -> Void
    @ViewBuilder var content: (T) -> Content

    var body: some View {
        if let value = loaded.value {
            content(value)
        } else if let error = loaded.error {
            ContentUnavailableView {
                Label("Couldn’t load this", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await retry() } }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, minHeight: 200)
        }
    }
}

// MARK: - Tiles and headings

/// The coloured square an event or date leads with.
struct EventTile: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: .rect(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }
}

/// A statistic: big number, small label.
struct StatCard: View {
    var value: String
    var label: String
    var tint: Color = .brand

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.fill.quaternary, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The in-app browser

/// Documents and site pages open in Safari's sheet; mergers.fyi links the app
/// has a screen for go to that screen instead.
struct SafariView: UIViewControllerRepresentable {
    var url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(Color.brand)
        return vc
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

struct IdentifiedURL: Identifiable {
    var url: URL
    var id: String { url.absoluteString }
}

extension URL {
    static func site(_ path: String) -> URL { URL(string: "\(MergersKit.site)\(path)")! }
}

/// Lays its children out in rows, wrapping onto the next when one is full
/// (a breadcrumb, a row of chips), rather than scrolling them off sideways.
struct Flow: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                let fitted = CGSize(width: min(size.width, bounds.width), height: size.height)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - fitted.height) / 2), proposal: ProposedViewSize(fitted))
                x += fitted.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let w = min(size.width, width)
            if !row.items.isEmpty && row.width + spacing + w > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.items.isEmpty ? 0 : spacing) + w
            row.height = max(row.height, size.height)
            row.items.append(i)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
