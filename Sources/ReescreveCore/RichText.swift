import Foundation

/// The text of a rich field and the objects in it that plain text cannot
/// carry: mentions, attachments and the like.
///
/// Each object goes to the model as a marker and comes back as the HTML it
/// was copied as, which the editor it came from turns into the same object.
struct RichText {
    /// The text, with a marker where each object is.
    let text: String

    private let objects: [Object]
    /// The editor separates the lines with paragraphs, not with line breaks.
    private let usesParagraphs: Bool

    private struct Object {
        /// As it was copied, to the letter: some carry a signature.
        let html: String
        /// What the object reads as, like the name of who is mentioned.
        let label: String
    }

    /// Nothing when the HTML holds no object: plain text carries all of it.
    init?(html: String) {
        var tokens = HTMLTokenizer(html)
        var builder = TextBuilder()
        var objects: [Object] = []
        var usesParagraphs = false
        // The elements still open, and whether line breaks in their text count.
        var open: [(name: String, keepsLineBreaks: Bool)] = []

        while let token = tokens.next() {
            switch token {
            case let .text(text):
                builder.append(text, keepingLineBreaks: open.last?.keepsLineBreaks ?? false)

            case let .open(tag) where ["script", "style", "head", "title"].contains(tag.name):
                _ = tokens.skipContent(of: tag)

            case let .open(tag):
                if Self.looksLikeAnObject(tag), let (object, rest) = Self.object(openedBy: tag, in: tokens) {
                    objects.append(object)
                    builder.append(Marker.text(objects.count, label: object.label))
                    tokens = rest
                    continue
                }
                if tag.name == "br" {
                    builder.breakLine()
                } else if Self.blocks.contains(tag.name) {
                    builder.endLine()
                    usesParagraphs = usesParagraphs || tag.name == "p"
                }
                if !tag.isVoid {
                    open.append((tag.name, Self.keepsLineBreaks(tag) ?? open.last?.keepsLineBreaks ?? false))
                }

            case let .close(name, _):
                if Self.blocks.contains(name) { builder.endLine() }
                if let index = open.lastIndex(where: { $0.name == name }) { open.removeSubrange(index...) }
            }
        }

        guard !objects.isEmpty else { return nil }
        self.text = builder.text
        self.objects = objects
        self.usesParagraphs = usesParagraphs
    }

    /// What to paste in place of the field: the rewritten text with every
    /// object back where its marker is, and the same in plain text for an
    /// editor that takes no HTML.
    func contents(for rewritten: String) throws -> (html: String, plain: String) {
        var lines = [""]
        var plain = ""
        var kept: [Int] = []

        func append(_ text: Substring) {
            plain += text
            let parts = text.split(separator: "\n", omittingEmptySubsequences: false).map(Self.escaped)
            lines[lines.count - 1] += parts[0]
            lines += parts.dropFirst()
        }

        let rewritten = rewritten.replacing("\r\n", with: "\n")
        var position = rewritten.startIndex
        for marker in rewritten.matches(of: Marker.pattern) {
            append(rewritten[position..<marker.range.lowerBound])
            guard let number = Int(marker.output.1), objects.indices.contains(number - 1) else {
                throw FieldError.objectsNotKept
            }
            kept.append(number)
            lines[lines.count - 1] += objects[number - 1].html
            plain += objects[number - 1].label
            position = marker.range.upperBound
        }
        append(rewritten[position...])

        // An object left out would be deleted, and one repeated would mention twice.
        guard kept.sorted() == Array(1...objects.count) else { throw FieldError.objectsNotKept }

        var body: String
        if usesParagraphs {
            body = lines.map { "<p>\($0.isEmpty ? "<br>" : $0)</p>" }.joined()
        } else {
            body = lines.joined(separator: "<br>")
            // The last line break of a block shows as nothing: an empty line takes one more.
            if lines[lines.count - 1].isEmpty { body += "<br>" }
        }
        // Browsers write this before the HTML they copy.
        return (#"<meta charset="utf-8">"# + body, plain)
    }

    // MARK: - Reading the HTML

    private static let longestLabel = 100

    private static let blocks: Set = [
        "address", "article", "aside", "blockquote", "dd", "details", "div", "dl", "dt", "fieldset",
        "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "header", "hr",
        "li", "main", "nav", "ol", "p", "pre", "section", "table", "td", "th", "tr", "ul",
    ]

    /// Editors mark what is not text in a few ways, and there is no standard one.
    private static func looksLikeAnObject(_ tag: HTMLTag) -> Bool {
        // Trix, the editor of Basecamp and of many Rails apps.
        if tag.attributes["data-trix-attachment"] != nil { return true }
        // Custom elements: the attachments of Action Text and Lexxy, the mentions of Slack.
        if tag.name.contains("-") { return true }
        // What the editor does not let the user type into.
        if tag.attributes["contenteditable"] == "false" { return true }
        guard !blocks.contains(tag.name) else { return false }
        return tag.attributes.contains { name, value in
            name.contains("mention")
                || (name == "class" || name.hasPrefix("data-")) && value.lowercased().contains("mention")
        }
    }

    /// The object that this tag opens and the tokens after it. Nothing when the
    /// element shows more text than a label has: it is a container, not an
    /// object in the text, and it is not read to the end to find that out.
    private static func object(
        openedBy tag: HTMLTag, in tokens: HTMLTokenizer
    ) -> (object: Object, rest: HTMLTokenizer)? {
        var rest = tokens
        var shown = TextBuilder()
        var depth = tag.isVoid ? 0 : 1
        while depth > 0, let token = rest.next() {
            switch token {
            case let .text(text):
                shown.append(text, keepingLineBreaks: false)
                if cleaned(shown.text).count > longestLabel { return nil }
            case let .open(inner) where inner.name == tag.name:
                depth += 1
            case let .close(name, _) where name == tag.name:
                depth -= 1
            default:
                break
            }
        }

        // Lexxy keeps what the attachment shows in an attribute, as HTML.
        let candidates = [shown.text, visibleText(of: tag.attributes["content"] ?? "")]
            + ["data-label", "aria-label", "alt", "title"].compactMap { tag.attributes[$0] }
        let label = candidates.lazy.map(cleaned).first { !$0.isEmpty } ?? ""
        guard label.count <= longestLabel else { return nil }
        return (Object(html: String(tokens.html[tag.range.lowerBound..<rest.position]), label: label), rest)
    }

    /// Without the space around it nor the brackets, which would end its marker.
    private static func cleaned(_ label: String) -> String {
        label.trimmingCharacters(in: .whitespaces).filter { !Marker.brackets.contains($0) }
    }

    private static func visibleText(of html: String) -> String {
        var tokens = HTMLTokenizer(html)
        var builder = TextBuilder()
        while let token = tokens.next() {
            if case let .text(text) = token { builder.append(text, keepingLineBreaks: false) }
        }
        return builder.text
    }

    /// What the element's own style says about the line breaks in its text.
    private static func keepsLineBreaks(_ tag: HTMLTag) -> Bool? {
        if tag.name == "pre" || tag.name == "textarea" { return true }
        guard let style = tag.attributes["style"]?.lowercased().filter({ !$0.isWhitespace }),
              let property = style.firstRange(of: "white-space:")
        else { return nil }
        let value = style[property.upperBound...]
        return value.hasPrefix("pre") || value.hasPrefix("break-spaces")
    }

    private static func escaped(_ text: Substring) -> String {
        String(text).replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
    }
}

/// Stands for an object in the text that goes to the model.
enum Marker {
    static let brackets: Set<Character> = ["⟦", "⟧"]

    /// Added to the user's instructions when the text has markers.
    static let instructions = """
        O texto traz marcadores no formato ⟦1:Nome⟧. Cada um está no lugar de uma menção a uma pessoa \
        ou de outro objeto do campo, que não pode ser alterado. Devolva cada marcador exatamente como \
        veio, com os colchetes e o número, uma única vez, no ponto da frase em que ele faz sentido. \
        Não escreva o nome fora do marcador.
        """

    /// The number is what identifies the object. The label is there for the
    /// model to write a sentence that fits it, and may come back changed.
    static let pattern = #/⟦\s*(\d+)[^⟦⟧]*⟧/#

    static func text(_ number: Int, label: String) -> String {
        label.isEmpty ? "⟦\(number)⟧" : "⟦\(number):\(label)⟧"
    }

    static func isIn(_ text: String) -> Bool {
        text.contains(pattern)
    }
}

/// Puts together the text of an HTML document the way a browser shows it.
private struct TextBuilder {
    private(set) var text = ""
    private var hasStarted = false
    private var lineIsOver = false

    /// A block began or ended: what comes next is on another line.
    mutating func endLine() {
        lineIsOver = true
    }

    /// A `<br>`. Unlike blocks, two in a row leave an empty line between them.
    mutating func breakLine() {
        startLineIfOver()
        hasStarted = true
        lineIsOver = true
    }

    mutating func append(_ raw: String, keepingLineBreaks: Bool = true) {
        // Editors put the first two where the caret can stop, and the space
        // that does not break is one the user typed as an ordinary space.
        var piece = raw.filter { $0 != "\u{FEFF}" && $0 != "\u{200B}" }
            .replacing("\u{A0}", with: " ").replacing("\r\n", with: "\n")
        if !keepingLineBreaks {
            piece = piece.reduce(into: "") { collapsed, character in
                if !" \t\n\r\u{0C}".contains(character) {
                    collapsed.append(character)
                } else if !collapsed.hasSuffix(" ") {
                    collapsed.append(" ")
                }
            }
            // A space that starts a line, or follows another, shows as nothing.
            let isAtLineStart = lineIsOver || text.isEmpty || text.hasSuffix("\n")
            if piece.hasPrefix(" "), isAtLineStart || text.hasSuffix(" ") { piece.removeFirst() }
        }
        guard !piece.isEmpty else { return }
        startLineIfOver()
        hasStarted = true
        text += piece
    }

    private mutating func startLineIfOver() {
        if lineIsOver, hasStarted { text += "\n" }
        lineIsOver = false
    }
}
