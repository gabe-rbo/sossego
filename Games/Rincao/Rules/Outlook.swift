import Foundation

/// A mesa pelos olhos de um lugar: o que está à vista, a própria mão e o que ele espera da mão dos outros.
///
/// As jogadas candidatas são feitas em cópias disto, sem tocar em nada escondido.
@_spi(Tuning) public struct Outlook {
    var table: RincaoTable
    let me: Int
    var hands: [SIMD8<Float>]
    /// Cartas ainda não jogadas que se esperam de cada um: exatas para `me`, proporcionais para os outros.
    var cards: [SIMD8<Float>]

    var hand: Goods { Goods(values: SIMD8<Int8>(hands[me].rounded(.toNearestOrEven))) }

    /// - Parameter counts: sem contar cartas, a mão dos outros é só um tamanho.
    init(_ view: RincaoRules.Observation, counts: Bool = true) {
        table = view.table
        table.keepsNews = false
        table.news = []
        me = view.seat
        hands = counts ? view.estimates : view.table.handSizes.map { size in
            let even = Float(size) / 5
            return SIMD8(even, even, even, even, even, 0, 0, 0)
        }
        hands[me] = view.hand.floats
        var unseen = SIMD8<Float>.zero
        for card in Card.allCases { unseen[card.rawValue] = Float(card.copies - view.cards[card]) }
        unseen[Card.sieve.rawValue] -= Float(table.sieves.reduce(0, +))
        let mix = unseen / max(1, unseen.sum())
        cards = table.cardCounts.map { mix * Float($0) }
        cards[me] = view.cards.floats
    }

    /// Dentro de uma partida imaginada, em que as mãos já foram sorteadas.
    init(_ state: RincaoState, me: Int) {
        table = state.table
        self.me = me
        hands = state.hands.map(\.floats)
        cards = state.cards.map(\.floats)
    }

    // MARK: Avaliação

    static let featureCount = 32
    typealias Features = InlineArray<32, Float>

    /// Em quantos lançamentos se espera juntar `price`, com `have` na mão, contando o que o armazém troca.
    static func wait(for price: SIMD8<Float>, have: SIMD8<Float>, income: SIMD8<Float>, rates: SIMD8<Float>) -> Float {
        let gap = have - price
        let missing = -pointwiseMin(gap, .zero).sum()
        if missing <= 0 { return 0 }
        // Agora mesmo só valem trocas inteiras.
        if (pointwiseMax(gap, .zero) / rates).rounded(.down).sum() >= missing { return 0.5 }
        func isEnough(_ rolls: Float) -> Bool {
            let later = gap + income * rolls
            return -pointwiseMin(later, .zero).sum() <= (pointwiseMax(later, .zero) / rates).sum()
        }
        var low: Float = 0, high: Float = 80
        guard isEnough(high) else { return high }
        for _ in 0..<7 {
            let middle = (low + high) / 2
            if isEnough(middle) { high = middle } else { low = middle }
        }
        return max(1, high)
    }

    private static let road = Price.road.floats, ranch = Price.ranch.floats, town = Price.town.floats, card = Price.card.floats

    /// O melhor lugar para um rancho novo a cada distância, de zero a três estradas.
    func spots(_ seat: Int) -> InlineArray<4, Float> {
        let terrain = table.terrain
        var best = InlineArray<4, Float>(repeating: 0)
        var seen: UInt128 = 0, frontier: UInt128 = 0
        for corner in table.buildings.indices {
            let building = Int(table.buildings[corner])
            if building >= 0 ? building / 2 == seat : table.hasRoad(seat, at: corner) { frontier |= 1 << UInt128(corner) }
        }
        seen = frontier
        let income = table.income[seat]
        for distance in 0..<4 {
            var next: UInt128 = 0
            var rest = frontier
            while rest != 0 {
                let corner = rest.trailingZeroBitCount
                rest &= rest - 1
                if table.buildings[corner] < 0, table.isOpen(corner) {
                    var worth: Float = 0
                    let tiles = terrain.tilesOfCorner[corner]
                    for slot in 0..<3 where tiles[slot] >= 0 {
                        guard let good = table.lands[tiles[slot]] else { continue }
                        worth += RincaoTable.chance(table.numbers[tiles[slot]]) * (income[good.rawValue] < 2 ? 1.5 : 1)
                    }
                    best[distance] = max(best[distance], worth / 10)
                }
                guard distance < 3 else { continue }
                let edges = terrain.edgesOfCorner[corner], around = terrain.nextToCorner[corner]
                for slot in 0..<3 where edges[slot] >= 0 && table.roads[edges[slot]] < 0 {
                    let bit = UInt128(1) << UInt128(around[slot])
                    guard seen & bit == 0 else { continue }
                    let building = Int(table.buildings[around[slot]])
                    if building >= 0, building / 2 != seat { continue }
                    seen |= bit
                    next |= bit
                }
            }
            frontier = next
        }
        return best
    }

    /// O que só depende do mapa, e não das mãos. É a parte cara, guardada quando só as mãos mudam.
    struct Ground {
        var flow: SIMD8<Float>
        var spots: InlineArray<4, Float>
        var fixed: Features
    }

    func ground(_ seat: Int) -> Ground {
        let table = table, rates = table.rates[seat]
        var f = Features(repeating: 0)
        // O Saci não fica para sempre: o terreno dele conta um terço.
        var income = table.income[seat]
        if table.numbers[table.saci] > 0, let good = table.lands[table.saci] {
            let ring = table.terrain.cornersOfTile[table.saci]
            for index in 0..<6 where table.buildings[ring[index]] >= 0 && Int(table.buildings[ring[index]]) / 2 == seat {
                income[good.rawValue] -= RincaoTable.chance(table.numbers[table.saci]) * 0.67 * Float(1 + table.buildings[ring[index]] % 2)
            }
        }
        let flow = income / 36
        func fromScratch(_ price: SIMD8<Float>) -> Float { exp(-Self.wait(for: price, have: .zero, income: flow, rates: rates) / 25) }
        f[2] = income.sum() / 20
        for good in 0..<5 { f[3 + good] = (max(0, income[good]) / 5).squareRoot() }
        let spots = table.ranchCount[seat] < Supply.ranches ? spots(seat) : .init(repeating: 0)
        f[12] = fromScratch(Self.ranch)
        f[13] = fromScratch(Self.town)
        f[14] = fromScratch(Self.card)
        f[15] = fromScratch(Self.road)
        // Espaço para crescer, mesmo sem pagar já.
        f[16] = max(spots[0], max(spots[1] * 0.8, max(spots[2] * 0.6, spots[3] * 0.4)))
        f[17] = (spots[0] > 0 ? 1 : 0) + (spots[1] > 0 ? 0.6 : 0) + (spots[2] > 0 ? 0.3 : 0)
        f[20] = table.longRoadHolder == seat ? 1 : 0
        var rival = 0
        for other in table.seats where other != seat { rival = max(rival, table.roadLengths[other]) }
        let length = table.roadLengths[seat]
        f[21] = length >= 3 ? Float(max(-3, min(3, length - max(rival, 4)))) / 3 : -1
        f[26] = (income * (4 - rates)).sum() / 20
        f[30] = Float((seat - table.turn + table.options.players) % table.options.players) / 4
        f[31] = f[12] * f[13]
        return Ground(flow: flow, spots: spots, fixed: f)
    }

    func features(_ seat: Int, _ ground: Ground) -> Features {
        let table = table, spots = ground.spots
        var f = ground.fixed
        let target = Float(table.options.target)
        let points = Float(table.points(seat)) + cards[seat][Card.feast.rawValue]
        let left = max(0, target - points)
        let hand = hands[seat], rates = table.rates[seat]
        func now(_ price: SIMD8<Float>) -> Float { Self.wait(for: price, have: hand, income: ground.flow, rates: rates) }
        f[0] = points / 10
        f[1] = 1 / (1 + left)
        var soonest: Float = 0, best: Float = 0
        for distance in 0..<4 where spots[distance] > 0 {
            let haste = exp(-now(Self.ranch + Self.road * Float(distance)) / 12)
            soonest = max(soonest, haste)
            best = max(best, haste * spots[distance])
        }
        f[8] = soonest
        f[9] = best
        let nextTown = table.townCount[seat] < Supply.towns && table.ranchCount[seat] > 0 ? exp(-now(Self.town) / 12) : 0
        f[10] = nextTown
        let nextCard = table.deckCount > 0 ? exp(-now(Self.card) / 12) : 0
        f[11] = nextCard
        let size = hand.sum(), limit = Float(table.options.handLimit)
        f[18] = min(size, 8) / 8
        f[19] = limit > 0 ? max(0, size - limit) / 4 : 0
        var rivalSieves: Float = 0
        for other in table.seats where other != seat { rivalSieves = max(rivalSieves, Float(table.sieves[other])) }
        f[22] = table.sieveHolder == seat ? 1 : 0
        let sieves = Float(table.sieves[seat]) + 0.8 * cards[seat][Card.sieve.rawValue]
        f[23] = max(-3, min(3, sieves - max(rivalSieves, 2))) / 3
        f[24] = cards[seat][Card.sieve.rawValue]
        f[25] = cards[seat][Card.roadwork.rawValue] + cards[seat][Card.plenty.rawValue] + cards[seat][Card.broker.rawValue]
        // Perto do fim, o que falta para o próximo ponto pesa mais.
        let nextPoint = max(best > 0 ? soonest : 0, max(nextTown, nextCard * 0.3))
        f[27] = nextPoint / (1 + left)
        f[28] = left <= 1 ? 1 : 0
        f[29] = left <= 1 ? nextPoint : 0
        return f
    }

    func features(_ seat: Int) -> Features { features(seat, ground(seat)) }

    static func score(_ features: Features, _ weights: [Float]) -> Float {
        var sum: Float = 0
        weights.withUnsafeBufferPointer { weights in
            for index in 0..<featureCount { sum += features[index] * weights[index] }
        }
        return sum
    }

    /// Chance de `me` vencer a partida.
    func chance(_ weights: RincaoWeights) -> Float { chances(weights)[me] }

    func chances(_ weights: RincaoWeights) -> [Float] {
        let list = table.isFounding ? weights.opening : weights.game
        return settled ?? Self.shares(table.seats.map { Self.score(features($0), list) })
    }

    /// Certeza de quem venceu, se já dá para saber.
    var settled: [Float]? {
        if case .over(let winner) = table.phase { return table.seats.map { $0 == winner ? 1 : 0 } }
        guard table.turn == me, Float(table.points(me)) + cards[me][Card.feast.rawValue] >= Float(table.options.target) else { return nil }
        return table.seats.map { $0 == me ? 1 : 0 }
    }

    static func shares(_ scores: [Float]) -> [Float] {
        let top = scores.max()!
        let powers = scores.map { exp($0 - top) }
        let sum = powers.reduce(0, +)
        return powers.map { $0 / sum }
    }
}

/// Avalia muitas mudanças só de mãos sobre a mesma mesa, sem refazer a parte do mapa.
struct HandScorer {
    let view: Outlook
    let weights: [Float]
    let grounds: [Outlook.Ground]
    let scores: [Float]
    let now: [Float]

    init(_ view: Outlook, _ weights: RincaoWeights) {
        self.view = view
        let list = view.table.isFounding ? weights.opening : weights.game
        self.weights = list
        let grounds = view.table.seats.map(view.ground)
        self.grounds = grounds
        scores = view.table.seats.map { Outlook.score(view.features($0, grounds[$0]), list) }
        now = Outlook.shares(scores)
    }

    /// As chances se a mão de alguns lugares for outra.
    func chances(_ changes: [(seat: Int, hand: SIMD8<Float>)]) -> [Float] {
        var next = view, scores = scores
        for change in changes { next.hands[change.seat] = pointwiseMax(change.hand, .zero) }
        for change in changes { scores[change.seat] = Outlook.score(next.features(change.seat, grounds[change.seat]), weights) }
        return Outlook.shares(scores)
    }
}

/// Pesos da avaliação. Saíram de um ajuste a dezenas de milhares de partidas do computador contra ele mesmo.
@_spi(Tuning) public struct RincaoWeights: Sendable {
    public var opening: [Float]
    public var game: [Float]

    public init(opening: [Float], game: [Float]) {
        self.opening = opening
        self.game = game
    }

    /// Ajustados com dez mil partidas entre versões anteriores, para não se especializarem em uma só.
    public static let trained = RincaoWeights(
        opening: [
            -3.735, -0.392, 0.418, -0.247, -0.094, 0.113, 0.125, 0.153,
            0.788, 0.828, 0.668, -0.072, -0.292, -0.328, 0.494, 0.41,
            -0.467, 0.065, -2.176, 0, 0, 0, 0, 0,
            0, 0, -0.367, -0.285, 0, 0, -0.045, 2.432,
        ],
        game: [
            4.564, 3.008, -0.328, 0.326, 0.418, 0.541, 0.564, 0.427,
            -0.327, 0.541, 0.332, 0.549, -0.041, 0.547, 1.156, 0.195,
            -0.104, 0.303, 0.124, 0.006, -0.99, 0.373, -0.848, 0.529,
            0.302, 0.325, 0.078, 2.369, -0.336, 0.403, -0.189, 0.699,
        ])
}

extension Outlook {
    /// As medidas de cada lugar em uma posição, para o ajuste dos pesos.
    public static func measures(_ view: RincaoRules.Observation) -> [[Float]] {
        let outlook = Outlook(view)
        return outlook.table.seats.map { seat in
            let features = outlook.features(seat)
            return (0..<featureCount).map { features[$0] }
        }
    }
}
