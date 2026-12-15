import Foundation

/// A determination's reasons, cut down to what is particular to the matter.
/// A port of the site's frontend/src/components/DeterminationExplanationSection.jsx:
/// the paragraphs every determination repeats word for word (the statutory test,
/// the pointer to the guidelines, what the ACCC considered) are dropped, and the
/// PDF's layout line breaks are told apart from its real ones. Keep
/// `boilerplatePrefixes` in step with the site's list.
public enum Reasons {
    public struct Bullet: Sendable, Hashable {
        public var text: String
        public var children: [String] = []
    }

    public enum Block: Sendable, Hashable {
        case heading(String)
        case paragraph(String, number: String? = nil)
        case bullets([Bullet])
        case lettered([(letter: String, text: String)])

        public static func == (a: Block, b: Block) -> Bool {
            switch (a, b) {
            case let (.heading(x), .heading(y)): x == y
            case let (.paragraph(x, n), .paragraph(y, m)): x == y && n == m
            case let (.bullets(x), .bullets(y)): x == y
            case let (.lettered(x), .lettered(y)): x.map(\.letter) == y.map(\.letter) && x.map(\.text) == y.map(\.text)
            default: false
            }
        }

        public func hash(into h: inout Hasher) {
            switch self {
            case let .heading(t): h.combine(0); h.combine(t)
            case let .paragraph(t, n): h.combine(1); h.combine(t); h.combine(n)
            case let .bullets(b): h.combine(2); h.combine(b)
            case let .lettered(l): h.combine(3); l.forEach { h.combine($0.letter); h.combine($0.text) }
            }
        }
    }

    public static let boilerplatePrefixes = [
        "In making this notification waiver determination, the Australian Competition and Consumer Commission",
        "When making a determination in Phase 1, the Australian Competition",
        "For more information about the ACCC",
        "In conducting its competition assessment, the ACCC has considered the information and documents",
        "For the reasons given below, the ACCC has determined",
    ]

    public static func isBoilerplate(_ p: String) -> Bool { boilerplatePrefixes.contains { p.hasPrefix($0) } }

    static func isBullet(_ p: some StringProtocol) -> Bool { p.hasPrefix("•") || p.hasPrefix("▪") }

    /// "o " or "◦ " at the start: an "o" sub-bullet under the bullet above.
    static func isSubBullet(_ p: some StringProtocol) -> Bool {
        guard let first = p.first, first == "o" || first == "◦" else { return false }
        let rest = p.dropFirst()
        guard let next = rest.first, next.isWhitespace else { return false }
        return true
    }

    static func dropSubBullet(_ p: String) -> String {
        isSubBullet(p) ? String(p.dropFirst().drop(while: \.isWhitespace)) : p
    }

    static func dropBullet(_ p: String) -> String {
        isBullet(p) ? String(p.dropFirst().drop(while: \.isWhitespace)) : p
    }

    /// "a. …": a lettered item.
    static func isLettered(_ p: some StringProtocol, needSpace: Bool = true) -> Bool {
        let c = Array(p.prefix(3))
        guard c.count >= 2, c[0].isASCII, c[0].isLowercase, c[1] == "." else { return false }
        return needSpace ? (c.count == 3 && c[2].isWhitespace) : true
    }

    /// Join the PDF's line breaks back up, keeping real ones: a hyphen before
    /// the break is a split word, a bullet or lettered item after it starts a
    /// new paragraph, as does a capital after a full stop or bracket.
    public static func clean(_ text: String) -> String {
        var out = ""
        let chars = Array(text)
        for i in chars.indices {
            let c = chars[i]
            if c != "\n" { out.append(c); continue }
            let after = String(chars[(i + 1)...])
            let last = out.last
            if last == "-" {
                continue
            } else if isBullet(after) || isSubBullet(after) {
                out += "\n\n"
            } else if isLettered(after, needSpace: false) {
                out += "\n\n"
            } else if (last == "." || last == ")"), after.first?.isUppercase == true {
                out += "\n\n"
            } else {
                out += " "
            }
        }
        return out
    }

    /// The blocks to show for one event, or none when there is nothing particular to say.
    public static func forEvent(_ e: MergerEvent) -> [Block] {
        if !e.determinationStatementOfReasons.isEmpty { return fromStatement(e.determinationStatementOfReasons) }
        guard let details = explanationDetails(e) else { return [] }
        // The placeholder row that just points to the statement of reasons.
        if details.lowercased().contains("set out in section") { return [] }
        return fromInline(details)
    }

    static func explanationDetails(_ e: MergerEvent) -> String? {
        let row = e.determinationTableContent.first { row in
            guard let item = row.item else { return false }
            let n = item.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return n.hasPrefix("explanation for determination") || n.hasPrefix("reasons for determination")
        }
        guard let d = row?.details, !d.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return d
    }

    public static func fromStatement(_ blocks: [StatementBlock]) -> [Block] {
        blocks.compactMap { b in
            switch b.type {
            case "heading":
                guard let t = b.text, !t.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                return .heading(t)
            case "paragraph":
                guard let t = b.text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, !isBoilerplate(t) else { return nil }
                return .paragraph(t, number: b.number)
            case "bullet_list":
                let items: [Bullet] = b.items.enumerated().compactMap { j, item in
                    guard case let .text(t) = item else { return nil }
                    return Bullet(text: t, children: j < b.subItems.count ? b.subItems[j] : [])
                }
                return items.isEmpty ? nil : .bullets(items)
            case "lettered_list":
                let items: [(letter: String, text: String)] = b.items.compactMap { item in
                    guard case let .lettered(letter, text) = item else { return nil }
                    return ("(\(letter))", text)
                }
                return items.isEmpty ? nil : .lettered(items)
            default:
                return nil
            }
        }
    }

    public static func fromInline(_ details: String) -> [Block] {
        var paragraphs = clean(details).components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !isBoilerplate($0) }
        if let first = paragraphs.first, isBullet(first) { paragraphs[0] = dropBullet(first) }
        return group(paragraphs)
    }

    /// Runs of bullets (with "o" sub-bullets nested under them) and lettered items become lists.
    static func group(_ paragraphs: [String]) -> [Block] {
        var blocks: [Block] = []
        var i = 0
        while i < paragraphs.count {
            let p = paragraphs[i]
            if isBullet(p) || isSubBullet(p) {
                // Each item, and whether it is a sub-bullet with no bullet above it.
                var items: [(Bullet, Bool)] = []
                while i < paragraphs.count, isBullet(paragraphs[i]) || isSubBullet(paragraphs[i]) {
                    let para = paragraphs[i]
                    if isSubBullet(para), let last = items.last, !last.1 {
                        var b = last.0
                        b.children.append(dropSubBullet(para))
                        items[items.count - 1] = (b, false)
                    } else {
                        let text = dropSubBullet(dropBullet(para))
                        items.append((Bullet(text: text), isSubBullet(para) && (items.last == nil || items.last!.1)))
                    }
                    i += 1
                }
                blocks.append(.bullets(items.map(\.0)))
            } else if isLettered(p) {
                var items: [(letter: String, text: String)] = []
                while i < paragraphs.count, isLettered(paragraphs[i]) {
                    let para = paragraphs[i]
                    items.append((String(para.prefix(2)), String(para.dropFirst(2).drop(while: \.isWhitespace))))
                    i += 1
                }
                blocks.append(.lettered(items))
            } else {
                blocks.append(.paragraph(p))
                i += 1
            }
        }
        return blocks
    }
}
