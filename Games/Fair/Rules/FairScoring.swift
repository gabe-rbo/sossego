import CardCore

/// A conta de uma mão: que tipo ela é, quais cartas pontuam e o que cada coisa soma, na ordem.
///
/// "A fila" são as cartas jogadas, na ordem escolhida. A conta segue: o tipo de mão; cada carta que pontua, na
/// ordem da fila (o valor, o enfeite e as prendas, nas vagas da esquerda para a direita); as cartas que ficaram na
/// mão; as prendas que olham a fila inteira, de novo da esquerda para a direita; e a regra do leilão. Por isso um
/// "×" rende mais depois dos "+".
public enum FairScoring {
    // MARK: Cartas

    /// Valor da carta: o número, valete 11, dama 12, rei 13 e ás 15. É o que ela soma em pontos.
    public static func value(_ rank: Rank) -> Int { rank == .ace ? 15 : rank.rawValue }

    /// Ordem no pôquer, com o ás no alto.
    static func height(_ rank: Rank) -> Int { rank == .ace ? 14 : rank.rawValue }

    static func isFace(_ rank: Rank) -> Bool { rank >= .jack }

    private static func suits(_ card: FairCard, in state: FairState) -> Set<Suit> {
        state.has(.wildSeven) && card.card.rank == .seven ? Set(Suit.allCases) : [card.card.suit!]
    }

    /// Os naipes de cada carta da fila: o camaleão copia a vizinha.
    static func lineSuits(_ line: [FairCard], in state: FairState) -> [Set<Suit>] {
        var result = line.map { suits($0, in: state) }
        for (number, card) in line.enumerated() where card.enhancement == .chameleon {
            if number > 0 { result[number] = result[number - 1] }
            else if line.count > 1 { result[number] = result[1] }
        }
        return result
    }

    private static func isRed(_ suits: Set<Suit>) -> Bool { suits.allSatisfy(\.isRed) }
    private static func isBlack(_ suits: Set<Suit>) -> Bool { suits.allSatisfy { !$0.isRed } }

    /// Números seguidos, contando o ás antes do 2.
    static func areNeighbours(_ a: Rank, _ b: Rank) -> Bool {
        let gap = abs(a.rawValue - b.rawValue)
        return gap == 1 || gap == 12
    }

    static func isRising(_ line: [FairCard]) -> Bool {
        line.count >= 3 && zip(line, line.dropFirst()).allSatisfy { height($0.card.rank!) < height($1.card.rank!) }
    }

    // MARK: Que mão é

    /// As posições da fila que formam uma sequência de cinco.
    private static func straight(_ line: [FairCard], in state: FairState) -> [Int]? {
        guard line.count == 5 else { return nil }
        let ranks = Set(line.map { $0.card.rank!.rawValue })
        guard ranks.count == 5 else { return nil }
        // Começos possíveis: 1 a 10; com o carrossel, qualquer um, dando a volta.
        let starts = state.has(.carousel) ? 1...13 : 1...10
        let isStraight = starts.contains { start in
            (0..<5).allSatisfy { ranks.contains((start - 1 + $0) % 13 + 1) }
        }
        return isStraight ? Array(line.indices) : nil
    }

    /// O tipo da mão e as posições da fila que pontuam.
    public static func classify(_ played: [Card], in state: FairState) -> (kind: HandKind, scoring: [Int]) {
        let line = played.compactMap(state.card)
        let suits = lineSuits(line, in: state)
        var groups: [Int: [Int]] = [:]
        for (number, card) in line.enumerated() { groups[height(card.card.rank!), default: []].append(number) }
        let sized = groups.sorted { ($0.value.count, $0.key) > ($1.value.count, $1.key) }.map(\.value)
        let first = sized.first?.count ?? 0, second = sized.count > 1 ? sized[1].count : 0
        let all = Array(line.indices)

        let isFlush = line.count == 5 && Suit.allCases.contains { suit in suits.allSatisfy { $0.contains(suit) } }
        let run = straight(line, in: state)

        if first >= 5 { return (.quints, all) }
        if isFlush, run != nil { return (.straightFlush, all) }
        if first == 4 { return (.quads, sized[0]) }
        if first == 3, second >= 2 { return (.fullHouse, (sized[0] + sized[1]).sorted()) }
        if isFlush { return (.flush, all) }
        if run != nil { return (.straight, all) }
        if first == 3 { return (.trips, sized[0]) }
        if first == 2, second == 2 { return (.twoPair, (sized[0] + sized[1]).sorted()) }

        let needed = state.has(.halfColour) ? 4 : 5
        for red in [true, false] {
            let same = all.filter { number in suits[number].contains { $0.isRed == red } }
            if same.count >= needed { return (.colour, same) }
        }
        if first == 2 { return (.pair, sized[0]) }
        if state.has(.almostEqual) {
            // O par de vizinhas mais alto.
            let byHeight = all.sorted { height(line[$0].card.rank!) > height(line[$1].card.rank!) }
            for (number, a) in byHeight.enumerated() {
                if let b = byHeight.dropFirst(number + 1).first(where: {
                    areNeighbours(line[a].card.rank!, line[$0].card.rank!)
                }) {
                    return (.pair, [a, b].sorted())
                }
            }
        }
        return (.highCard, sized.first ?? [])
    }

    // MARK: A regra do leilão

    /// A carta na posição `number` da fila não conta por causa do leilão.
    static func isSilenced(_ number: Int, of line: [FairCard], suits: [Set<Suit>], in state: FairState) -> Bool {
        switch state.rule {
        case .ladder:
            number > 0 && height(line[number].card.rank!) < height(line[number - 1].card.rank!)
        case .checkers:
            number > 0 && ((isRed(suits[number]) && isRed(suits[number - 1]))
                || (isBlack(suits[number]) && isBlack(suits[number - 1])))
        case .leader: suits[number].isDisjoint(with: suits[0])
        case .shortCounter: number >= 3
        default: false
        }
    }

    // MARK: A conta

    /// Calcula a mão. Não muda nada: o que cresce com a jogada precisa ter crescido antes.
    public static func score(_ played: [Card], in state: FairState) -> Tally {
        let (kind, positions) = classify(played, in: state)
        let line = played.compactMap(state.card)
        let suits = lineSuits(line, in: state)
        let ranks = line.map { $0.card.rank! }
        let heights = ranks.map(height)
        let sum = ranks.reduce(0) { $0 + value($1) }
        let level = state.levels[kind.rawValue]
        let (basePoints, baseMult) = kind.base(level: level)
        var tally = Tally(
            kind: kind, level: level, played: played, scoring: [],
            basePoints: basePoints, baseMult: baseMult, points: basePoints, mult: Double(baseMult))

        func add(_ source: ScoreStep.Source, _ effect: ScoreStep.Effect) {
            switch effect {
            case .points(let value): tally.points += value
            case .mult(let value): tally.mult += value
            case .times(let value): tally.mult *= value
            case .money(let value): tally.money += value
            }
            tally.steps.append(ScoreStep(source: source, effect: effect, points: tally.points, mult: tally.mult))
        }

        let counting = positions.filter { !isSilenced($0, of: line, suits: suits, in: state) }
        tally.scoring = counting.map { played[$0] }
        let trinkets = Array(state.trinkets.enumerated())

        // Carta a carta, na ordem da fila.
        for number in counting {
            let card = line[number], rank = ranks[number], own = suits[number]
            let previous = number > 0 ? ranks[number - 1] : nil
            let isLast = number == line.count - 1, isEnd = number == 0 || isLast

            var times = 1
            let touchesSameSuit = [number - 1, number + 1].contains {
                suits.indices.contains($0) && !suits[$0].isDisjoint(with: own)
            }
            if card.enhancement == .stamp, touchesSameSuit { times += 1 }
            for (_, owned) in trinkets {
                switch owned.kind {
                case .twins where previous == rank: times += 1
                case .filling where (line.count == 3 || line.count == 5) && number == line.count / 2: times += 2
                default: break
                }
            }

            for _ in 0..<times {
                let source = ScoreStep.Source.card(card.card)
                add(source, .points(state.rule == .ceiling ? min(5, value(rank)) : value(rank)))
                switch card.enhancement {
                case .ribbon: add(source, .points(10 * (number + 1)))
                case .glitter where !isLast: add(source, .mult(Double(2 * (line.count - 1 - number))))
                case .mirror where previous != nil: add(source, .points(value(previous!)))
                case .coin where isEnd: add(source, .money(2))
                default: break
                }
                for (slot, owned) in trinkets {
                    let trinket = ScoreStep.Source.trinket(slot)
                    switch owned.kind {
                    case .staircase where previous.map({ heights[number] > height($0) }) == true:
                        add(trinket, .mult(3))
                    case .downhill where previous.map({ heights[number] < height($0) }) == true:
                        add(trinket, .points(25))
                    case .checkedCloth where number > 0
                        && ((isRed(own) && isBlack(suits[number - 1])) || (isBlack(own) && isRed(suits[number - 1]))):
                        add(trinket, .points(18))
                    case .neighbours where previous.map({ areNeighbours($0, rank) }) == true: add(trinket, .mult(5))
                    case .caller where number > 0 && !own.isDisjoint(with: suits[0]): add(trinket, .mult(4))
                    case .farewell where isLast: add(trinket, .points(2 * value(rank)))
                    case .vanguard where number == 0 && line.count > 1 && heights.dropFirst().max()! < heights[0]:
                        add(trinket, .points(70))
                        add(trinket, .mult(4))
                    case .tailLight where isLast && line.count > 1 && heights[number] == heights.min():
                        add(trinket, .mult(12))
                    case .loveNote where own.contains(.hearts)
                        && [number - 1, number + 1].contains(where: {
                            suits.indices.contains($0) && suits[$0].contains(.hearts)
                        }):
                        add(trinket, .mult(5))
                    case .ringToss where own.contains(.spades) && number % 2 == 0: add(trinket, .points(30))
                    case .greasyPole where own.contains(.clubs): add(trinket, .points(6 * (number + 1)))
                    case .fishing where own.contains(.diamonds) && number > 0 && isBlack(suits[number - 1]):
                        add(trinket, .money(2))
                    case .peanutBrittle where (2...6).contains(rank.rawValue) && previous.map(isFace) == true:
                        add(trinket, .mult(12))
                    case .cornQueen where rank == .queen && previous == .king: add(trinket, .times(2.5))
                    case .candyApple where rank == .ace && isLast: add(trinket, .times(2))
                    case .luckySeven where rank == .seven && sum % 2 == 1: add(trinket, .mult(10))
                    default: break
                    }
                }
            }
        }

        // As cartas que ficaram na mão.
        let held = state.hand.filter { !played.contains($0) }.compactMap(state.card)
        let scoringHeights = Set(counting.map { heights[$0] })
        for card in held {
            for (slot, owned) in trinkets {
                let trinket = ScoreStep.Source.trinket(slot)
                switch owned.kind {
                case .savedPlate where scoringHeights.contains(height(card.card.rank!)): add(trinket, .mult(10))
                case .cheerleaders where !suits.isEmpty && !Self.suits(card, in: state).isDisjoint(with: suits[0]):
                    add(trinket, .points(15))
                default: break
                }
            }
        }

        // As prendas que olham a fila inteira.
        let heldHeights = held.map { height($0.card.rank!) }
        let isColoured = kind == .colour || kind == .flush || kind == .straightFlush
        let isOrdered = zip(heights, heights.dropFirst()).allSatisfy { $0 <= $1 }
        for (slot, owned) in trinkets {
            let source = ScoreStep.Source.trinket(slot)
            switch owned.kind {
            case .twentyOne where sum == 21: add(source, .times(4))
            case .roundSum where sum % 10 == 0: add(source, .times(2))
            case .lightWeight where sum <= 20: add(source, .mult(14))
            case .fullPlate where sum >= 50: add(source, .points(80))
            case .primeNumber where isPrime(sum): add(source, .mult(12))
            case .evenSum where sum % 2 == 0: add(source, .points(40))
            case .oddSum where sum % 2 == 1: add(source, .mult(7))
            case .shortHop where line.count >= 4 && heights.max()! - heights.min()! <= 5: add(source, .times(2))
            case .bothEnds where ranks.contains(.two) && ranks.contains(.ace): add(source, .points(100))
            case .bookends where line.count >= 3 && heights.first == heights.last: add(source, .mult(12))
            case .squareDance where (kind == .straight || kind == .straightFlush) && isStepping(ranks):
                add(source, .times(2.5))
            case .twoStep where line.count >= 4 && heights[0] == heights[2] && heights[1] == heights[3]
                && heights[0] != heights[1]:
                add(source, .times(3))
            case .uniform where isColoured && isOrdered: add(source, .points(120))
            case .huddle where (kind == .trips || kind == .fullHouse || kind == .quads)
                && areTogether(counting, heights: heights):
                add(source, .points(60))
                add(source, .mult(6))
            case .redString where isColoured && counting.allSatisfy({ suits[$0].contains(where: \.isRed) }):
                add(source, .mult(12))
            case .nightParty where isColoured && counting.allSatisfy({ suits[$0].contains(where: { !$0.isRed }) }):
                add(source, .points(100))
            case .upTheSleeve where Set(heldHeights).count < heldHeights.count: add(source, .times(1.8))
            case .backRow where !heldHeights.isEmpty && heldHeights.max()! < heights.min()!: add(source, .times(2))
            case .crescendo where state.lastKind.map({ kind > $0 }) == true: add(source, .times(2))
            case .repertoire: add(source, .mult(Double(5 * Set(state.kindsThisRound + [kind]).count)))
            case .halfway where state.score * 2 >= state.target: add(source, .mult(15))
            case .comeback where !state.kindsThisRound.isEmpty && state.score * 4 < state.target: add(source, .times(2.5))
            case .countedCoins where state.money % 2 == 0: add(source, .mult(9))
            case .kitty where state.money < 5: add(source, .times(2))
            case .tip where isRising(line): add(source, .money(1))
            case .embers where owned.counter > 0: add(source, .mult(Double(2 * owned.counter)))
            case .bingoCard where owned.counter != 0: add(source, .points(5 * owned.counter.nonzeroBitCount))
            case .houseRecord where owned.counter > 0: add(source, .mult(Double(3 * owned.counter)))
            case .maypole where owned.counter > 0: add(source, .times(1 + 0.3 * Double(owned.counter)))
            case .vow where owned.counter > 0: add(source, .mult(Double(6 * owned.counter)))
            case .album:
                let kinds = Set(state.deck.compactMap(\.enhancement)).count
                if kinds > 0 { add(source, .mult(Double(4 * kinds))) }
            case .middleStall where slot > 0 && slot < state.trinkets.count - 1: add(source, .times(2))
            case .gate where slot < state.trinkets.count - 1:
                add(source, .mult(Double(4 * (state.trinkets.count - 1 - slot))))
            case .backOfSquare where slot > 0: add(source, .points(20 * slot))
            default: break
            }
        }

        switch state.rule {
        case .weariness where !state.kindsThisRound.isEmpty:
            add(.auction, .times((0..<state.kindsThisRound.count).reduce(1) { value, _ in value * 0.75 }))
        case .highSum where sum > 30: add(.auction, .times(0.5))
        case .smallHands where line.count < 4: add(.auction, .times(0.5))
        default: break
        }
        return tally
    }

    static func isPrime(_ number: Int) -> Bool {
        number > 1 && !(2..<number).contains { $0 * $0 <= number && number % $0 == 0 }
    }

    /// Cada carta um número acima da anterior, ou cada uma um abaixo, dando a volta no treze.
    private static func isStepping(_ ranks: [Rank]) -> Bool {
        let steps = Set(zip(ranks, ranks.dropFirst()).map { ($1.rawValue - $0.rawValue + 13) % 13 })
        return steps == [1] || steps == [12]
    }

    /// Cada grupo de números iguais ocupa lugares seguidos da fila.
    private static func areTogether(_ positions: [Int], heights: [Int]) -> Bool {
        Dictionary(grouping: positions, by: { heights[$0] }).values.allSatisfy { $0.max()! - $0.min()! == $0.count - 1 }
    }
}
