import CardCore

/// Encaixa até dez cartas em jogos: trincas e quadras de naipes diferentes e sequências de um naipe, com no
/// máximo um curinga cada.
///
/// Basta olhar jogos de 3, 4 e 5 cartas, porque uma sequência maior se divide em menores. Bater com nove é
/// 3+3+3 ou 4+5; com dez, 3+3+4 ou 5+5.
struct CachetaSolver {
    struct Slot: Hashable {
        let suit: Int
        /// De 1 (ás) a 13 (rei).
        let rank: Int
        /// Pode substituir outra carta.
        let isWild: Bool

        /// Carta comum: naipe e valor. Serve de índice de 0 a 51.
        var type: Int { suit * 13 + rank - 1 }

        static let jokerSuit = 4
        var isJoker: Bool { suit == Self.jokerSuit }

        init(suit: Int, rank: Int, isWild: Bool) { (self.suit, self.rank, self.isWild) = (suit, rank, isWild) }

        /// O coringa impresso fica no índice 52 e não vale como carta comum.
        init(_ card: Card, isWild: Bool) {
            self.init(suit: card.suit?.rawValue ?? Self.jokerSuit, rank: card.rank?.rawValue ?? 1, isWild: isWild)
        }
    }

    static let targets9 = [[3, 3, 3], [4, 5]], targets10 = [[3, 3, 4], [5, 5]]

    private let count: Int
    /// Para cada conjunto de cartas, os tamanhos de jogo que ele pode começar: bit 0 é o 3, bit 1 o 4 e bit 2 o 5.
    private let sizes: [UInt8]

    /// `repeatsSuits`: a trinca aceita duas cartas do mesmo naipe.
    init(_ cards: [Slot], repeatsSuits: Bool = false) {
        count = cards.count
        let total = 1 << count
        sizes = [UInt8](unsafeUninitializedCapacity: total) { buffer, initialized in
            Self.fill(buffer, cards, repeatsSuits)
            initialized = total
        }
    }

    /// Quantas cartas faltam trocar para bater com nove. Zero: já bate.
    static func distance(_ cards: [Slot], repeatsSuits: Bool = false) -> Int {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 1 << cards.count) { buffer in
            fill(buffer, cards, repeatsSuits)
            return distance(buffer, count: cards.count)
        }
    }

    // MARK: Conjuntos que combinam

    private static func fill(_ sizes: UnsafeMutableBufferPointer<UInt8>, _ cards: [Slot], _ repeatsSuits: Bool) {
        precondition(cards.count <= 10)
        let total = 1 << cards.count
        let wilds = cards.indices.reduce(0) { cards[$1].isWild ? $0 | 1 << $1 : $0 }
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: total) { plain in
            withUnsafeTemporaryAllocation(of: UInt32.self, capacity: total) { contents in
                // Nenhuma carta: um curinga sozinho pode começar qualquer jogo.
                (sizes[0], plain[0], contents[0]) = (0, 0b111, 0)
                for mask in 1..<total {
                    let held = mask.nonzeroBitCount
                    guard held <= 5 else {
                        (sizes[mask], plain[mask]) = (0, 0)
                        continue
                    }
                    let rest = mask & (mask - 1)
                    plain[mask] = 0
                    if plain[rest] != 0, !cards[mask.trailingZeroBitCount].isJoker {
                        // Valores nos bits de 1 a 14, com o ás nas duas pontas, e naipes a partir do 16.
                        let card = cards[mask.trailingZeroBitCount]
                        let rank: UInt32 = card.rank == 1 ? 1 << 1 | 1 << 14 : 1 << UInt32(card.rank)
                        let suit: UInt32 = 1 << UInt32(16 + card.suit), before = contents[rest]
                        contents[mask] = before | rank | suit
                        if rest == 0 {
                            plain[mask] = 0b111
                        } else if before & 0xFFFF == rank {
                            if repeatsSuits {
                                plain[mask] = held <= 3 ? 0b111 : held == 4 ? 0b110 : 0b100
                            } else if before & suit == 0 {
                                plain[mask] = held <= 3 ? 0b11 : 0b10
                            }
                        } else if before & 0xF0000 == suit, before & rank == 0,
                                  // Duas cartas iguais, que a trinca aceita, não cabem em uma sequência.
                                  (contents[mask] & 0x3FFE).nonzeroBitCount == held {
                            plain[mask] = runSizes(contents[mask] & 0xFFFF)
                        }
                    }
                    // Uma das cartas como curinga, no lugar de uma que falta.
                    var value = plain[mask], bits = mask & wilds
                    let atLeast: UInt8 = held <= 3 ? 0b111 : held == 4 ? 0b110 : 0b100
                    while bits != 0 {
                        value |= plain[mask & ~(bits & -bits)] & atLeast
                        bits &= bits - 1
                    }
                    sizes[mask] = value
                }
            }
        }
    }

    /// Tamanhos das sequências que cobrem estes valores.
    private static func runSizes(_ ranks: UInt32) -> UInt8 {
        func span(_ ranks: UInt32) -> Int { 32 - ranks.leadingZeroBitCount - ranks.trailingZeroBitCount }
        // O ás fica antes do dois ou depois do rei.
        let length = ranks & 2 == 0 ? span(ranks) : min(span(ranks & ~(1 << 14)), span(ranks & ~2))
        return length <= 3 ? 0b111 : length == 4 ? 0b110 : length == 5 ? 0b100 : 0
    }

    // MARK: Distância

    private static func distance(_ sizes: UnsafeMutableBufferPointer<UInt8>, count: Int) -> Int {
        let total = 1 << count, full = total - 1
        return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 2 * total) { most in
            // Jogos de 3 cartas separados por quantas já se tem, e o máximo dentro de cada conjunto.
            withUnsafeTemporaryAllocation(of: Int.self, capacity: 3 * 128) { threes in
                var counts = (0, 0, 0)
                (most[0], most[total]) = (0, 0)
                for mask in 1..<total {
                    let held = mask.nonzeroBitCount
                    var three: UInt8 = 0, four: UInt8 = 0
                    if held <= 3, sizes[mask] & 1 != 0 {
                        three = UInt8(held)
                        switch held {
                        case 3: threes[counts.2] = mask; counts.2 += 1
                        case 2: threes[128 + counts.1] = mask; counts.1 += 1
                        default: threes[256 + counts.0] = mask; counts.0 += 1
                        }
                    }
                    if held <= 4, sizes[mask] & 2 != 0 { four = UInt8(held) }
                    var bits = mask
                    while bits != 0 {
                        let smaller = mask & ~(bits & -bits)
                        three = max(three, most[smaller])
                        four = max(four, most[total + smaller])
                        bits &= bits - 1
                    }
                    (most[mask], most[total + mask]) = (three, four)
                }
                // 4+5.
                var best = 0
                for mask in 1..<total where sizes[mask] & 4 != 0 {
                    best = max(best, mask.nonzeroBitCount + Int(most[total + (full & ~mask)]))
                }
                // 3+3+3, com o primeiro jogo tendo pelo menos tantas cartas quanto os outros.
                for (start, end, held) in [(0, counts.2, 3), (128, 128 + counts.1, 2), (256, 256 + counts.0, 1)] {
                    guard held * 3 > best else { break }
                    for index in start..<end {
                        let first = threes[index], left = full & ~first
                        if held + 2 * Int(most[left]) <= best { continue }
                        for (from, to, second) in [(index + 1, end, held)] + (held == 3 ? [(128, 128 + counts.1, 2), (256, 256 + counts.0, 1)]
                            : held == 2 ? [(256, 256 + counts.0, 1)] : []) {
                            guard held + 2 * second > best else { break }
                            for other in from..<max(from, to) where threes[other] & first == 0 {
                                best = max(best, held + second + min(second, Int(most[left & ~threes[other]])))
                            }
                        }
                    }
                }
                return 9 - best
            }
        }
    }

    // MARK: Jogos completos

    /// Os jogos já prontos que juntos usam mais cartas.
    func readyMelds() -> [Int] {
        let ready = sizes.indices.filter { mask in
            (3...5).contains(mask.nonzeroBitCount) && sizes[mask] >> UInt8(mask.nonzeroBitCount - 3) & 1 == 1
        }
        func search(_ free: Int, from start: Int) -> [Int] {
            var best: [Int] = [], covered = 0
            for index in start..<ready.count where ready[index] & ~free == 0 {
                let melds = [ready[index]] + search(free & ~ready[index], from: index + 1)
                let count = melds.reduce(0) { $0 + $1.nonzeroBitCount }
                if count > covered { (best, covered) = (melds, count) }
            }
            return best
        }
        return search((1 << count) - 1, from: 0)
    }

    /// Reparte todas as cartas de `mask` em jogos completos dos tamanhos pedidos, ou devolve `nil`.
    func partition(_ mask: Int, into targets: some Collection<Int>) -> [Int]? {
        guard let size = targets.first else { return mask == 0 ? [] : nil }
        var sub = mask
        while sub != 0 {
            if sub.nonzeroBitCount == size, sizes[sub] >> UInt8(size - 3) & 1 == 1, let rest = partition(mask & ~sub, into: targets.dropFirst()) {
                return [sub] + rest
            }
            sub = (sub - 1) & mask
        }
        return nil
    }
}

/// Uma mão que bate: os jogos e, se sobrou, a carta que vai para o lixo.
public struct CachetaWin: Codable, Equatable, Sendable {
    public let melds: [[Card]]
    public let spare: Card?

    public var usesTen: Bool { spare == nil }

    /// A melhor batida com estas dez cartas: as dez, se der; senão nove. `isWild` diz quais ainda são curingas.
    static func find(_ cards: [Card], repeatsSuits: Bool = false, isWild: (Card) -> Bool) -> CachetaWin? {
        guard cards.count == 10 else { return nil }
        let slots = cards.map { CachetaSolver.Slot($0, isWild: isWild($0)) }
        guard CachetaSolver.distance(slots, repeatsSuits: repeatsSuits) == 0 else { return nil }
        let solver = CachetaSolver(slots, repeatsSuits: repeatsSuits)
        let full = (1 << 10) - 1
        func melds(_ mask: Int, _ targets: [[Int]]) -> [[Card]]? {
            targets.lazy.compactMap { solver.partition(mask, into: $0) }.first.map { groups in
                groups.map { group in arrange(cards.indices.filter { group >> $0 & 1 == 1 }.map { (cards[$0], slots[$0].isWild) }) }
            }
        }
        if let melds = melds(full, CachetaSolver.targets10) { return CachetaWin(melds: melds, spare: nil) }
        // De preferência não se joga fora um curinga.
        for index in cards.indices.sorted(by: { !slots[$0].isWild && slots[$1].isWild }) {
            if let melds = melds(full & ~(1 << index), CachetaSolver.targets9) {
                return CachetaWin(melds: melds, spare: cards[index])
            }
        }
        return nil
    }

    /// Põe as cartas de um jogo na ordem de leitura, com o curinga no lugar que ele ocupa.
    static func arrange(_ cards: [(card: Card, isWild: Bool)]) -> [Card] {
        let plain = cards.map(\.card)
        // Primeiro sem usar curinga; depois com cada um deles no papel.
        for wild in [nil] + cards.filter(\.isWild).map({ Optional($0.card) }) {
            let naturals = plain.filter { $0 != wild }
            if Set(naturals.map(\.rank)).count == 1 {
                return naturals.sorted { $0.suit!.rawValue < $1.suit!.rawValue } + (wild.map { [$0] } ?? [])
            }
            guard Set(naturals.map(\.suit)).count == 1, Set(naturals.map(\.rank)).count == naturals.count else { continue }
            for ace in [1, 14] {
                func position(_ card: Card) -> Int { card.rank == .ace ? ace : card.rank!.rawValue }
                var ordered = naturals.sorted { position($0) < position($1) }
                let low = position(ordered.first!), high = position(ordered.last!)
                if high - low + 1 == naturals.count {
                    if let wild { ordered.insert(wild, at: high < 14 ? ordered.count : 0) }
                    return ordered
                }
                if let wild, high - low + 1 == plain.count {
                    let gap = ordered.indices.dropFirst().first { position(ordered[$0]) - position(ordered[$0 - 1]) == 2 }!
                    ordered.insert(wild, at: gap)
                    return ordered
                }
            }
        }
        return plain
    }
}
