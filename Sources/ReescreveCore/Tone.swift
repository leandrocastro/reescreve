import Foundation

/// A sine that fades out. A few of them make the app's own sounds, which no
/// other app plays.
public struct Tone {
    static let sampleRate = 44_100.0
    /// Starting at full volume would be heard as a crack.
    static let attack = 0.002

    /// Seconds from the beginning of the sound.
    let start: Double
    let duration: Double
    /// Hertz.
    let pitch: Double
    /// 1 is full scale.
    let gain: Double

    public init(start: Double = 0, duration: Double, pitch: Double, gain: Double) {
        self.start = start
        self.duration = duration
        self.pitch = pitch
        self.gain = gain
    }

    /// The tones mixed, from -1 to 1.
    static func samples(of tones: [Tone]) -> [Double] {
        let length = tones.map { $0.start + $0.duration }.max() ?? 0
        var samples = [Double](repeating: 0, count: Int((length * sampleRate).rounded(.up)))
        for tone in tones {
            let first = Int(tone.start * sampleRate)
            let count = Int(tone.duration * sampleRate)
            for index in 0..<count {
                let time = Double(index) / sampleRate
                // The fade ends 60 dB down, where the cut is not heard.
                let envelope = min(time / attack, 1) * exp(-6.9 * Double(index) / Double(count))
                samples[first + index] += tone.gain * envelope * sin(2 * .pi * tone.pitch * time)
            }
        }
        return samples.map { min(max($0, -1), 1) }
    }

    /// A WAV file, mono and 16-bit, with the tones mixed.
    public static func wave(of tones: [Tone]) -> Data {
        let samples = samples(of: tones).map { Int16($0 * Double(Int16.max)) }
        var file = Data()
        func append(_ text: String) { file.append(contentsOf: Array(text.utf8)) }
        func append<Integer: FixedWidthInteger>(_ value: Integer) {
            withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) }
        }

        let bytesPerSample = UInt16(MemoryLayout<Int16>.size)
        let dataSize = UInt32(samples.count) * UInt32(bytesPerSample)
        append("RIFF")
        append(36 + dataSize)
        append("WAVEfmt ")
        append(UInt32(16))
        append(UInt16(1)) // PCM
        append(UInt16(1)) // mono
        append(UInt32(sampleRate))
        append(UInt32(sampleRate) * UInt32(bytesPerSample))
        append(bytesPerSample)
        append(bytesPerSample * 8)
        append("data")
        append(dataSize)
        samples.forEach(append)
        return file
    }
}
