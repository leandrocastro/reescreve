/// A text split into the whitespace around it and what is in between.
///
/// Only `core` goes to the model, and `wrap` puts the whitespace back, so a
/// rewrite never eats the space or line break the field starts or ends with.
struct TextFraming {
    let leading: String
    let core: String
    let trailing: String

    init(_ text: String) {
        let leading = text.prefix(while: \.isWhitespace)
        let rest = text[leading.endIndex...]
        let trailing = String(rest.reversed().prefix(while: \.isWhitespace).reversed())
        self.leading = String(leading)
        self.core = String(rest.dropLast(trailing.count))
        self.trailing = trailing
    }

    func wrap(_ rewritten: String) -> String {
        leading + rewritten + trailing
    }
}
