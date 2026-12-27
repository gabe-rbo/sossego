import Darwin
import Foundation

/// Rede neural pequena que estima como um jogo acaba para quem está prestes a rolar os dados.
///
/// Foi treinada do zero para este projeto, só jogando contra si mesma: a nota de cada posição é ajustada na direção
/// da nota da posição seguinte. Uma camada escondida e três saídas.
final class GamaoNet: @unchecked Sendable {
    /// Chances estimadas para quem vai rolar, de 0 a 1.
    struct Estimate {
        var win: Float
        /// Vitória e derrota com gammon ou mais. Já estão contidas em `win` e `1 - win`.
        var winGammon: Float
        var loseGammon: Float

        /// Pontos esperados sem o dado de dobrar.
        func equity(countsGammons: Bool) -> Float {
            2 * win - 1 + (countsGammons ? winGammon - loseGammon : 0)
        }
    }

    typealias Lane = SIMD16<Float>
    static let hidden = 64
    static let lanes = hidden / 16
    /// Para cada lado: quatro valores por casa, a barra, as retiradas e o quanto falta andar.
    static let inputs = 2 * (24 * 4 + 3)
    static let outputs = 3
    static let parameterCount = (inputs + 1) * hidden + outputs * (hidden + 1)

    /// Pesos em sequência: entradas e viés para cada unidade escondida; depois, para cada saída, as unidades.
    let input: UnsafeMutablePointer<Lane>
    let output: UnsafeMutablePointer<Lane>
    let outputBias: UnsafeMutablePointer<Float>

    static let trained = GamaoNet(base64: GamaoWeights.base64)

    init() {
        input = .allocate(capacity: (Self.inputs + 1) * Self.lanes)
        input.initialize(repeating: .zero, count: (Self.inputs + 1) * Self.lanes)
        output = .allocate(capacity: Self.outputs * Self.lanes)
        output.initialize(repeating: .zero, count: Self.outputs * Self.lanes)
        outputBias = .allocate(capacity: Self.outputs)
        outputBias.initialize(repeating: 0, count: Self.outputs)
    }

    deinit {
        input.deallocate()
        output.deallocate()
        outputBias.deallocate()
    }

    /// Cada peso ocupa dois bytes, em `Float16`.
    convenience init(base64: String) {
        self.init()
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              data.count == Self.parameterCount * 2 else { preconditionFailure("Pesos do gamão incompletos") }
        let values = (0..<Self.parameterCount).map { index in
            Float(Float16(bitPattern: UInt16(data[index * 2]) | UInt16(data[index * 2 + 1]) << 8))
        }
        load(values)
    }

    func load(_ values: [Float]) {
        var next = 0
        for lane in 0..<(Self.inputs + 1) * Self.lanes { for k in 0..<16 { input[lane][k] = values[next]; next += 1 } }
        for lane in 0..<Self.outputs * Self.lanes { for k in 0..<16 { output[lane][k] = values[next]; next += 1 } }
        for index in 0..<Self.outputs { outputBias[index] = values[next]; next += 1 }
    }

    /// Chama `body` com cada entrada diferente de zero.
    @inline(__always) static func forEachInput(_ duel: GamaoDuel, _ body: (Int, Float) -> Void) {
        func encode(_ side: GamaoDuel.Side, _ base: Int) {
            var pips = 0
            for point in 1...24 {
                let count = Int(side[point])
                guard count > 0 else { continue }
                pips += count * point
                let first = base + (point - 1) * 4
                // Uma peça sozinha é um alvo; duas fecham a casa; a terceira e as demais sobram.
                body(count == 1 ? first : first + 1, 1)
                if count >= 3 { body(first + 2, 1) }
                if count >= 4 { body(first + 3, Float(count - 3) / 2) }
            }
            if side[25] > 0 { body(base + 96, Float(side[25]) / 2) }
            if side[0] > 0 { body(base + 97, Float(side[0]) / 15) }
            body(base + 98, Float(pips + 25 * Int(side[25])) / 167)
        }
        encode(duel.mine, 0)
        encode(duel.theirs, inputs / 2)
    }

    @inline(__always) static func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }

    typealias Hidden = (Lane, Lane, Lane, Lane)

    /// Soma das entradas em cada unidade escondida, antes da função de ativação.
    @inline(__always) func activations(_ duel: GamaoDuel) -> Hidden {
        let bias = input + Self.inputs * Self.lanes
        var sum = (bias[0], bias[1], bias[2], bias[3])
        Self.forEachInput(duel) { index, value in
            let row = input + index * Self.lanes
            sum.0 += row[0] * value
            sum.1 += row[1] * value
            sum.2 += row[2] * value
            sum.3 += row[3] * value
        }
        return sum
    }

    /// `x / (1 + |x|)`: parecida com a tangente hiperbólica e bem mais barata.
    @inline(__always) static func squash(_ x: Lane) -> Lane { x / (1 + abs(x)) }
    @inline(__always) private static func abs(_ x: Lane) -> Lane { x.replacing(with: -x, where: x .< 0) }

    @inline(__always) func outputs(_ h: Hidden) -> (Float, Float, Float) {
        func value(_ index: Int) -> Float {
            let row = output + index * Self.lanes
            return Self.sigmoid(outputBias[index] + (row[0] * h.0 + row[1] * h.1 + row[2] * h.2 + row[3] * h.3).sum())
        }
        return (value(0), value(1), value(2))
    }

    /// `duel.mine` são as peças de quem vai rolar.
    func estimate(_ duel: GamaoDuel) -> Estimate {
        if duel.mine[0] == GamaoDuel.checkers || duel.theirs[0] == GamaoDuel.checkers { return Self.settled(duel) }
        let sum = activations(duel)
        let (win, winGammon, loseGammon) = outputs(
            (Self.squash(sum.0), Self.squash(sum.1), Self.squash(sum.2), Self.squash(sum.3)))
        return Estimate(
            win: win, winGammon: duel.theirs[0] > 0 ? 0 : min(win, winGammon),
            loseGammon: duel.mine[0] > 0 ? 0 : min(1 - win, loseGammon))
    }

    static func settled(_ duel: GamaoDuel) -> Estimate {
        let won = duel.mine[0] == GamaoDuel.checkers
        let points = won ? duel.winPoints : duel.flipped.winPoints
        // O que passa de um ponto: 1 no gammon, 2 no backgammon.
        let extra = Float(points - 1)
        return Estimate(win: won ? 1 : 0, winGammon: won ? extra : 0, loseGammon: won ? 0 : extra)
    }
}

extension SIMD16<Float> {
    @inline(__always) func sum() -> Float {
        let half = lowHalf + highHalf
        let quarter = half.lowHalf + half.highHalf
        let pair = quarter.lowHalf + quarter.highHalf
        return pair.x + pair.y
    }
}
