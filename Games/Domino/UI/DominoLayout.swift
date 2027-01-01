import CoreGraphics
import DominoRules

/// Onde fica cada peça da fila. Só contas, sem tela: tudo em unidades de "lado curto de uma peça"
/// (uma peça mede 1 por 2), com a primeira peça posta no centro (0, 0).
///
/// A partir da abertura, a direita cresce para a direita e desce; a esquerda é a mesma conta girada meia
/// volta: cresce para a esquerda e sobe. Cada braço só olha para as peças que já tem, então uma peça posta
/// nunca muda de lugar em relação às outras.
enum DominoLayout {
    static let gap: CGFloat = 0.08
    /// Distância entre os centros de duas voltas: cabe a metade de duas carroças atravessadas.
    static let pitch = 2 + gap

    struct Spot: Equatable {
        var frame: CGRect
        var isVertical: Bool
        /// O lado mais perto da abertura está embaixo (ou à direita), e não em cima (ou à esquerda).
        var isReversed: Bool
    }

    /// Uma peça da mesa com os números de cada metade.
    struct Tile: Identifiable, Equatable {
        let tile: DominoTile
        var spot: Spot
        /// Número da metade de cima ou da esquerda.
        let first: Int
        /// Número da metade de baixo ou da direita.
        let second: Int
        var id: DominoTile { tile }
    }

    /// Os lugares de uma fila. `doubles` diz quais peças são carroças, da ponta esquerda à direita;
    /// `firstIndex` é a abertura; `fold` é a largura em que os braços dobram (pelo menos 7).
    static func arrange(doubles: [Bool], firstIndex: Int, fold: CGFloat) -> [Spot] {
        guard doubles.indices.contains(firstIndex) else { return [] }
        let opening = doubles[firstIndex]
        let size = opening ? CGSize(width: 1, height: 2) : CGSize(width: 2, height: 1)
        let first = Spot(
            frame: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height),
            isVertical: opening, isReversed: false)
        let start = size.width / 2
        let right = arm(Array(doubles[(firstIndex + 1)...]), start: start, fold: fold)
        let left = arm(doubles[..<firstIndex].reversed(), start: start, fold: fold).map { spot in
            Spot(frame: CGRect(x: -spot.frame.maxX, y: -spot.frame.maxY, width: spot.frame.width, height: spot.frame.height),
                 isVertical: spot.isVertical, isReversed: !spot.isReversed)
        }
        return left.reversed() + [first] + right
    }

    /// Um braço, na posição do braço direito: anda em zigue-zague, descendo uma volta por vez.
    private static func arm(_ doubles: [Bool], start: CGFloat, fold: CGFloat) -> [Spot] {
        let half = fold / 2
        var heading: CGFloat = 1
        /// A borda da última peça, no sentido em que se anda.
        var edge = start
        var row: CGFloat = 0
        var spots: [Spot] = []
        /// A volta para onde a próxima desce, se a anterior foi a peça da dobra.
        var nextRow: CGFloat?
        var previousIsDouble = false
        for isDouble in doubles {
            defer { previousIsDouble = isDouble }
            if let next = nextRow {
                // Deitada sob a metade de baixo da peça da dobra, voltando.
                nextRow = nil
                row = next
                heading = -heading
                let x = heading > 0 ? edge : edge - 2
                spots.append(Spot(frame: CGRect(x: x, y: row - 0.5, width: 2, height: 1),
                                  isVertical: false, isReversed: heading < 0))
                edge += heading * 2
                continue
            }
            let length: CGFloat = isDouble ? 1 : 2
            let near = edge + heading * gap
            // Depois de uma peça comum ainda têm de caber uma carroça e a peça da dobra; depois de uma
            // carroça, a peça da dobra.
            let room = isDouble ? gap + 1 : 2 * (gap + 1)
            // A carroça depois da abertura de um braço sempre tem lugar: a folga acima garante.
            if (near + heading * length) * heading + room <= half + 0.001 {
                let height: CGFloat = isDouble ? 2 : 1
                spots.append(Spot(frame: CGRect(x: min(near, near + heading * length), y: row - height / 2,
                                                width: length, height: height),
                                  isVertical: isDouble, isReversed: !isDouble && heading < 0))
                edge = near + heading * length
            } else {
                // A peça da dobra, em pé, com a metade de cima ao lado da anterior. Depois de uma carroça ela
                // desce meia peça, para a metade de baixo não encostar na carroça.
                let top = previousIsDouble ? row : row - 0.5
                spots.append(Spot(frame: CGRect(x: min(near, near + heading), y: top, width: 1, height: 2),
                                  isVertical: true, isReversed: false))
                edge = near + heading
                nextRow = top + 2 + gap + 0.5
            }
        }
        return spots
    }

    // MARK: A partir da fila

    static func tiles(for line: DominoLine, fold: CGFloat) -> [Tile] {
        let spots = arrange(doubles: line.placed.map(\.tile.isDouble), firstIndex: line.firstIndex, fold: fold)
        return zip(line.placed, spots).enumerated().map { index, pair in
            let (placed, spot) = pair
            // Para o lado da abertura fica o número da esquerda, no braço direito, e o da direita, no esquerdo.
            let isLeftArm = index < line.firstIndex
            let near = isLeftArm ? placed.right : placed.left
            let far = isLeftArm ? placed.left : placed.right
            // Na abertura, "perto" é o lado esquerdo.
            return Tile(tile: placed.tile, spot: spot, first: spot.isReversed ? far : near,
                        second: spot.isReversed ? near : far)
        }
    }

    /// Onde ficaria a próxima peça em uma ponta.
    static func slot(for line: DominoLine, end: DominoEnd, isDouble: Bool, fold: CGFloat) -> Spot {
        var doubles = line.placed.map(\.tile.isDouble)
        guard !doubles.isEmpty else {
            return arrange(doubles: [isDouble], firstIndex: 0, fold: fold)[0]
        }
        if end == .left {
            doubles.insert(isDouble, at: 0)
            return arrange(doubles: doubles, firstIndex: line.firstIndex + 1, fold: fold)[0]
        }
        doubles.append(isDouble)
        return arrange(doubles: doubles, firstIndex: line.firstIndex, fold: fold).last!
    }

    /// O retângulo que envolve a fila e os lugares onde ela pode crescer.
    static func bounds(for line: DominoLine, fold: CGFloat) -> CGRect {
        var rects = tiles(for: line, fold: fold).map(\.spot.frame)
        for end in DominoEnd.allCases {
            for isDouble in [false, true] { rects.append(slot(for: line, end: end, isDouble: isDouble, fold: fold).frame) }
        }
        return rects.dropFirst().reduce(rects[0]) { $0.union($1) }
    }

    // MARK: Encaixe na área

    /// Passagem das unidades para a tela: `ponto * scale + origin`.
    struct Fit: Equatable {
        let scale: CGFloat
        let origin: CGPoint

        func rect(_ unit: CGRect) -> CGRect {
            CGRect(x: origin.x + unit.minX * scale, y: origin.y + unit.minY * scale,
                   width: unit.width * scale, height: unit.height * scale)
        }
    }

    /// O maior lado curto de uma peça na mesa, em pontos.
    static let maximumScale: CGFloat = 72

    /// A abertura fica no centro enquanto a fila couber assim; depois a mesa só desliza o necessário.
    /// A largura nunca passa de `fold`, então na horizontal nada se move.
    static func fit(_ bounds: CGRect, in size: CGSize, fold: CGFloat) -> Fit {
        let scale = max(1, min(maximumScale, size.width / fold, size.height / bounds.height))
        let lowest = -bounds.minY * scale
        let highest = size.height - bounds.maxY * scale
        let y = min(max(size.height / 2, lowest), max(lowest, highest))
        return Fit(scale: scale, origin: CGPoint(x: size.width / 2, y: y))
    }

    /// A largura de dobra para uma área: a que deixa as peças maiores quando a mesa enche. Depende só da
    /// área, nunca da fila, para as peças postas não se rearrumarem.
    static func fold(for size: CGSize) -> CGFloat {
        // Uma carroça a cada quatro peças, abrindo nas pontas ou no meio.
        let doubles = (0..<28).map { $0 % 4 == 2 }
        let scores = (8...48).map { width -> (CGFloat, CGFloat) in
            let fold = CGFloat(width)
            var height: CGFloat = 1
            for first in [0, 13, 27] {
                let frames = arrange(doubles: doubles, firstIndex: first, fold: fold).map(\.frame)
                height = max(height, frames.reduce(frames[0]) { $0.union($1) }.height + 1)
            }
            return (fold, min(maximumScale, size.width / fold, size.height / height))
        }
        let best = scores.map(\.1).max() ?? 0
        // Entre larguras que dão quase o mesmo tamanho, a maior dobra menos vezes.
        return scores.last { $0.1 >= best * 0.97 }?.0 ?? 16
    }
}
