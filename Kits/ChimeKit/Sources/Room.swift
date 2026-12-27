import Foundation

/// A sala: oito ecos que se alimentam uns aos outros, com os agudos sumindo antes dos graves.
struct Room {
    private struct Line {
        var samples: [Float]
        var index = 0
        var low: Float = 0
        init(_ count: Int) { samples = Array(repeating: 0, count: count) }

        /// Difusor: espalha o ataque no tempo sem mudar o timbre.
        mutating func diffuse(_ input: Float) -> Float {
            let old = samples[index]
            let value = input - 0.62 * old
            samples[index] = value
            index = index + 1 == samples.count ? 0 : index + 1
            return old + 0.62 * value
        }
    }

    private var diffusers: [Line]
    private var lines: [Line]
    private let gains: [Float]
    private let damping: Float
    private var phase: Float = 0

    /// - Parameters:
    ///   - seconds: quanto o som leva para sumir.
    ///   - size: tamanho da sala; 1 é uma sala de concerto pequena.
    init(seconds: Double, size: Double = 1, damping: Float = 0.36) {
        // Primos, para que os ecos não coincidam e soem como nota.
        diffusers = [229, 173, 613, 449, 241, 181, 599, 467].map(Line.init)
        let lengths = [1931, 2213, 2539, 2903, 3251, 3607, 4027, 4447].map { Int(Double($0) * size) }
        lines = lengths.map { Line($0 + 32) }
        gains = lengths.map { Float(pow(10, -3 * Double($0) / studioRate / seconds)) }
        self.damping = damping
    }

    /// Troca o conteúdo pelo som da sala, sem o som direto.
    mutating func process(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, count: Int) {
        var output = SIMD8<Float>.zero
        for sample in 0..<count {
            var a = left[sample], b = right[sample]
            for index in 0..<4 { a = diffusers[index].diffuse(a) }
            for index in 4..<8 { b = diffusers[index].diffuse(b) }
            phase += 2 * .pi * 0.31 / Float(studioRate)
            if phase > 2 * .pi { phase -= 2 * .pi }
            let sway = 8 * sin(phase)
            for index in 0..<8 {
                let size = lines[index].samples.count
                // Um leve balanço no comprimento tira o som metálico.
                let offset = 16 + (index % 2 == 0 ? sway : -sway)
                let whole = Int(offset)
                let part = offset - Float(whole)
                var place = lines[index].index + whole
                if place >= size { place -= size }
                let next = place + 1 == size ? 0 : place + 1
                // Lê do mais antigo para o mais novo.
                let value = lines[index].samples[place] * (1 - part) + lines[index].samples[next] * part
                lines[index].low += (value - lines[index].low) * (1 - damping)
                output[index] = lines[index].low * gains[index]
            }
            let shared = output.sum() * 0.25
            for index in 0..<8 {
                let position = lines[index].index
                lines[index].samples[position] = (index % 2 == 0 ? a : b) * 0.5 + output[index] - shared
                lines[index].index = position + 1 == lines[index].samples.count ? 0 : position + 1
            }
            left[sample] = output[0] - output[2] + output[4] - output[6]
            right[sample] = output[1] - output[3] + output[5] - output[7]
        }
    }
}
