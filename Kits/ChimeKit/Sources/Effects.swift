import Foundation
import SuiteCore

extension Cue {
    static let all: [Cue] = [.select, .place, .lift, .stone, .card, .shuffle, .slide, .dice, .capture,
                                .complete(step: 0), .complete(step: 4), .refuse, .turn, .win, .loss]

    /// Um ruído curto por um filtro que pode se mover, como papel ou feltro raspando.
    private struct Brush {
        var start: Double, length: Double
        var from: Double, to: Double
        var width = 0.8
        var level: Double
        /// Onde fica o ponto mais forte, de 0 a 1 do comprimento.
        var peak = 0.15
        var pan = 0.0
    }

    /// Uma pancada: ressonâncias curtas do objeto, cada uma com frequência, força e duração.
    private static func knock(_ modes: [(Double, Double, Double)], at start: Double = 0, level: Double, pan: Double = 0) -> [Hit] {
        modes.map { Hit(start: start, pitch: $0.0, level: $0.1 * level, decay: $0.2, pan: pan) }
    }

    private struct Hit { var start, pitch, level, decay, pan: Double }

    private static let wood = [(410.0, 0.5, 0.028), (980.0, 0.3, 0.016), (1730.0, 0.16, 0.009), (190.0, 0.3, 0.03)]
    private static let slate = [(1480.0, 0.34, 0.017), (2630.0, 0.26, 0.012), (4120.0, 0.12, 0.007), (330.0, 0.42, 0.034)]
    private static let table = [(150.0, 0.6, 0.032), (310.0, 0.2, 0.016)]

    /// Som pronto em dois canais, a 48 kHz, sempre igual.
    func samples() -> (left: [Float], right: [Float]) {
        var random = SeededGenerator(seed: 0x50A)
        func unit() -> Double { Double(random.int(below: 1 << 20)) / Double(1 << 20) }
        var hits: [Hit] = [], brushes: [Brush] = [], tones: [Tone] = []
        var room = Room(seconds: 0.7, size: 0.45), wet: Float = 0.1, seconds = 0.5, gain: Float = 1
        func tone(_ instrument: Instrument, _ note: Int, _ velocity: Double, at start: Double = 0, length: Double = 2, pan: Double = 0) {
            tones.append(Tone(instrument, note: note, velocity: velocity, pan: pan, start: Int(start * studioRate), length: length))
        }
        switch self {
        case .select:
            hits = Self.knock([(880, 0.3, 0.016), (1760, 0.12, 0.008), (330, 0.2, 0.014)], level: 0.3)
        case .place:
            hits = Self.knock(Self.wood, level: 0.6)
            brushes = [Brush(start: 0, length: 0.02, from: 2600, to: 1200, level: 0.12)]
        case .lift:
            hits = Self.knock(Self.wood.map { ($0.0 * 1.32, $0.1, $0.2 * 0.7) }, level: 0.32)
        case .stone:
            hits = Self.knock(Self.slate, level: 0.55)
            brushes = [Brush(start: 0, length: 0.008, from: 5200, to: 4000, level: 0.14)]
        case .card:
            hits = Self.knock(Self.table, at: 0.045, level: 0.3)
            brushes = [Brush(start: 0, length: 0.075, from: 2300, to: 4300, level: 0.2, peak: 0.6),
                       Brush(start: 0.045, length: 0.03, from: 3600, to: 1700, level: 0.22, peak: 0.08)]
        case .shuffle:
            // As cartas caem cada vez mais juntas, e o maço se acerta no fim.
            var time = 0.0
            for index in 0..<22 {
                brushes.append(Brush(start: time, length: 0.026, from: 3000 + 900 * unit(), to: 2100, level: 0.07 + 0.06 * unit(),
                                     peak: 0.1, pan: index % 2 == 0 ? -0.35 : 0.35))
                time += 0.032 - 0.0008 * Double(index) + 0.006 * unit()
            }
            hits = Self.knock(Self.table, at: time + 0.07, level: 0.32)
            brushes.append(Brush(start: time + 0.06, length: 0.04, from: 2600, to: 1400, level: 0.15))
            seconds = time + 0.5
        case .slide:
            brushes = [Brush(start: 0, length: 0.17, from: 700, to: 1250, width: 0.6, level: 0.2, peak: 0.45)]
            hits = Self.knock(Self.wood, at: 0.15, level: 0.22)
        case .dice:
            var time = 0.0, gap = 0.085
            for index in 0..<9 {
                let size = 0.9 + 0.3 * unit(), level = 0.5 * pow(0.84, Double(index))
                hits += Self.knock(Self.wood.map { ($0.0 * 1.7 * size, $0.1, $0.2 * 0.7) }, at: time, level: level, pan: unit() - 0.5)
                time += gap * (0.75 + 0.5 * unit())
                gap *= 0.86
            }
            seconds = time + 0.4
        case .capture:
            hits = Self.knock(Self.wood, level: 0.5) + Self.knock(Self.wood.map { ($0.0 * 0.72, $0.1, $0.2 * 1.3) }, at: 0.085, level: 0.62)
        case .complete(let step):
            tone(.vibes, pentatonic(min(max(step, 0), 7), root: 74), 0.5, length: 0.35)
            tone(.mallet, pentatonic(min(max(step, 0), 7), root: 62), 0.36)
            (room, wet, seconds) = (Room(seconds: 1.4, size: 0.8), 0.3, 1.8)
        case .refuse:
            hits = Self.knock(Self.table, level: 0.4) + Self.knock(Self.table, at: 0.1, level: 0.28)
        case .turn:
            tone(.mallet, 69, 0.34, pan: -0.1)
            tone(.mallet, 74, 0.38, at: 0.13, pan: 0.1)
            (room, wet, seconds) = (Room(seconds: 1.2, size: 0.8), 0.28, 1.4)
        case .win:
            for (index, note) in [50, 57, 62, 64, 66, 69, 74].enumerated() {
                tone(.felt, note, 0.4 + 0.02 * Double(index), at: Double(index) * 0.085, length: 2.2)
            }
            tone(.vibes, 81, 0.4, at: 0.68, length: 1.6)
            tone(.vibes, 88, 0.24, at: 0.86, length: 1.4)
            (room, wet, seconds, gain) = (Room(seconds: 2.4), 0.36, 4.6, 0.4)
        case .loss:
            // Desce, mas termina em repouso.
            for (index, note) in [69, 64, 62, 58].enumerated() { tone(.felt, note, 0.4, at: Double(index) * 0.2, length: 1.0) }
            for note in [43, 50, 57, 59] { tone(.felt, note, 0.36, at: 0.95, length: 1.8) }
            (room, wet, seconds, gain) = (Room(seconds: 2.2), 0.34, 4.4, 0.4)
        }

        let count = Int(seconds * studioRate) / Studio.block * Studio.block
        var left = [Float](repeating: 0, count: count), right = left
        for hit in hits {
            var partial = Tone.Partial(hit.pitch, level: hit.level, decay: hit.decay, pan: hit.pan)
            let first = Int(hit.start * studioRate)
            for index in first..<count {
                // 1 ms de entrada, para bater sem estalar.
                let value = partial.imaginary * min(1, Float(index - first) / 48)
                left[index] += value * partial.left
                right[index] += value * partial.right
                partial.advance()
            }
        }
        for brush in brushes {
            var low = 0.0, band = 0.0
            let first = Int(brush.start * studioRate), length = Int(brush.length * studioRate)
            let place = (brush.pan + 1) * .pi / 4
            for index in 0..<length where first + index < count {
                let time = Double(index) / Double(length)
                let envelope = time < brush.peak ? sin(time / brush.peak * .pi / 2) : pow(cos((time - brush.peak) / (1 - brush.peak) * .pi / 2), 2)
                let turn = 2 * sin(.pi * (brush.from + (brush.to - brush.from) * time) / studioRate)
                low += turn * band
                band += turn * ((unit() * 2 - 1) - low - brush.width * band)
                let value = band * envelope * brush.level
                left[first + index] += Float(value * cos(place) * 1.4)
                right[first + index] += Float(value * sin(place) * 1.4)
            }
        }
        var envelope = [Float](repeating: 0, count: Studio.block)
        for index in tones.indices {
            for start in stride(from: 0, to: count, by: Studio.block) {
                let isAlive = left.withUnsafeMutableBufferPointer { left in
                    right.withUnsafeMutableBufferPointer { right in
                        tones[index].render(left.baseAddress! + start, right.baseAddress! + start, &envelope, count: Studio.block)
                    }
                }
                if !isAlive { break }
            }
        }
        var wetLeft = left.map { $0 * wet }, wetRight = right.map { $0 * wet }
        room.process(&wetLeft, &wetRight, count: count)
        let fade = Int(0.08 * studioRate)
        for index in 0..<count {
            let edge = min(1, Float(count - 1 - index) / Float(fade)) * gain
            left[index] = soften((left[index] + wetLeft[index]) * edge)
            right[index] = soften((right[index] + wetRight[index]) * edge)
        }
        return (left, right)
    }
}
