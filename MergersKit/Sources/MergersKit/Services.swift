import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The push topics, shared with the site's scripts/push/fcm.py, its browser
/// notifications (frontend/src/push/topics.js) and the Android app: change
/// all or none. A message on one carries no news, only "check now".
public enum PushTopics {
    /// Anything at all: sent instead of the rest when a deploy changes too much to list.
    public static let all = "all"
    /// New merger ids, or a change to which matters are in phase 2.
    public static let list = "list"

    public static func merger(_ id: String) -> String { "merger-\(id)" }

    /// The topic of industries/{stem}.json, which every code under that division shares.
    public static func industry(_ code: String) -> String { "industry-\(IndustryDivisions.stem(code))" }

    /// The topics a phone in `state` should be subscribed to. A followed id
    /// not yet on the register needs nothing extra: the site messages its
    /// merger topic when its file first appears.
    public static func topics(_ state: TrackingState) -> Set<String> {
        let wantsList = state.autoTrackPhase2 || state.notifyNewFilings
        if state.followsNothing && !wantsList { return [] }
        var out: Set<String> = [all]
        if wantsList { out.insert(list) }
        for id in state.tracked { out.insert(merger(id)) }
        for ind in state.industries { out.insert(industry(ind.code)) }
        return out
    }
}

/// What came of asking for the weekly digest by email.
public enum SignupResult: Sendable, Hashable {
    /// A link to confirm is on its way.
    case sent(String)
    /// It didn't go: the worker's reason, or that it couldn't be reached.
    case failed(String)
}

/// Signs an address up for the weekly digest email.
public protocol DigestSignup: Sendable {
    func subscribe(_ email: String) async -> SignupResult
}

/// The site's signup worker (accc-mergers: workers/mergers-digest-signup), on
/// the apps' own route. The website's route wants a Turnstile token, which
/// only a browser can get; this one emails the address a link to confirm
/// instead (double opt-in), and adds it to the list only once that's pressed.
public struct HTTPDigestSignup: DigestSignup {
    public var url = URL(string: "https://signup.mergers.fyi/app-signup")!

    public init() {}

    struct Reply: Decodable {
        var success: Bool?
        var message: String?
        var error: String?
    }

    public static let emailPattern = #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#

    public static func isValid(_ email: String) -> Bool {
        email.range(of: emailPattern, options: .regularExpression) != nil
    }

    public func subscribe(_ email: String) async -> SignupResult {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("mergers.fyi-ios", forHTTPHeaderField: "User-Agent")
        request.httpBody = try? JSONEncoder().encode(["email": email])
        do {
            let (data, response) = try await HTTPDataSource.load(request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let reply = try? JSONDecoder().decode(Reply.self, from: data)
            if (200..<300).contains(code), reply?.success == true {
                return .sent(reply?.message ?? "Check your inbox: we’ve sent a link to confirm.")
            }
            return .failed(reply?.error ?? "Couldn’t sign you up just now. Please try again.")
        } catch {
            return .failed("Couldn’t reach mergers.fyi. Check your connection and try again.")
        }
    }
}

/// Whether the digest leads with its email signup. Dismissed, it stays away
/// for 60 days; once an address has been sent, for good.
public struct SignupPrompt {
    public static let quiet: TimeInterval = 60 * 24 * 60 * 60
    static let dismissedAt = "digestSignup.dismissedAt"
    static let signedUpKey = "digestSignup.signedUp"

    let defaults: UserDefaults
    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func shows(now: Date = Dates.now()) -> Bool {
        if defaults.bool(forKey: Self.signedUpKey) { return false }
        guard let at = defaults.object(forKey: Self.dismissedAt) as? Double else { return true }
        return now.timeIntervalSince1970 - at >= Self.quiet
    }

    public func dismiss(now: Date = Dates.now()) { defaults.set(now.timeIntervalSince1970, forKey: Self.dismissedAt) }

    public func signedUp() { defaults.set(true, forKey: Self.signedUpKey) }
}
