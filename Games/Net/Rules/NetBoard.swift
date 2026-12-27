import SuiteCore

/// Uma peça com os seus braços, já em uma posição. O bit de cada braço é o `rawValue` da direção.
public struct NetPiece: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue & 15 }
    public init(_ direction: GridDirection) { self.init(rawValue: 1 << UInt8(direction.rawValue)) }

    public func reaches(_ direction: GridDirection) -> Bool { contains(NetPiece(direction)) }
    public var arms: [GridDirection] { GridDirection.allCases.filter(reaches) }
    public var armCount: Int { rawValue.nonzeroBitCount }

    /// A peça girada no sentido horário.
    public func turned(_ quarters: Int = 1) -> NetPiece {
        let steps = UInt8(((quarters % 4) + 4) % 4)
        return NetPiece(rawValue: rawValue << steps | rawValue >> (4 - steps))
    }

    /// As posições diferentes da peça: uma na cruz, duas na reta e quatro nas outras.
    public var positions: [NetPiece] {
        (0..<4).map(turned).reduce(into: []) { list, piece in
            if !list.contains(piece) { list.append(piece) }
        }
    }

    /// O mesmo valor para todas as posições de uma peça.
    public var kind: NetPiece { positions.min { $0.rawValue < $1.rawValue }! }
}

/// O tabuleiro impresso: que peça há em cada casa, sem dizer a posição. Não muda durante a partida.
public struct NetBoard: Hashable, Sendable {
    public let size: GridSize
    /// Linha por linha, cada um na posição de referência de `NetPiece.kind`.
    public let kinds: [NetPiece]

    /// Falha se há casa sem braços ou se o total de braços não é o de uma árvore que passa por todas as casas.
    /// Com esse total, ligar tudo já garante que não há circuito fechado nem ponta solta.
    public init?(size: GridSize, pieces: [NetPiece]) {
        guard pieces.count == size.count, size.count > 1, !pieces.contains([]),
              pieces.reduce(0, { $0 + $1.armCount }) == 2 * (size.count - 1)
        else { return nil }
        self.size = size
        kinds = pieces.map(\.kind)
    }

    /// De onde sai a energia. Só orienta o jogador: qualquer casa daria a mesma vitória.
    public var source: GridPoint { GridPoint(size.rows / 2, size.columns / 2) }
}
