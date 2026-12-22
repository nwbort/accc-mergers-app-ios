import MergersKit
import SwiftUI

/// "Catch me up": the site's weekly digest, section by section.
struct DigestView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let loaded = model.repo.digest
        ScrollViewReader { proxy in
            List {
                if let d = loaded.value {
                    content(d, proxy: proxy)
                } else {
                    LoadedContent(loaded: loaded, retry: model.repo.refreshDigest) { _ in EmptyView() }
                }
            }
            .onChange(of: loaded.value != nil, initial: true) { scroll(proxy) }
        }
        .navigationTitle("Catch me up")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: URL(string: digestPageURL)!) { Label("Share", systemImage: "square.and.arrow.up") }
                    Button { model.browse(digestPageURL) } label: { Label("Open on mergers.fyi", systemImage: "safari") }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .refreshable { await model.repo.refreshDigest() }
        .userActivity(SystemContext.viewDigestActivity) { activity in
            SystemContext.configureDigest(activity, digest: model.repo.digest.value)
        }
        .task {
            await model.repo.refreshDigest()
            SystemContext.donateWeeklyDigest()
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let id = model.digestSection, model.repo.digest.value != nil else { return }
        model.digestSection = nil
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation { proxy.scrollTo(id, anchor: .top) }
        }
    }

    @ViewBuilder
    private func content(_ d: Digest, proxy: ScrollViewProxy) -> some View {
        let sections = Digests.sections(d)
        Section {
            VStack(alignment: .leading, spacing: 6) {
                if let period = Digests.period(d) {
                    Text(period).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Digests.moved(d))").font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())
                    Text("filings and decisions").font(.title3.weight(.semibold))
                }
                Text(Digests.headline(d)).font(.callout).foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))

            if model.signupShown { EmailSignup() }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sections, id: \.section) { s in
                        Button {
                            withAnimation { proxy.scrollTo(s.section.rawValue, anchor: .top) }
                        } label: {
                            HStack(spacing: 6) {
                                Text("\(s.mergers.count)").font(.subheadline.weight(.bold).monospacedDigit())
                                Text(s.section.chip).font(.subheadline)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(s.section.color.color)
                            .background(s.section.color.color.opacity(0.12), in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        }

        ForEach(sections, id: \.section) { s in
            ForEach(Array(Digests.groups(s.section, s.mergers).enumerated()), id: \.offset) { i, group in
                Section {
                    ForEach(Array(group.rows.enumerated()), id: \.element.id) { j, row in
                        DigestRowView(row: row, color: s.section.color.color)
                            .id(i == 0 && j == 0 ? s.section.rawValue : "\(s.section.rawValue)-\(i)-\(row.id)")
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        if i == 0 {
                            Text(s.section.title)
                                .font(.headline)
                                .foregroundStyle(s.section.color.color)
                                .textCase(nil)
                        }
                        if let label = group.label { Text(label).textCase(nil) }
                    }
                }
            }
        }
    }
}

private struct DigestRowView: View {
    @Environment(AppModel.self) private var model
    var row: DigestRow
    var color: Color

    var body: some View {
        NavigationLink(value: Route.merger(row.merger.mergerId)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.merger.mergerName).font(.subheadline.weight(.semibold))
                Text(([row.merger.mergerId] + row.facts).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                if let outcome = row.outcome {
                    Text(outcome).font(.caption.weight(.semibold)).foregroundStyle(color)
                }
                if let note = row.outcomeNote { Text(note).font(.caption).foregroundStyle(.secondary) }
                if let summary = row.summary {
                    Text(markdown(summary)).font(.footnote).lineLimit(3).foregroundStyle(.secondary)
                }
                if let doc = row.document {
                    Button("Determination", systemImage: "doc.richtext") { model.browse(doc) }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }
            }
            .padding(.vertical, 2)
        }
        .followActions(id: row.merger.mergerId, name: row.merger.mergerName)
    }
}

/// The weekly email, signed up for from the app: a link to confirm is emailed
/// (double opt-in), since the app can't show the website's Turnstile check.
private struct EmailSignup: View {
    @Environment(AppModel.self) private var model
    @State private var email = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Get this every Monday morning").font(.headline)
                    Text("The week’s filings and decisions by email.").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.dismissDigestSignup()
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Not now")
            }
            switch model.signup {
            case let .sent(address, message):
                Label("Check your inbox", systemImage: "envelope.badge").font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
                Text(message).font(.footnote)
                Button("Use another address") { model.resetDigestSignup(); email = "" }.font(.footnote)
                    .accessibilityHint("Sent to \(address)")
            default:
                HStack {
                    TextField("Email address", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.send)
                        .focused($focused)
                        .onSubmit { model.subscribeToDigest(email) }
                        .textFieldStyle(.roundedBorder)
                    Button {
                        model.subscribeToDigest(email)
                    } label: {
                        if model.signup == .sending { ProgressView() } else { Text("Sign up") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.signup == .sending)
                }
                if case let .failed(message) = model.signup {
                    Text(message).font(.footnote).foregroundStyle(.red)
                }
                Text("We collect your email address only to send the weekly digest, and we’ll email a link to confirm. [Privacy policy](https://mergers.fyi/privacy)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            if model.signupFocus {
                model.signupFocus = false
                focused = true
            }
        }
    }
}
