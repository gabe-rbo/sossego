import CardCore

/// Procura jogos possíveis em um punhado de cartas.
enum MeldFinder {
    /// Jogos novos que dá para montar, sem repetir os que só trocam uma carta pela igual do outro baralho.
    /// Com `using`, só os que contêm essa carta.
    static func newMelds(in cards: [Card], options: BuracoOptions, using required: Card? = nil) -> [[Card]] {
        // A carta exigida vem primeiro para ser a escolhida entre duas iguais.
        let cards = required.map { top in [top] + cards.filter { $0 != top } } ?? cards
        var bySlot = [Card?](repeating: nil, count: 4 * 15)
        var secondAce = [Card?](repeating: nil, count: 4)
        var byRank = [[Card]](repeating: [], count: 14)
        var jokers: [Card] = [], twos: [Card] = []
        for card in cards {
            guard let rank = card.rank, let suit = card.suit else { jokers.append(card); continue }
            byRank[rank.rawValue].append(card)
            if rank == .two { twos.append(card) }
            let slot = suit.rawValue * 15 + rank.rawValue
            if bySlot[slot] == nil { bySlot[slot] = card } else if rank == .ace { secondAce[suit.rawValue] = card }
        }
        var found: [[Card]] = []
        func add(_ group: [Card]) {
            if let required, !group.contains(required) { return }
            found.append(group)
        }
        /// Curinga mais barato que não está no grupo: 2 de outro naipe, 2 do naipe, coringa.
        func wild(for suit: Suit?, avoiding group: [Card]) -> [Card] {
            var choices: [Card] = []
            if let two = twos.first(where: { $0.suit != suit && !group.contains($0) }) { choices.append(two) }
            else if let two = twos.first(where: { !group.contains($0) }) { choices.append(two) }
            if let joker = jokers.first { choices.append(joker) }
            if let required, required.isJoker || required.rank == .two, !choices.contains(required) {
                choices.append(required)
            }
            return choices
        }

        for suit in Suit.allCases {
            let base = suit.rawValue * 15
            bySlot[base + 14] = secondAce[suit.rawValue] ?? bySlot[base + 1]
            for low in 1...12 {
                var group: [Card] = [], gap = 0
                for position in low...14 {
                    let card = bySlot[base + position]
                    if let card, !group.contains(card) {
                        group.append(card)
                    } else {
                        gap += 1
                        if gap > 1 || position == low { break }
                    }
                    let length = position - low + 1
                    guard length >= 3 else { continue }
                    if gap == 0 {
                        add(group)
                    } else if card != nil {
                        // Curinga no meio. Na ponta ele só importa quando completa três cartas.
                        for filler in wild(for: suit, avoiding: group) { add(group + [filler]) }
                    }
                }
            }
            for low in 1...13 {
                guard let a = bySlot[base + low], let b = bySlot[base + low + 1], a != b else { continue }
                for filler in wild(for: suit, avoiding: [a, b]) { add([a, b, filler]) }
            }
        }
        for rank in Rank.allCases where options.sets.allows(rank) {
            let group = byRank[rank.rawValue]
            guard group.count >= 2 else { continue }
            if group.count >= 3 {
                add(group)
                if group.count > 3 { add(Array(group.prefix(3))) }
            }
            for filler in wild(for: nil, avoiding: group) { add(group + [filler]) }
        }
        // Todos os 2, ou só três deles. O exigido, se é um 2, é o primeiro da lista.
        if options.twosFormSets, twos.count >= 3 {
            add(twos)
            if twos.count > 3 { add(Array(twos.prefix(3))) }
        }
        return found
    }
}
