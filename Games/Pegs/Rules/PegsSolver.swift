import SuiteCore

/// Procura uma sequência de saltos até sobrar um pino só.
///
/// Todos os saltos tiram um pino, então a busca anda em camadas: de todas as posições com tantos pinos, as mais
/// promissoras seguem para a camada seguinte. Se nenhuma foi deixada de lado e o fim não apareceu, ele não existe.
struct PegsSolver: Sendable {
    enum Outcome: Equatable {
        /// Os saltos que faltam, em ordem.
        case solved([PegsJump])
        /// Provado: nenhuma sequência chega a um pino só.
        case impossible
        /// Alguma posição ficou de lado. Nada foi provado.
        case unknown
    }

    /// Quantas posições seguem em cada camada, e quanto valem os saltos disponíveis na escolha delas.
    struct Beam: Sendable {
        let width: Int
        let mobility: Int
    }

    /// Da mais rápida para a mais cuidadosa. Cada uma só entra se a anterior nada provou.
    static let quick = [Beam(width: 100, mobility: 0), Beam(width: 500, mobility: 5), Beam(width: 2000, mobility: 0)]
    static let thorough = quick + [Beam(width: 3000, mobility: 5)]

    private let jumps: [(mask: UInt64, pegs: UInt64, jump: PegsJump)]
    /// O estorvo de um pino em cada furo: os que ninguém consegue pular dão mais trabalho.
    private let burden: [Int]
    /// Os furos de cada terço das diagonais, nas duas direções.
    private let classes: [UInt64]

    init(_ board: PegsBoard) {
        jumps = board.jumps.map { ($0.mask, $0.pegs, $0) }
        var ways = Array(repeating: 0, count: board.holes.count)
        for jump in board.jumps { ways[jump.over] += 1 }
        burden = ways.map { $0 == 0 ? 24 : $0 == 2 ? 8 : 0 }
        classes = (0..<6).map { index in
            board.holes.indices.reduce(0) { set, hole in
                let point = board.point(hole), diagonal = index < 3 ? point.row + point.column : point.row - point.column + 9
                return diagonal % 3 == index % 3 ? set | 1 << hole : set
            }
        }
    }

    /// Um salto mexe em três furos seguidos, um de cada terço das diagonais, e muda a paridade dos três. No fim, com um pino,
    /// só um terço é ímpar. Então, antes, um ou dois são ímpares. Três ou nenhum provam que não há caminho.
    func parityAllowsOne(_ pegs: UInt64) -> Bool {
        [classes[..<3], classes[3...]].allSatisfy { three in [1, 2].contains(three.count { (pegs & $0).nonzeroBitCount % 2 == 1 }) }
    }

    func solve(_ pegs: UInt64, _ beams: [Beam] = thorough) -> Outcome {
        guard pegs.nonzeroBitCount > 1 else { return pegs == 0 ? .impossible : .solved([]) }
        guard parityAllowsOne(pegs) else { return .impossible }
        for beam in beams {
            let outcome = search(pegs, beam)
            guard outcome == .unknown, !Task.isCancelled else { return outcome }
        }
        return .unknown
    }

    private func score(_ pegs: UInt64, _ mobility: Int) -> Int {
        var score = 0, rest = pegs
        while rest != 0 {
            score += burden[rest.trailingZeroBitCount]
            rest &= rest - 1
        }
        guard mobility > 0 else { return score }
        return score - mobility * jumps.count { pegs & $0.mask == $0.pegs }
    }

    private func search(_ start: UInt64, _ beam: Beam) -> Outcome {
        var layer = [start], isCut = false, layers: [[UInt64]] = []
        while !layer.isEmpty {
            if let end = layer.first(where: { $0 & ($0 - 1) == 0 }) { return .solved(path(to: end, through: layers)) }
            guard !Task.isCancelled else { return .unknown }
            // Uma lista ordenada e sem repetição: mais rápida que um dicionário, e o resultado é sempre o mesmo.
            var next: [UInt64] = []
            next.reserveCapacity(layer.count * 12)
            for pegs in layer {
                for jump in jumps where pegs & jump.mask == jump.pegs { next.append(pegs ^ jump.mask) }
            }
            next.sort()
            var count = 0
            for pegs in next where count == 0 || next[count - 1] != pegs {
                next[count] = pegs
                count += 1
            }
            next.removeSubrange(count...)
            if count > beam.width {
                isCut = true
                next = next.map { (score($0, beam.mobility), $0) }.sorted { $0 < $1 }.prefix(beam.width).map(\.1)
            }
            layers.append(layer)
            layer = next
        }
        return isCut ? .unknown : .impossible
    }

    /// Refaz o caminho de trás para a frente: em cada camada, alguma posição leva à seguinte com um salto.
    private func path(to end: UInt64, through layers: [[UInt64]]) -> [PegsJump] {
        var path: [PegsJump] = [], position = end
        for layer in layers.reversed() {
            let earlier = Set(layer)
            // Desfazer um salto troca os mesmos três furos: um pino vira dois.
            let step = jumps.first { position & $0.mask == $0.mask & ~$0.pegs && earlier.contains(position ^ $0.mask) }!
            path.append(step.jump)
            position ^= step.mask
        }
        return path.reversed()
    }
}
