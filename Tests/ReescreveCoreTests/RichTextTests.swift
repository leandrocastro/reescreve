import XCTest
@testable import ReescreveCore

/// The samples are what the editors themselves produce: Lexxy 1.0.4 on a copy
/// of the whole field, and the document of Trix 2.1.20, which the browser
/// copies as it is.
final class RichTextTests: XCTestCase {
    private static let lexxyMention = #"<action-text-attachment sgid="SGID-DE-TESTE" content="&lt;span class=&quot;mention&quot;&gt;&lt;img src=&quot;https://example.com/avatar.png&quot; class=&quot;avatar&quot;&gt;Marina&lt;/span&gt;" content-type="application/vnd.basecamp.mention"></action-text-attachment>"#
    private static let lexxyOtherMention = lexxyMention
        .replacingOccurrences(of: "SGID-DE-TESTE", with: "SGID-2").replacingOccurrences(of: "Marina", with: "Bruno")

    private static let trixMention = #"<figure contenteditable="false" data-trix-attachment="{&quot;content&quot;:&quot;<span class=\&quot;mention\&quot;><img src=\&quot;https://example.com/avatar.png\&quot; class=\&quot;avatar\&quot;>Marina</span>&quot;,&quot;contentType&quot;:&quot;application/vnd.basecamp.mention&quot;,&quot;sgid&quot;:&quot;SGID-DE-TESTE&quot;}" data-trix-content-type="application/vnd.basecamp.mention" data-trix-id="430" class="attachment attachment--content"><span class="mention"><img src="https://example.com/avatar.png" class="avatar">Marina</span><figcaption class="attachment__caption"></figcaption></figure>"#

    // MARK: - Lexxy

    func testAMentionBecomesAMarkerInTheText() throws {
        let field = try rich("<meta charset='utf-8'>Acompanhe de perto para ver se resolve\(Self.lexxyMention) ")

        XCTAssertEqual(field.text, "Acompanhe de perto para ver se resolve⟦1:Marina⟧ ")
    }

    func testTheMentionGoesBackAsItWasCopied() throws {
        let field = try rich("Acompanhe de perto para ver se resolve\(Self.lexxyMention) ")

        let pasted = try field.contents(for: "⟦1:Marina⟧, acompanhe de perto para ver se isso resolve. ")

        XCTAssertEqual(
            pasted.html,
            #"<meta charset="utf-8">"# + Self.lexxyMention + ", acompanhe de perto para ver se isso resolve. ")
        XCTAssertEqual(pasted.plain, "Marina, acompanhe de perto para ver se isso resolve. ")
    }

    func testParagraphsStayParagraphs() throws {
        let html = "<p>Oi \(Self.lexxyMention), tudo bem?</p><p><br></p>"
            + "<p>Fala com \(Self.lexxyOtherMention) amanhã</p>"
        let field = try rich(html)

        XCTAssertEqual(field.text, "Oi ⟦1:Marina⟧, tudo bem?\n\nFala com ⟦2:Bruno⟧ amanhã")
        XCTAssertEqual(try field.contents(for: field.text).html, #"<meta charset="utf-8">"# + html)
    }

    // MARK: - Trix

    func testAnAttachmentOfTrixBecomesAMarker() throws {
        let field = try rich(
            "<div><!--block-->Acompanhe de perto para ver se resolve"
                + #"<span data-trix-cursor-target="left" data-trix-serialize="false">"# + "\u{FEFF}</span>"
                + Self.trixMention
                + #"<span data-trix-cursor-target="right" data-trix-serialize="false">"# + "\u{FEFF}</span>"
                + "&nbsp;</div>")

        XCTAssertEqual(field.text, "Acompanhe de perto para ver se resolve⟦1:Marina⟧ ")
    }

    func testWithoutParagraphsTheLinesAreSeparatedByLineBreaks() throws {
        let field = try rich("<div><!--block-->Oi \(Self.trixMention)<br>tudo bem?</div>")

        XCTAssertEqual(field.text, "Oi ⟦1:Marina⟧\ntudo bem?")
        XCTAssertEqual(
            try field.contents(for: "Olá, ⟦1:Marina⟧.\n\nTudo bem?").html,
            #"<meta charset="utf-8">Olá, "# + Self.trixMention + ".<br><br>Tudo bem?")
    }

    // MARK: - Other editors

    func testTheOtherWaysOfMarkingAnObject() throws {
        XCTAssertEqual(
            try rich(#"oi <ts-mention data-id="U1" data-label="@Ana">@Ana</ts-mention>!"#).text, "oi ⟦1:@Ana⟧!")
        XCTAssertEqual(
            try rich(#"oi <span class="user mention" data-id="7">@Ana</span>!"#).text, "oi ⟦1:@Ana⟧!")
        XCTAssertEqual(
            try rich(#"oi <span data-type="mention" data-id="7">@Ana</span>!"#).text, "oi ⟦1:@Ana⟧!")
        XCTAssertEqual(
            try rich(#"oi <span data-mention-id="7">@Ana</span>!"#).text, "oi ⟦1:@Ana⟧!")
        XCTAssertEqual(
            try rich(#"oi <span contenteditable="false"><b>Ana</b> Lima</span>!"#).text, "oi ⟦1:Ana Lima⟧!")
        XCTAssertEqual(
            try rich(#"veja <img data-mention="7" alt="Ana" src="a.png"> aqui"#).text, "veja ⟦1:Ana⟧ aqui")
        XCTAssertEqual(try rich("um <x-emoji></x-emoji> aqui").text, "um ⟦1⟧ aqui")
    }

    func testFormattedTextWithoutObjectsIsLeftToPlainText() {
        XCTAssertNil(RichText(html: "<p>oi <b>tudo</b> bem</p>"))
        XCTAssertNil(RichText(html: #"<p>veja <a href="https://example.com/mentions/7">aqui</a></p>"#))
        XCTAssertNil(RichText(html: #"<div class="mentions-box">oi tudo bem</div>"#))
        XCTAssertNil(RichText(html: ""))
    }

    func testAContainerIsNotAnObject() throws {
        let long = String(repeating: "palavra ", count: 20)

        XCTAssertNil(RichText(html: "<my-editor>\(long)</my-editor>"))
        XCTAssertEqual(
            try rich("<my-editor>\(long)\(Self.lexxyMention)</my-editor>").text, "\(long)⟦1:Marina⟧")
        // One inside another, and inside one of its own kind.
        XCTAssertEqual(
            try rich("<my-app><my-editor><my-editor>\(Self.lexxyMention) \(long)</my-editor></my-editor></my-app>").text,
            "⟦1:Marina⟧ \(long)")
    }

    // MARK: - The answer of the model

    func testTheModelMayMoveAMarkerAndChangeItsLabel() throws {
        let field = try rich("<p>Fala com \(Self.lexxyMention) e \(Self.lexxyOtherMention)</p>")

        let pasted = try field.contents(for: "⟦2:bruno⟧ e ⟦ 1 ⟧, falem comigo.")

        XCTAssertEqual(
            pasted.html,
            #"<meta charset="utf-8"><p>"# + Self.lexxyOtherMention + " e " + Self.lexxyMention + ", falem comigo.</p>")
        XCTAssertEqual(pasted.plain, "Bruno e Marina, falem comigo.")
    }

    func testAMarkerLeftOutRepeatedOrMadeUpIsAnError() throws {
        let field = try rich("<p>Fala com \(Self.lexxyMention) e \(Self.lexxyOtherMention)</p>")

        for answer in [
            "Falem comigo.", "Fala com ⟦1:Marina⟧.", "⟦1:Marina⟧, ⟦1:Marina⟧ e ⟦2:Bruno⟧.",
            "⟦1:Marina⟧, ⟦2:Bruno⟧ e ⟦3:Caio⟧.", "⟦0⟧ e ⟦1:Marina⟧ e ⟦2:Bruno⟧",
        ] {
            XCTAssertThrowsError(try field.contents(for: answer), answer) {
                XCTAssertEqual($0 as? FieldError, .objectsNotKept)
            }
        }
    }

    func testTheRewrittenTextIsEscaped() throws {
        let field = try rich("a &lt; b &amp; c\(Self.lexxyMention)")

        XCTAssertEqual(field.text, "a < b & c⟦1:Marina⟧")
        XCTAssertEqual(
            try field.contents(for: "se a < b & c > d, ⟦1:Marina⟧").html,
            #"<meta charset="utf-8">se a &lt; b &amp; c &gt; d, "# + Self.lexxyMention)
    }

    // MARK: - Whitespace and lines

    func testTheSpacesOfTheSourceCountAsABrowserShowsThem() throws {
        let field = try rich(
            """
            <div>
              <p>oi   tudo
                 bem \(Self.lexxyMention)</p>
              <p> tchau&nbsp;</p>
            </div>
            """)

        XCTAssertEqual(field.text, "oi tudo bem ⟦1:Marina⟧\ntchau ")
    }

    func testLineBreaksCountWhereTheStyleKeepsThem() throws {
        let kept = try rich(#"<span style="white-space: pre-wrap;">um\#ndois</span>\#(Self.lexxyMention)"#)
        let normal = try rich(#"<span style="white-space: normal;">um\#ndois</span>\#(Self.lexxyMention)"#)

        XCTAssertEqual(kept.text, "um\ndois⟦1:Marina⟧")
        XCTAssertEqual(normal.text, "um dois⟦1:Marina⟧")
    }

    func testEmptyLinesSurviveTheRoundTrip() throws {
        for html in [
            "<p>um \(Self.lexxyMention)</p><p><br></p><p><br></p><p>dois</p><p><br></p>",
            "um \(Self.trixMention)<br><br><br>dois<br><br>",
            "<p><br></p><p>um \(Self.lexxyMention)</p>",
            "<br>um \(Self.trixMention)",
        ] {
            let field = try rich(html)
            let pasted = try field.contents(for: field.text).html

            XCTAssertEqual(pasted, #"<meta charset="utf-8">"# + html)
            XCTAssertEqual(try rich(pasted).text, field.text)
        }
    }

    func testTheLastLineBreakOfABlockShowsAsNothing() throws {
        XCTAssertEqual(try rich("<div>um \(Self.trixMention)<br></div><div>dois</div>").text, "um ⟦1:Marina⟧\ndois")
        XCTAssertEqual(try rich("<ul><li>um \(Self.trixMention)</li><li>dois</li></ul>").text, "um ⟦1:Marina⟧\ndois")
    }

    private func rich(_ html: String, file: StaticString = #filePath, line: UInt = #line) throws -> RichText {
        try XCTUnwrap(RichText(html: html), file: file, line: line)
    }
}
