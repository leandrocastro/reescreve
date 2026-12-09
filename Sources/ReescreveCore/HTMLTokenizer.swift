/// An opening tag and where it is in the document.
struct HTMLTag {
    /// Elements that never have content nor a closing tag.
    private static let voidNames: Set = [
        "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr",
    ]

    /// In lowercase.
    let name: String
    /// The names in lowercase, the values with the entities decoded.
    let attributes: [String: String]
    let range: Range<String.Index>

    var isVoid: Bool { Self.voidNames.contains(name) }
}

enum HTMLToken {
    /// With the entities decoded.
    case text(String)
    case open(HTMLTag)
    case close(name: String, range: Range<String.Index>)
}

/// Reads the HTML that browsers and editors put on the clipboard, one tag or
/// run of text at a time. It is no parser: what is told apart is only what
/// separating the text from the tags takes.
struct HTMLTokenizer {
    let html: String
    /// Where the next token starts.
    private(set) var position: String.Index

    init(_ html: String) {
        self.html = html
        position = html.startIndex
    }

    mutating func next() -> HTMLToken? {
        while position < html.endIndex {
            let rest = html[position...]
            if rest.hasPrefix("<!--") {
                skip(past: "-->")
            } else if let tag = tag() {
                return tag
            } else if rest.hasPrefix("<!") || rest.hasPrefix("<?") {
                skip(past: ">")
            } else {
                // A "<" that opens no tag is text like any other.
                let end = html[html.index(after: position)...].firstIndex(of: "<") ?? html.endIndex
                defer { position = end }
                return .text(Self.decoded(html[position..<end]))
            }
        }
        return nil
    }

    /// Jumps to the end of the element this tag opens and returns where its
    /// content is. An element that is never closed goes on to the end.
    mutating func skipContent(of tag: HTMLTag) -> Range<String.Index> {
        guard !tag.isVoid else { return tag.range.upperBound..<tag.range.upperBound }
        var depth = 1
        while let token = next() {
            switch token {
            case let .open(inner) where inner.name == tag.name:
                depth += 1
            case let .close(name, range) where name == tag.name:
                depth -= 1
                if depth == 0 { return tag.range.upperBound..<range.lowerBound }
            default:
                break
            }
        }
        return tag.range.upperBound..<html.endIndex
    }

    private mutating func skip(past marker: String) {
        position = html[position...].firstRange(of: marker)?.upperBound ?? html.endIndex
    }

    /// The tag at the current position, when there is one.
    private mutating func tag() -> HTMLToken? {
        var scanner = TagScanner(html: html, index: position)
        guard scanner.take("<") else { return nil }
        let isClosing = scanner.take("/")
        let name = scanner.takeWhile { $0.isLetter || $0.isNumber || $0 == "-" || $0 == ":" }.lowercased()
        guard name.first?.isLetter == true else { return nil }

        var attributes: [String: String] = [:]
        while let character = scanner.peek, character != ">" {
            guard !character.isWhitespace, character != "/" else {
                scanner.advance()
                continue
            }
            let attribute = scanner.takeWhile { !$0.isWhitespace && !"=/>".contains($0) }.lowercased()
            scanner.skipWhitespace()
            var value: Substring = ""
            if scanner.take("=") {
                scanner.skipWhitespace()
                if let quote = scanner.peek, quote == "\"" || quote == "'" {
                    scanner.advance()
                    value = scanner.takeWhile { $0 != quote }
                    scanner.advance()
                } else {
                    value = scanner.takeWhile { !$0.isWhitespace && $0 != ">" }
                }
            }
            if !attribute.isEmpty { attributes[attribute] = Self.decoded(value) }
        }
        scanner.advance()

        let range = position..<scanner.index
        position = scanner.index
        return isClosing
            ? .close(name: name, range: range)
            : .open(HTMLTag(name: name, attributes: attributes, range: range))
    }

    // MARK: - Entities

    static func decoded(_ raw: Substring) -> String {
        var result = ""
        var rest = raw
        while let ampersand = rest.firstIndex(of: "&") {
            result += rest[..<ampersand]
            rest = rest[rest.index(after: ampersand)...]
            if let semicolon = rest.prefix(10).firstIndex(of: ";"), let character = entity(rest[..<semicolon]) {
                result.append(character)
                rest = rest[rest.index(after: semicolon)...]
            } else {
                result.append("&")
            }
        }
        return result + rest
    }

    private static func entity(_ name: Substring) -> Character? {
        switch name {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        case "nbsp": return "\u{A0}"
        default:
            guard name.hasPrefix("#") else { return nil }
            let digits = name.dropFirst()
            let code = digits.hasPrefix("x") || digits.hasPrefix("X")
                ? UInt32(digits.dropFirst(), radix: 16)
                : UInt32(digits)
            return code.flatMap(Unicode.Scalar.init).map(Character.init)
        }
    }
}

/// A cursor over the characters of a tag.
private struct TagScanner {
    let html: String
    var index: String.Index

    var peek: Character? { index < html.endIndex ? html[index] : nil }

    mutating func advance() {
        if index < html.endIndex { index = html.index(after: index) }
    }

    mutating func take(_ character: Character) -> Bool {
        guard peek == character else { return false }
        advance()
        return true
    }

    mutating func takeWhile(_ matches: (Character) -> Bool) -> Substring {
        let start = index
        while let character = peek, matches(character) { advance() }
        return html[start..<index]
    }

    mutating func skipWhitespace() {
        _ = takeWhile(\.isWhitespace)
    }
}
