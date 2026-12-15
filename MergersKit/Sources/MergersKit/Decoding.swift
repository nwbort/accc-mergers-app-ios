import Foundation

/// The site's JSON is read leniently, as the Android app's `MergersJson`
/// does: a missing key, a null, or a value of the wrong type falls back to
/// the field's default, and keys the app doesn't know are ignored. A new
/// field on the site, or one dropped, never breaks the app.
extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }

    func value<T: Decodable>(_ key: Key) -> T? {
        (try? decodeIfPresent(T.self, forKey: key)) ?? nil
    }

    /// A list where one bad entry is dropped rather than losing the lot.
    func list<T: Decodable>(_ key: Key) -> [T] {
        guard let items = try? decodeIfPresent([Lenient<T>].self, forKey: key) else { return [] }
        return items.compactMap(\.value)
    }
}

/// One element of a list, or nil if it couldn't be read.
struct Lenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

public enum MergersJSON {
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}

extension Lenient: Sendable where T: Sendable {}
