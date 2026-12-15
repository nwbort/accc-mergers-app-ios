import Foundation

/// Where the site lives. Documents and pages are linked relative to it.
public let site = "https://mergers.fyi"

/// The site's own page for a merger, for sharing and opening in a browser.
public func mergerPageURL(_ id: String) -> String { "\(site)/mergers/\(id)" }
public func industryPageURL(_ code: String) -> String { "\(site)/industries/\(code)" }
public func partyPageURL(_ id: String) -> String { "\(site)/parties/\(id)" }
public let digestPageURL = "\(site)/digest"

/// A document link: the site's mirror (url_gh, a path on mergers.fyi, which
/// outlives the ACCC moving its files) when there is one, else the source.
/// `?raw=1` asks for the file itself rather than the site's viewer page, so
/// Safari shows the PDF with its own viewer.
public func documentURL(urlGh: String?, url: String?) -> String? {
    if let urlGh, !urlGh.trimmingCharacters(in: .whitespaces).isEmpty {
        // The mirror's paths carry raw spaces and the like; encode each segment.
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let path = urlGh.split(separator: "/", omittingEmptySubsequences: false)
            .map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? String($0) }
            .joined(separator: "/")
        return "\(site)\(path)?raw=1"
    }
    if let url, !url.trimmingCharacters(in: .whitespaces).isEmpty { return url }
    return nil
}

/// A mergers.fyi page the app has a screen for. Anything `from` doesn't
/// recognise goes to the browser. Also reads the app's own scheme
/// (mergersfyi://mergers/MN-01016), which notifications and widgets use.
public enum SiteLink: Sendable, Hashable {
    case merger(String)
    case industry(String)
    case party(String)
    case industries
    case mergers
    case dashboard
    case following
    case search
    case settings
    /// The weekly digest, scrolled to `section` (its anchor, as the weekly email links them) if one is named.
    case digest(section: String?)

    public static let scheme = "mergersfyi"

    /// The page `url` names, or nil for one the app can't show: another
    /// site, a document (/mergers/MN-01016/notice.pdf), or a page with no
    /// screen here (/phase-2, /parties, /quarterly …).
    public static func from(_ url: URL) -> SiteLink? {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false), let scheme = comps.scheme?.lowercased() else { return nil }
        var path: String
        if scheme == Self.scheme {
            // mergersfyi://mergers/MN-01016: the host is the first segment.
            path = "/" + (comps.host ?? "") + comps.path
            switch path.trimmingSuffix("/") {
            case "/dashboard": return .dashboard
            case "/following": return .following
            case "/search": return .search
            case "/settings": return .settings
            default: break
            }
        } else if scheme == "https" || scheme == "http" {
            guard let host = comps.host?.lowercased(), host == "mergers.fyi" || host == "www.mergers.fyi" else { return nil }
            path = comps.path.isEmpty ? "/" : comps.path
        } else {
            return nil
        }
        let segments = path.split(separator: "/").map(String.init)
        if segments.isEmpty { return .dashboard }
        switch segments[0] {
        case "mergers":
            if segments.count == 1 { return .mergers }
            guard segments.count <= 3, isMergerId(segments[1]), segments.count < 3 || isSlug(segments[2]) else { return nil }
            return .merger(segments[1].uppercased())
        case "industries":
            if segments.count == 1 { return .industries }
            guard segments.count <= 3, isIndustryCode(segments[1]), segments.count < 3 || isSlug(segments[2]) else { return nil }
            return .industry(segments[1].uppercased())
        case "parties":
            guard segments.count == 2 || segments.count == 3, isPartyId(segments[1]), segments.count < 3 || isSlug(segments[2]) else { return nil }
            return .party(segments[1].lowercased())
        case "digest":
            guard segments.count == 1 else { return nil }
            let fragment = comps.fragment.flatMap { $0.isEmpty ? nil : $0 }
            return .digest(section: fragment)
        default:
            return nil
        }
    }

    public static func from(_ string: String) -> SiteLink? { URL(string: string).flatMap(from) }

    /// The app's own link for this screen, for notifications and widgets.
    public var appURL: URL {
        let path: String
        switch self {
        case let .merger(id): path = "mergers/\(id)"
        case let .industry(code): path = "industries/\(code)"
        case let .party(id): path = "parties/\(id)"
        case .industries: path = "industries"
        case .mergers: path = "mergers"
        case .dashboard: path = ""
        case .following: path = "following"
        case .search: path = "search"
        case .settings: path = "settings"
        case let .digest(section): path = "digest" + (section.map { "#\($0)" } ?? "")
        }
        return URL(string: "\(Self.scheme)://\(path)")!
    }

    /// Two letters, a hyphen and digits.
    static func isMergerId(_ s: String) -> Bool {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        return parts.count == 2 && parts[0].count == 2 && parts[0].allSatisfy { $0.isASCII && $0.isLetter }
            && !parts[1].isEmpty && parts[1].allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// A division letter, or a 2 to 4 digit subdivision, group or class.
    static func isIndustryCode(_ s: String) -> Bool {
        (s.count == 1 && s.allSatisfy { $0.isASCII && $0.isLetter })
            || ((2...4).contains(s.count) && s.allSatisfy { $0.isASCII && $0.isNumber })
    }

    /// The site's party ids: letters, digits and hyphens.
    static func isPartyId(_ s: String) -> Bool {
        (1...120).contains(s.count) && s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    /// A page's slug after its id: lower-case letters, digits and hyphens.
    static func isSlug(_ s: String) -> Bool {
        s.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }
    }
}

extension String {
    func trimmingSuffix(_ suffix: Character) -> String {
        var s = self
        while s.count > 1, s.last == suffix { s.removeLast() }
        return s
    }
}
