import Foundation

/// Taxa de todos os sons novos. O sistema converte se a saída usar outra.
let studioRate = 48_000.0

func frequency(_ note: Double) -> Double { 440 * pow(2, (note - 69) / 12) }

/// Timbres somados parcial por parcial, calculados na hora.
enum Instrument: CaseIterable {
    /// Piano com feltro entre o martelo e a corda: ataque macio e poucos agudos.
    case felt
    /// Violão de cordas de náilon.
    case nylon
    /// Marimba grave e seca.
    case mallet
    /// Vibrafone, com tremor lento.
    case vibes
    /// Baixo redondo.
    case bass
    /// Fundo contínuo, que entra e sai devagar.
    case pad

    /// Quanto vai para a sala.
    var send: Float {
        switch self {
        case .felt: 0.34
        case .nylon: 0.2
        case .mallet: 0.26
        case .vibes: 0.42
        case .bass: 0.06
        case .pad: 0.5
        }
    }
}

/// Uma nota soando. Guarda a fase de cada parcial, então pode ser calculada em pedaços.
struct Tone {
    struct Partial {
        var real: Float, imaginary: Float
        /// Giro e perda de uma amostra para a outra.
        let turnReal: Float, turnImaginary: Float
        let left: Float, right: Float

        init(_ pitch: Double, level: Double, decay: Double, pan: Double, phase: Double = 0) {
            let loss = decay.isFinite ? exp(-1 / (decay * studioRate)) : 1
            let angle = 2 * .pi * pitch / studioRate
            (real, imaginary) = (Float(cos(phase)), Float(sin(phase)))
            (turnReal, turnImaginary) = (Float(cos(angle) * loss), Float(sin(angle) * loss))
            let place = (min(1, max(-1, pan)) + 1) * .pi / 4
            (left, right) = (Float(level * cos(place)), Float(level * sin(place)))
        }

        mutating func advance() {
            let next = real * turnReal - imaginary * turnImaginary
            imaginary = real * turnImaginary + imaginary * turnReal
            real = next
        }
    }

    private(set) var partials: [Partial]
    let send: Float
    /// Amostras até começar.
    private(set) var wait: Int
    private var age = 0
    private let attack: Int
    private let hold: Int
    private let release: Float
    private let tremor: Float
    private var tail: Float = 1

    /// - Parameters:
    ///   - velocity: força do toque, de 0 a 1. Muda o volume e também o brilho.
    ///   - length: segundos até soltar a nota.
    init(_ instrument: Instrument, note: Int, velocity: Double, pan: Double = 0, start: Int = 0, length: Double) {
        let pitch = frequency(Double(note))
        send = instrument.send
        wait = start
        hold = Int(length * studioRate)
        var partials: [Partial] = []
        func add(_ ratio: Double, _ level: Double, _ decay: Double, _ pan: Double, phase: Double = 0) {
            let pitch = pitch * ratio
            if pitch < 16_000, level > 0.00005 {
                partials.append(Partial(pitch, level: level, decay: decay, pan: pan, phase: phase))
            }
        }
        var attack = 0.004, release = 0.25, tremor: Float = 0
        switch instrument {
        case .felt:
            let gain = 0.36 * pow(velocity, 1.3)
            let body = 5.5 * pow(2, -Double(note - 48) / 16)
            let stretch = 0.00022 * pow(2, Double(note - 60) / 14)
            for n in 1...14 {
                let order = Double(n)
                let ratio = order * sqrt(1 + stretch * order * order)
                // O feltro corta os agudos; um toque mais forte deixa passar mais.
                let bright = exp(-pitch * order / (900 + 2600 * velocity))
                let level = gain * bright * (0.35 + abs(sin(order * .pi / 7.6))) / pow(order, 0.75)
                let decay = body / (1 + 0.32 * (order - 1))
                // Duas cordas quase iguais, uma de cada lado: é o que dá vida à nota longa.
                add(ratio * 1.00028, level * 0.62, decay, pan - 0.35)
                add(ratio * 0.99974, level * 0.62, decay * 0.8, pan + 0.35, phase: 0.5)
                add(ratio, level * 0.5, decay * 0.13, pan)
            }
            // O corpo do piano responde ao martelo.
            partials.append(Partial(92, level: gain * 0.2, decay: 0.035, pan: 0))
            partials.append(Partial(187, level: gain * 0.09, decay: 0.022, pan: 0))
            attack = 0.011 - 0.006 * velocity
            release = 0.3
        case .nylon:
            let gain = 0.4 * pow(velocity, 1.2)
            let body = 2.6 * pow(2, -Double(note - 48) / 20)
            for n in 1...18 {
                let order = Double(n)
                let level = gain * abs(sin(order * .pi * 0.21)) / pow(order, 1.35) * exp(-pitch * order / (2200 + 2400 * velocity))
                add(order * sqrt(1 + 0.00004 * order * order), level, body / (1 + 0.3 * (order - 1)), pan + (n % 2 == 0 ? 0.12 : -0.12))
            }
            partials.append(Partial(104, level: gain * 0.16, decay: 0.05, pan: pan))
            partials.append(Partial(211, level: gain * 0.1, decay: 0.03, pan: pan))
            attack = 0.0035
            release = 0.09
        case .mallet:
            let gain = 0.42 * pow(velocity, 1.2)
            let body = 0.62 * pow(2, -Double(note - 60) / 18)
            add(1, gain, body, pan)
            add(3.98, gain * 0.16 * velocity, body * 0.2, pan)
            add(9.6, gain * 0.05 * velocity, body * 0.07, pan)
            attack = 0.004
        case .vibes:
            let gain = 0.3 * pow(velocity, 1.2)
            add(1, gain, 2.6, pan - 0.15)
            add(1.0006, gain * 0.5, 2.2, pan + 0.25)
            add(4, gain * 0.13 * velocity, 0.7, pan)
            add(10.1, gain * 0.03 * velocity, 0.12, pan)
            attack = 0.005
            release = 0.5
            tremor = 0.13
        case .bass:
            let gain = 0.42 * pow(velocity, 1.1)
            add(1, gain, 1.5, 0)
            add(2, gain * 0.24, 0.7, 0)
            add(3, gain * 0.07, 0.35, 0)
            attack = 0.012
            release = 0.14
        case .pad:
            let gain = 0.03 * velocity
            for n in 1...6 {
                let order = Double(n)
                let level = gain * exp(-pitch * order / 1100) / pow(order, 0.6)
                add(order * 1.0013, level, .infinity, -0.75, phase: order * 1.7)
                add(order * 0.9989, level, .infinity, 0.75, phase: order * 0.6)
                add(order, level * 0.6, .infinity, 0, phase: order * 2.9)
            }
            attack = 1.6
            release = 1.3
        }
        self.partials = partials
        self.attack = Int(attack * studioRate)
        self.release = Float(exp(-1 / (release * studioRate)))
        self.tremor = tremor
    }

    /// Soma o próximo pedaço em `left` e `right`. Devolve `false` quando a nota já se apagou.
    mutating func render(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>,
                         _ envelope: UnsafeMutablePointer<Float>, count: Int) -> Bool {
        if wait >= count { wait -= count; return true }
        let first = wait
        wait = 0
        for index in first..<count {
            var value = tail
            if age < attack {
                value *= 0.5 - 0.5 * cos(.pi * Float(age) / Float(attack))
            }
            if tremor > 0 { value *= 1 - tremor * (0.5 - 0.5 * cos(Float(age) * 2 * .pi * 4.1 / Float(studioRate))) }
            if age >= hold { tail *= release }
            envelope[index] = value
            age += 1
        }
        for index in partials.indices {
            var partial = partials[index]
            for sample in first..<count {
                let value = partial.imaginary * envelope[sample]
                left[sample] += value * partial.left
                right[sample] += value * partial.right
                partial.advance()
            }
            partials[index] = partial
        }
        // Abaixo de -90 dB não há o que ouvir.
        let loudness = tail
        partials.removeAll { hypot($0.real, $0.imaginary) * max($0.left, $0.right) * loudness < 0.00003 }
        return !partials.isEmpty
    }
}
