import Foundation

// MARK: - parties/shard-{nn}.json

/// One of the 256 files the site packs its party records into, keyed by party
/// id. See the site's CLAUDE.md, "Parties are sharded".
public struct PartyShardFile: Sendable, Hashable, Decodable {
    public var shard: Int?
    public var shardCount: Int?
    public var parties: [String: PartyRecord] = [:]

    enum CodingKeys: String, CodingKey {
        case shard, parties
        case shardCount = "shard_count"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shard = c.value(.shard)
        shardCount = c.value(.shardCount)
        parties = (c.value(.parties, [:]) as [String: Lenient<PartyRecord>]).compactMapValues(\.value)
    }
}

/// A party (one company, or a canonical group of them) and every merger it's named in.
public struct PartyRecord: Sendable, Hashable, Decodable {
    public var id: String = ""
    public var canonicalName: String = ""
    public var members: [PartyMember] = []
    public var mergers = PartyMergers()
    public var mergerCount: Int = 0
    public var phase1Count: Int = 0
    public var phase2Count: Int = 0
    public var waiverCount: Int = 0
    public var activeCount: Int = 0

    enum CodingKeys: String, CodingKey {
        case id, members, mergers
        case canonicalName = "canonical_name"
        case mergerCount = "merger_count"
        case phase1Count = "phase_1_count"
        case phase2Count = "phase_2_count"
        case waiverCount = "waiver_count"
        case activeCount = "active_count"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, "")
        canonicalName = c.value(.canonicalName, "")
        members = c.list(.members)
        mergers = c.value(.mergers, PartyMergers())
        mergerCount = c.value(.mergerCount, 0)
        phase1Count = c.value(.phase1Count, 0)
        phase2Count = c.value(.phase2Count, 0)
        waiverCount = c.value(.waiverCount, 0)
        activeCount = c.value(.activeCount, 0)
    }

    /// The other names it's filed under, once each and not the party's own:
    /// the record keeps one member per (name, identifier) pair seen on a filing,
    /// so the same company recurs in capitals and with each of its numbers.
    public var otherNames: [String] {
        let own = canonicalName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var seen: Set<String> = []
        return members.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.lowercased() != own && seen.insert($0.lowercased()).inserted }
    }
}

public struct PartyMember: Sendable, Hashable, Decodable {
    public var name: String = ""
    public var identifier: String?
    public var identifierType: String?

    enum CodingKeys: String, CodingKey {
        case name, identifier
        case identifierType = "identifier_type"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.value(.name, "")
        identifier = c.value(.identifier)
        identifierType = c.value(.identifierType)
    }
}

/// The party's mergers by the part it played, in the site's order.
public struct PartyMergers: Sendable, Hashable, Decodable {
    public var acquirer: [IndustryMerger] = []
    public var target: [IndustryMerger] = []
    public var other: [IndustryMerger] = []

    public init() {}

    enum CodingKeys: String, CodingKey { case acquirer, target, other }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        acquirer = c.list(.acquirer)
        target = c.list(.target)
        other = c.list(.other)
    }

    /// Each role with its heading, as the site's PartyDetail, leaving out the empty ones.
    public var byRole: [(label: String, mergers: [IndustryMerger])] {
        [("As acquirer", acquirer), ("As target", target), ("As other party", other)].filter { !$0.1.isEmpty }
    }
}

/// Which file under parties/ holds a party. A port of the site's
/// utils/shard.js (and scripts/shard.py, which writes the files): FNV-1a over
/// the id's UTF-8 bytes, modulo 256. If this disagrees, the app asks for the
/// wrong file and the party isn't found. The tests check it against the
/// site's golden fixture.
public enum PartyShards {
    public static let count = 256

    public static func shard(_ id: String) -> Int {
        var h: UInt32 = 0x811C_9DC5
        for b in id.utf8 {
            h ^= UInt32(b)
            h = h &* 0x0100_0193
        }
        return Int(h % UInt32(count))
    }

    public static func path(_ id: String) -> String {
        "parties/shard-\(String(format: "%02x", shard(id))).json"
    }
}
