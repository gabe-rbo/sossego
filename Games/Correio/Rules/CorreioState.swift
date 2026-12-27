import SuiteCore

extension CorreioRules {
    public enum Phase: Codable, Equatable, Sendable {
        case play
        /// A rodada acabou e todos mostram as cartas.
        case roundOver
        case over
    }

    /// As cartas são os números de `Guest`; 0 é nenhuma.
    public struct State: Codable, Equatable, Sendable {
        /// Uma carta que quem olha não pode ver.
        static let unknown: Int8 = 9

        public let options: CorreioOptions
        var random: SeededGenerator
        var deck: [Int8] = []
        /// A carta que sai escondida no começo da rodada.
        var aside: Int8 = 0
        /// As que saem à vista, com dois jogadores.
        var open: [Int8] = []
        /// A carta de cada um. Zero: está fora da rodada.
        var hands: [Int8] = []
        /// A carta que quem está na vez acabou de comprar.
        var drawn: Int8 = 0
        public internal(set) var turn = 0
        public internal(set) var phase: Phase = .play
        /// Quem está protegido até jogar de novo.
        var protected: [Bool] = []
        /// Descartes de cada um, em ordem.
        var discards: [[Int8]] = []
        var totals: [Int] = []
        /// Quantas cartas de cada número já se viram.
        var seen: [Int8] = []
        /// `olho * lugares + dono`: a carta que `olho` sabe que `dono` tem. Zero: não sabe.
        var known: [Int8] = []
        /// Números que a mesa sabe que cada um não tem, em bits.
        var excluded: [UInt16] = []
        /// O último número que cada um jogou por escolha, enquanto a carta que guardou for a mesma.
        var tell: [Int8] = []
        public internal(set) var wins: [Int]
        public internal(set) var round = 0
        /// Quem venceu a rodada que acabou.
        public internal(set) var roundWinners: [Int] = []
        var keepsLog = true
        public internal(set) var log: [CorreioEvent] = []

        // MARK: Consulta

        public var players: Int { hands.count }
        public func isIn(_ seat: Int) -> Bool { hands[seat] != 0 }
        public func isProtected(_ seat: Int) -> Bool { protected[seat] }
        public var deckCount: Int { deck.count }
        public func guest(of seat: Int) -> Guest? { Guest(rawValue: Int(hands[seat])) }
        public var drawnGuest: Guest? { Guest(rawValue: Int(drawn)) }
        public var openGuests: [Guest] { open.compactMap { Guest(rawValue: Int($0)) } }
        public var asideGuest: Guest? { Guest(rawValue: Int(aside)) }
        public func discardedGuests(of seat: Int) -> [Guest] { discards[seat].compactMap { Guest(rawValue: Int($0)) } }
        public func seenCount(of guest: Guest) -> Int { Int(seen[guest.rawValue]) }
        /// A carta que um lugar viu na mão de outro e que ainda está lá.
        public func known(by seat: Int, of owner: Int) -> Guest? { Guest(rawValue: Int(known[seat * players + owner])) }

        /// Quem pode ser escolhido por uma carta. A dança também serve para si mesmo.
        public func targets(of guest: Guest) -> [Int] {
            guard guest.needsTarget else { return [] }
            return hands.indices.filter {
                isIn($0) && ($0 == turn ? guest == .dancer : !protected[$0])
            }
        }

        // MARK: Rodada

        mutating func deal(from starter: Int) {
            round += 1
            let count = options.players
            deck = random.shuffled(Guest.allCases.flatMap { Array(repeating: Int8($0.rawValue), count: $0.copies) })
            aside = deck.removeLast()
            open = []
            seen = Array(repeating: 0, count: 10)
            if count == 2, options.opensThree {
                for _ in 0..<3 { open.append(deck.removeLast()) }
                for card in open { seen[Int(card)] += 1 }
            }
            hands = (0..<count).map { _ in deck.removeLast() }
            protected = Array(repeating: false, count: count)
            discards = Array(repeating: [], count: count)
            totals = Array(repeating: 0, count: count)
            known = Array(repeating: 0, count: count * count)
            excluded = Array(repeating: 0, count: count)
            tell = Array(repeating: 0, count: count)
            roundWinners = []
            log = []
            phase = .play
            turn = starter
            draw()
        }

        private mutating func draw() {
            protected[turn] = false
            drawn = deck.removeLast()
        }

        mutating func apply(_ move: Move) -> Bool {
            switch (move, phase) {
            case (.nextRound, .roundOver):
                deal(from: roundWinners.first ?? 0)
                return true
            case (.play(let guest, let target, let guess), .play):
                guard allows(guest, target, guess) else { return false }
                play(guest, target, guess)
                return true
            default: return false
            }
        }

        private func allows(_ guest: Guest, _ target: Int?, _ guess: Guest?) -> Bool {
            let card = Int8(guest.rawValue)
            guard card == drawn || card == hands[turn] else { return false }
            let other = card == drawn ? hands[turn] : drawn
            // A noiva foge quando fica com quem pode levá-la.
            if other == 7, card == 5 || card == 6 { return false }
            let choices = targets(of: guest)
            guard choices.isEmpty ? target == nil : target.map(choices.contains) ?? false else { return false }
            return guest == .gossip && target != nil ? guess != nil && guess != .gossip : guess == nil
        }

        private mutating func play(_ guest: Guest, _ target: Int?, _ guess: Guest?) {
            let me = turn, card = Int8(guest.rawValue)
            // Quem está de fora não sabe se saiu a carta guardada ou a comprada. Só tem certeza de que foi a comprada
            // se sabia que a guardada era outra.
            if excluded[me] & (1 << UInt16(card)) == 0 { excluded[me] = 0 }
            for eye in 0..<players where known[eye * players + me] == card { known[eye * players + me] = 0 }
            if card != drawn { hands[me] = drawn }
            drawn = 0
            tell[me] = card
            if card == 5 || card == 6 { excluded[me] |= 1 << 7 }
            show(card, of: me)
            write(.played(me, guest, target: target, guess: guess))
            switch guest {
            case .gossip:
                if let target, let guess {
                    let right = hands[target] == Int8(guess.rawValue)
                    write(.guessed(right: right))
                    if right { fall(target) } else { excluded[target] |= 1 << UInt16(guess.rawValue) }
                }
            case .neighbor:
                if let target { known[me * players + target] = hands[target] }
            case .bully:
                if let target { compare(me, target) }
            case .godmother: protected[me] = true
            case .dancer:
                if let target { redraw(target) }
            case .courier:
                if let target { swap(me, target) }
            case .bride: break
            case .crush: fall(me)
            }
            finishTurn()
        }

        /// A mão deste lugar mudou: ninguém mais a conhece.
        private mutating func forget(_ seat: Int) {
            for eye in 0..<players { known[eye * players + seat] = 0 }
        }

        private mutating func show(_ card: Int8, of seat: Int) {
            seen[Int(card)] += 1
            totals[seat] += Int(card)
            if keepsLog { discards[seat].append(card) }
        }

        private mutating func compare(_ me: Int, _ other: Int) {
            let mine = hands[me], theirs = hands[other]
            known[me * players + other] = theirs
            known[other * players + me] = mine
            guard mine != theirs else { return write(.compared(loser: nil)) }
            let loser = mine < theirs ? me : other, winner = mine < theirs ? other : me
            write(.compared(loser: loser))
            // Quem ficou tem uma carta maior que a que caiu.
            excluded[winner] |= (1 << (UInt16(hands[loser]) + 1)) - 1
            fall(loser)
        }

        private mutating func redraw(_ target: Int) {
            let card = hands[target]
            guard card != 8 else { return fall(target) }
            write(.discarded(target, Guest(rawValue: Int(card))!))
            show(card, of: target)
            // Sem monte, serve a carta que ficou de fora.
            if deck.isEmpty {
                hands[target] = aside
                aside = 0
            } else {
                hands[target] = deck.removeLast()
            }
            tell[target] = 0
            excluded[target] = 0
            forget(target)
        }

        private mutating func swap(_ me: Int, _ other: Int) {
            hands.swapAt(me, other)
            excluded.swapAt(me, other)
            tell[me] = 0
            tell[other] = 0
            for eye in 0..<players where eye != me && eye != other {
                known.swapAt(eye * players + me, eye * players + other)
            }
            known[me * players + other] = hands[other]
            known[other * players + me] = hands[me]
        }

        private mutating func fall(_ seat: Int) {
            let card = hands[seat]
            show(card, of: seat)
            hands[seat] = 0
            protected[seat] = false
            excluded[seat] = 0
            forget(seat)
            write(.out(seat, Guest(rawValue: Int(card))!))
        }

        private mutating func write(_ event: CorreioEvent) { if keepsLog { log.append(event) } }

        private mutating func finishTurn() {
            var left = 0
            for hand in hands where hand != 0 { left += 1 }
            guard left > 1, !deck.isEmpty else { return finishRound() }
            repeat { turn = (turn + 1) % players } while hands[turn] == 0
            draw()
        }

        private mutating func finishRound() {
            let best = hands.max()!
            roundWinners = hands.indices.filter { hands[$0] == best }
            if options.breaksTies, roundWinners.count > 1 {
                let most = roundWinners.map { totals[$0] }.max()!
                roundWinners.removeAll { totals[$0] < most }
            }
            for seat in roundWinners { wins[seat] += 1 }
            phase = wins.max()! >= options.goal ? .over : .roundOver
        }
    }
}
