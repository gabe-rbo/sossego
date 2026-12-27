import Foundation

/// Um som curto calculado na hora, sem arquivo de áudio.
public enum Voice: Hashable, Sendable {
    /// Lâmina de madeira, para ações pequenas.
    case pluck
    /// Sino, para o que merece atenção.
    case bell
    /// Batida seca.
    case wood
    /// Nota grave e longa.
    case low

    /// Harmônicos: múltiplo da nota, força e quanto tempo levam para sumir, em segundos.
    private var partials: [(ratio: Double, level: Double, decay: Double)] {
        switch self {
        case .pluck: [(1, 0.7, 0.22), (3.93, 0.2, 0.06), (9.2, 0.06, 0.025)]
        case .bell: [(1, 0.5, 0.7), (2.76, 0.22, 0.4), (5.4, 0.1, 0.2)]
        case .wood: [(1, 0.6, 0.04), (2.6, 0.3, 0.02)]
        case .low: [(1, 0.6, 0.6), (2, 0.2, 0.35), (3, 0.08, 0.2)]
        }
    }

    /// Amostras entre -1 e 1.
    /// - Parameter note: número MIDI. 69 é o lá de 440 Hz.
    public func samples(note: Int, rate: Double = 44_100) -> [Float] {
        let pitch = 440 * pow(2, Double(note - 69) / 12)
        let audible = partials.filter { pitch * $0.ratio < rate / 2 }
        let length = (partials.map(\.decay).max() ?? 0) * 5
        let count = Int(length * rate)
        return (0..<count).map { index in
            let time = Double(index) / rate
            // Entrada de 3 ms e saída suave, para não estalar.
            let edge = min(1, time / 0.003) * min(1, (length - time) / 0.02)
            let sum = audible.reduce(0) { $0 + $1.level * exp(-time / $1.decay) * sin(2 * .pi * pitch * $1.ratio * time) }
            return Float(sum * edge)
        }
    }
}

/// Escala pentatônica de ré: quaisquer notas dela combinam entre si, em qualquer ordem, e com as músicas da suíte.
public func pentatonic(_ step: Int, root: Int = 62) -> Int {
    let scale = [0, 2, 4, 7, 9]
    let octave = step >= 0 ? step / 5 : (step - 4) / 5
    return root + octave * 12 + scale[step - octave * 5]
}
