import SuiteCore

/// Duas ilhas que se veem em linha reta, sem outra no meio. É por onde podem passar pontes.
public struct BridgesLink: Hashable, Sendable {
    /// A de cima ou a da esquerda.
    public let start: GridPoint
    public let end: GridPoint

    public var isHorizontal: Bool { start.row == end.row }

    /// As casas de água entre as duas ilhas.
    public var water: [GridPoint] { start.path(to: end).dropLast() }

    public func other(than island: GridPoint) -> GridPoint { island == start ? end : start }
}

/// O tabuleiro impresso: onde ficam as ilhas e quantas pontes cada uma pede. Não muda durante a partida.
public struct BridgesBoard: Sendable {
    public let size: GridSize
    /// Linha por linha: o número da ilha, ou 0 na água.
    public let counts: [Int]
    /// Em ordem de leitura.
    public let islands: [GridPoint]
    /// Todas as ligações possíveis, em uma ordem fixa: por ilha, primeiro à direita e depois abaixo.
    public let links: [BridgesLink]
    /// Para cada ligação, as que passam por cima dela.
    public let crossings: [[Int]]
    /// Para cada casa e direção, a ligação que sai dali: `exits[casa * 4 + direção]`, ou -1.
    private let exits: [Int]

    /// Falha se a quantidade de casas não bate com o tamanho, se há número fora de 0 a 8 ou menos de duas ilhas.
    public init?(size: GridSize, counts: [Int]) {
        guard counts.count == size.count, counts.allSatisfy((0...8).contains) else { return nil }
        let islands = size.points.filter { counts[size.index($0)] > 0 }
        guard islands.count > 1 else { return nil }

        var links: [BridgesLink] = []
        var exits = Array(repeating: -1, count: size.count * 4)
        for island in islands {
            for direction in [GridDirection.right, .down] {
                var next = island.moved(direction)
                while size.contains(next), counts[size.index(next)] == 0 { next = next.moved(direction) }
                guard size.contains(next) else { continue }
                exits[size.index(island) * 4 + direction.rawValue] = links.count
                exits[size.index(next) * 4 + direction.opposite.rawValue] = links.count
                links.append(BridgesLink(start: island, end: next))
            }
        }
        crossings = links.map { link in
            links.indices.filter { index in
                let other = links[index]
                guard link.isHorizontal != other.isHorizontal else { return false }
                let (across, down) = link.isHorizontal ? (link, other) : (other, link)
                return down.start.row < across.start.row && across.start.row < down.end.row
                    && across.start.column < down.start.column && down.start.column < across.end.column
            }
        }
        self.size = size
        self.counts = counts
        self.islands = islands
        self.links = links
        self.exits = exits
    }

    /// Lê uma linha de texto por fileira: `.` é água, `1` a `8` são ilhas.
    public init?(rows: [String]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        let counts = rows.joined().compactMap { symbol -> Int? in
            symbol == "." ? 0 : symbol.isASCII && symbol != "0" ? symbol.wholeNumberValue : nil
        }
        self.init(size: GridSize(rows: rows.count, columns: columns), counts: counts)
    }

    /// O inverso de `init(rows:)`.
    public var rows: [String] {
        (0..<size.rows).map { row in
            counts[row * size.columns ..< (row + 1) * size.columns].map { $0 == 0 ? "." : String($0) }.joined()
        }
    }

    /// O número da ilha, ou `nil` na água.
    public func count(at p: GridPoint) -> Int? {
        guard size.contains(p) else { return nil }
        let count = counts[size.index(p)]
        return count == 0 ? nil : count
    }

    /// A ligação que sai de uma ilha em uma direção, como índice em `links`.
    public func link(from island: GridPoint, _ direction: GridDirection) -> Int? {
        guard size.contains(island) else { return nil }
        let index = exits[size.index(island) * 4 + direction.rawValue]
        return index < 0 ? nil : index
    }

    /// As ligações de uma ilha, no sentido horário a partir de cima.
    public func links(of island: GridPoint) -> [Int] { GridDirection.allCases.compactMap { link(from: island, $0) } }
}

/// O resto sai do tamanho e dos números.
extension BridgesBoard: Hashable {
    public static func == (a: Self, b: Self) -> Bool { a.size == b.size && a.counts == b.counts }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(size)
        hasher.combine(counts)
    }
}

/// Salvo como texto, uma linha por fileira. Um arquivo inválido é recusado ao abrir.
extension BridgesBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = BridgesBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Pontes inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
