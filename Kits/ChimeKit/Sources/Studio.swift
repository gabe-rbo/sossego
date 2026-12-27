import Foundation

/// Calcula a música em pedaços, sem fim. O app e a amostra em arquivo usam este mesmo código.
struct Studio {
    static let block = 512
    private var composer: Composer
    private var tones: [Tone] = []
    private var room: Room
    private var untilBar = 0.0
    private var left = [Float](repeating: 0, count: block), right = [Float](repeating: 0, count: block)
    private var wetLeft = [Float](repeating: 0, count: block), wetRight = [Float](repeating: 0, count: block)
    private var envelope = [Float](repeating: 0, count: block)
    private var toneLeft = [Float](repeating: 0, count: block), toneRight = [Float](repeating: 0, count: block)
    private var lowLeft: Float = 0, lowRight: Float = 0
    private let gain: Float

    init(_ music: Music, seed: UInt64) {
        composer = Composer(music, seed: seed)
        switch music {
        case .felt: (room, gain) = (Room(seconds: 3.2), 0.68)
        case .line: (room, gain) = (Room(seconds: 2.6), 0.72)
        case .porch: (room, gain) = (Room(seconds: 1.6, size: 0.7), 0.9)
        }
    }

    /// Escreve os próximos `Studio.block` quadros.
    mutating func render(_ outputLeft: UnsafeMutablePointer<Float>, _ outputRight: UnsafeMutablePointer<Float>) {
        let count = Self.block
        while untilBar < Double(count) {
            let start = untilBar
            for note in composer.nextBar() {
                let beat = composer.secondsPerBeat
                tones.append(Tone(note.instrument, note: note.pitch, velocity: note.velocity, pan: note.pan,
                                  start: Int(start + note.beat * beat * studioRate), length: note.beats * beat))
            }
            untilBar += Double(Composer.beatsPerBar) * composer.secondsPerBeat * studioRate
        }
        untilBar -= Double(count)
        for index in 0..<count { left[index] = 0; right[index] = 0; wetLeft[index] = 0; wetRight[index] = 0 }
        var kept: [Tone] = []
        kept.reserveCapacity(tones.count)
        for index in tones.indices {
            if tones[index].wait >= count {
                _ = tones[index].render(&toneLeft, &toneRight, &envelope, count: count)
                kept.append(tones[index])
                continue
            }
            for sample in 0..<count { toneLeft[sample] = 0; toneRight[sample] = 0 }
            let isAlive = tones[index].render(&toneLeft, &toneRight, &envelope, count: count)
            let send = tones[index].send
            for sample in 0..<count {
                left[sample] += toneLeft[sample]
                right[sample] += toneRight[sample]
                wetLeft[sample] += toneLeft[sample] * send
                wetRight[sample] += toneRight[sample] * send
            }
            if isAlive { kept.append(tones[index]) }
        }
        tones = kept
        room.process(&wetLeft, &wetRight, count: count)
        // Corta o que fica abaixo de 25 Hz, que só gasta o alto-falante.
        let cut = Float(1 - exp(-2 * .pi * 25 / studioRate))
        for sample in 0..<count {
            let a = (left[sample] + wetLeft[sample]) * gain, b = (right[sample] + wetRight[sample]) * gain
            lowLeft += (a - lowLeft) * cut
            lowRight += (b - lowRight) * cut
            outputLeft[sample] = soften(a - lowLeft)
            outputRight[sample] = soften(b - lowRight)
        }
    }

    mutating func render(blocks: Int) -> (left: [Float], right: [Float]) {
        var left = [Float](repeating: 0, count: blocks * Self.block), right = left
        left.withUnsafeMutableBufferPointer { left in
            right.withUnsafeMutableBufferPointer { right in
                for start in stride(from: 0, to: left.count, by: Self.block) {
                    render(left.baseAddress! + start, right.baseAddress! + start)
                }
            }
        }
        return (left, right)
    }
}

/// Não mexe em nada até 0,6; acima disso arredonda, e nunca passa de 0,95.
func soften(_ value: Float) -> Float {
    let size = abs(value)
    guard size > 0.6 else { return value }
    return (0.6 + 0.35 * tanh((size - 0.6) / 0.35)) * (value < 0 ? -1 : 1)
}
