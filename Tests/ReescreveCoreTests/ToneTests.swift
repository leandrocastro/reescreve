import AppKit
import XCTest
@testable import ReescreveCore

final class ToneTests: XCTestCase {
    func testTheSystemPlaysTheWaveFile() throws {
        let knocks = [
            Tone(duration: 0.045, pitch: 800, gain: 0.4),
            Tone(start: 0.09, duration: 0.045, pitch: 800, gain: 0.4),
        ]

        let sound = try XCTUnwrap(NSSound(data: Tone.wave(of: knocks)))

        XCTAssertEqual(sound.duration, 0.135, accuracy: 0.001)
    }

    func testTheWaveFileHoldsOneSixteenBitSampleAfterTheHeader() {
        let file = Tone.wave(of: [Tone(duration: 0.01, pitch: 1000, gain: 0.5)])

        XCTAssertEqual(String(decoding: file.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(file.count, 44 + 441 * 2)
    }

    func testStartsAndEndsInSilence() {
        let samples = Tone.samples(of: [Tone(duration: 0.05, pitch: 800, gain: 1)])

        XCTAssertEqual(samples.first, 0)
        XCTAssertLessThan(abs(samples.last ?? 1), 0.002)
        XCTAssertGreaterThan(samples.map(abs).max() ?? 0, 0.5)
    }

    func testNeverLouderThanItsGain() {
        let samples = Tone.samples(of: [Tone(duration: 0.05, pitch: 800, gain: 0.4)])

        XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 1, 0.4)
    }

    func testTonesThatAddUpPastFullScaleAreClipped() {
        let loud = Tone(duration: 0.05, pitch: 800, gain: 1)

        let samples = Tone.samples(of: [loud, loud])

        XCTAssertEqual(samples.map(abs).max(), 1)
        XCTAssertEqual(Tone.wave(of: [loud, loud]).count, 44 + samples.count * 2)
    }

    func testAToneIsSilentUntilItsStart() {
        let samples = Tone.samples(of: [Tone(start: 0.02, duration: 0.03, pitch: 800, gain: 1)])

        XCTAssertEqual(samples.count, 2205)
        XCTAssertTrue(samples.prefix(882).allSatisfy { $0 == 0 })
        XCTAssertNotEqual(samples[900], 0)
    }

    func testThePitchIsTheOneAsked() {
        let samples = Tone.samples(of: [Tone(duration: 0.1, pitch: 1000, gain: 1)])

        // A sine crosses zero twice per cycle: 1000 Hz for a tenth of a second.
        XCTAssertEqual(Double(crossings(in: samples[...])), 200, accuracy: 2)
    }

    private func crossings(in samples: ArraySlice<Double>) -> Int {
        zip(samples, samples.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
    }
}
