import XCTest
@testable import ReescreveCore

final class HTMLTokenizerTests: XCTestCase {
    func testTellsTheTextFromTheTags() {
        XCTAssertEqual(
            tokens(of: "oi <b>tudo</b> bem<br>"),
            ["text: oi ", "open: b", "text: tudo", "close: b", "text:  bem", "open: br"])
    }

    func testReadsTheAttributesHoweverTheyAreWritten() throws {
        var tokenizer = HTMLTokenizer(
            #"<IMG Src="a.png" alt='uma "foto"' width=10 hidden data-x = "1 > 0" title="a &amp; b">"#)
        guard case let .open(tag) = tokenizer.next() else { return XCTFail("no tag") }

        XCTAssertEqual(tag.name, "img")
        XCTAssertEqual(
            tag.attributes,
            ["src": "a.png", "alt": #"uma "foto""#, "width": "10", "hidden": "", "data-x": "1 > 0", "title": "a & b"])
        XCTAssertTrue(tag.isVoid)
        XCTAssertNil(tokenizer.next())
    }

    func testCommentsAndDeclarationsAreSkipped() {
        XCTAssertEqual(
            tokens(of: "<!DOCTYPE html><!-- <b>não</b> -->oi<?xml version='1.0'?>"), ["text: oi"])
    }

    func testDecodesTheEntities() {
        XCTAssertEqual(
            tokens(of: "a &lt; b &amp;&amp; c &#233; &#xE9; &quot;d&quot;&nbsp;&apos;"),
            ["text: a < b && c é é \"d\"\u{A0}'"])
        // What is no entity stays as it is.
        XCTAssertEqual(tokens(of: "R&D &desconhecida; a & b &#xZZ;"), ["text: R&D &desconhecida; a & b &#xZZ;"])
    }

    func testALessThanSignThatOpensNoTagIsText() {
        XCTAssertEqual(tokens(of: "a < b e 1<2 <"), ["text: a ", "text: < b e 1", "text: <2 ", "text: <"])
    }

    func testAnUnfinishedTagEndsWithTheDocument() {
        XCTAssertEqual(tokens(of: #"oi <a href="x"#), ["text: oi ", "open: a"])
    }

    func testSkipsTheContentOfAnElementWithOthersOfTheSameNameInside() {
        let html = "<div>um<div>dois</div><br>três</div>depois"
        var tokenizer = HTMLTokenizer(html)
        guard case let .open(tag) = tokenizer.next() else { return XCTFail("no tag") }

        let content = tokenizer.skipContent(of: tag)

        XCTAssertEqual(html[content], "um<div>dois</div><br>três")
        XCTAssertEqual(html[tokenizer.position...], "depois")
    }

    func testAnElementNeverClosedGoesOnToTheEnd() {
        let html = "<div>um<b>dois"
        var tokenizer = HTMLTokenizer(html)
        guard case let .open(tag) = tokenizer.next() else { return XCTFail("no tag") }

        XCTAssertEqual(html[tokenizer.skipContent(of: tag)], "um<b>dois")
        XCTAssertNil(tokenizer.next())
    }

    private func tokens(of html: String) -> [String] {
        var tokenizer = HTMLTokenizer(html)
        var tokens: [String] = []
        while let token = tokenizer.next() {
            switch token {
            case let .text(text): tokens.append("text: \(text)")
            case let .open(tag): tokens.append("open: \(tag.name)")
            case let .close(name, _): tokens.append("close: \(name)")
            }
        }
        return tokens
    }
}
