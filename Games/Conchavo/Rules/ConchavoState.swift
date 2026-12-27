import SuiteCore

/// O que aconteceu na mesa, à vista de todos.
public enum ConchavoEvent: Codable, Equatable, Sendable {
    case acted(Int, Action, target: Int?)
    case blocked(Int, Role)
    /// `had`: quem foi desafiado mostrou a carta.
    case challenged(by: Int, Int, Role, had: Bool)
    case lost(Int, Role)
    /// A ação deu certo. Moedas que quem agiu ganhou.
    case succeeded(Int, Action, target: Int?, coins: Int)
    /// A ação foi barrada e ninguém contestou. Moedas de quem barrou.
    case stopped(Int, Action, by: Int, coins: Int)
    /// A cartomante trocou ou devolveu a carta que viu.
    case readFortune(Int, swapped: Bool)
}

extension ConchavoRules {
    public enum Phase: Codable, Equatable, Sendable {
        case act
        /// Alguém pode duvidar do papel que quem agiu disse ter.
        case challengeAction
        /// Alguém pode barrar a ação.
        case block
        /// Alguém pode duvidar do papel de quem barrou.
        case challengeBlock
        /// Um lugar com dois aliados escolhe qual perder.
        case lose(Int, then: Step)
        /// A cartomante decide se fica com a carta que viu.
        case fortune
        case over
    }

    /// O que vem depois de alguém perder um aliado.
    public enum Step: Codable, Equatable, Sendable { case block, resolve, stop, endTurn }

    public struct State: Codable, Equatable, Sendable {
        public let options: ConchavoOptions
        var random: SeededGenerator
        var deck: [Int8]
        public internal(set) var hands: [Hand]
        /// Aliados perdidos, à vista, por papel: `papel * jogadores + lugar`.
        var fallen: [Int8]
        public internal(set) var coins: [Int]
        /// De quem é a rodada, mesmo enquanto outros respondem.
        public internal(set) var turn: Int
        public internal(set) var phase: Phase = .act
        public internal(set) var action: Action = .work
        public internal(set) var target: Int?
        public internal(set) var blocker: Int?
        /// Quem ainda pode responder, em bits, e quem responde agora.
        var waiting: UInt8 = 0
        public internal(set) var responder = 0
        /// A carta que a cartomante está vendo.
        var drawn: Int8 = -1
        /// Papéis que cada um disse ter e que ninguém desmentiu, em bits.
        var claimed: [UInt8]
        /// Respostas que cada um deu a um papel alegado, e quantas foram desafios.
        var chances: [Int16]
        var doubts: [Int16]
        /// Vezes que cada um foi pego mentindo.
        var caught: [Int16]
        /// Nas simulações, ninguém escreve a história.
        var keepsLog = true
        public internal(set) var log: [ConchavoEvent] = []

        // MARK: Consulta

        public func isAlive(_ seat: Int) -> Bool { hands[seat].count > 0 }
        public var alive: [Int] { hands.indices.filter(isAlive) }
        public func fallenRoles(of seat: Int) -> [Role] {
            Role.allCases.flatMap { role in
                Array(repeating: role, count: Int(fallen[role.rawValue * hands.count + seat]))
            }
        }
        func fallenCount(_ role: Role) -> Int {
            var count = 0
            for seat in hands.indices { count += Int(fallen[role.rawValue * hands.count + seat]) }
            return count
        }
        /// Papéis que alguém disse ter e que ninguém desmentiu.
        public func claimedRoles(of seat: Int) -> [Role] {
            Role.allCases.filter { claimed[seat] & (1 << UInt8($0.rawValue)) != 0 }
        }
        public var deckCount: Int { deck.count }
        /// O papel visto pela cartomante, se quem olha pode ver.
        public var drawnRole: Role? { Role(rawValue: Int(drawn)) }

        /// Quem decide agora.
        public var decider: Int? {
            switch phase {
            case .act, .fortune: turn
            case .challengeAction, .block, .challengeBlock: responder
            case .lose(let seat, _): seat
            case .over: nil
            }
        }

        /// O papel em dúvida e quem diz tê-lo.
        public var doubted: (seat: Int, role: Role)? {
            switch phase {
            case .challengeAction: action.claim.map { (turn, $0) }
            case .challengeBlock: action.blocker.map { (blocker!, $0) }
            default: nil
            }
        }

        public static func cost(of action: Action) -> Int {
            switch action {
            case .scandal: ConchavoOptions.scandalCost
            case .denounce: ConchavoOptions.denounceCost
            default: 0
            }
        }

        public var mustCauseScandal: Bool { options.forcedScandal && coins[turn] >= ConchavoOptions.forcedCoins }

        public func canAct(_ action: Action, on target: Int?) -> Bool {
            guard phase == .act, coins[turn] >= Self.cost(of: action), !mustCauseScandal || action == .scandal,
                  action.needsTarget == (target != nil) else { return false }
            guard let target else { return true }
            guard hands.indices.contains(target), target != turn, isAlive(target) else { return false }
            // Não se toma nada de quem não tem.
            return action != .swindle || coins[target] > 0
        }

        // MARK: Jogadas

        mutating func apply(_ move: Move) -> Bool {
            switch (move, phase) {
            case (.act(let action, let target), .act):
                guard canAct(action, on: target) else { return false }
                begin(action, on: target)
            case (.pass, .challengeAction), (.pass, .challengeBlock):
                chances[responder] += 1
                next()
            case (.pass, .block): next()
            case (.challenge, .challengeAction), (.challenge, .challengeBlock): challenge()
            case (.block, .block):
                blocker = responder
                claim(action.blocker!, by: responder)
                write(.blocked(responder, action.blocker!))
                phase = .challengeBlock
                ask(everyoneBut: responder, from: turn)
            case (.lose(let index), .lose(let seat, let step)):
                guard (0..<hands[seat].count).contains(index) else { return false }
                fall(seat, index)
                proceed(to: step)
            case (.keep(let index), .fortune):
                if let index {
                    guard (0..<hands[turn].count).contains(index) else { return false }
                    let old = hands[turn][index]
                    hands[turn][index] = drawn
                    drawn = old
                    // O que ele disse ter antes já não diz muito.
                    claimed[turn] = 0
                }
                write(.readFortune(turn, swapped: index != nil))
                deck.append(drawn)
                drawn = -1
                random.shuffle(&deck)
                endTurn()
            default: return false
            }
            return true
        }

        private mutating func write(_ event: ConchavoEvent) { if keepsLog { log.append(event) } }

        private mutating func claim(_ role: Role, by seat: Int) { claimed[seat] |= 1 << UInt8(role.rawValue) }

        private mutating func begin(_ action: Action, on target: Int?) {
            self.action = action
            self.target = target
            blocker = nil
            coins[turn] -= Self.cost(of: action)
            write(.acted(turn, action, target: target))
            if let role = action.claim {
                claim(role, by: turn)
                phase = .challengeAction
                ask(everyoneBut: turn, from: (turn + 1) % hands.count)
            } else {
                proceed(to: .block)
            }
        }

        /// Pergunta a todos, menos um, em ordem de mesa a partir de um lugar.
        private mutating func ask(everyoneBut seat: Int, from first: Int) {
            waiting = 0
            for other in hands.indices where other != seat && isAlive(other) { waiting |= 1 << UInt8(other) }
            responder = first
            if waiting & (1 << UInt8(first)) == 0 { advance() } else { waiting &= ~(1 << UInt8(first)) }
        }

        private mutating func advance() {
            guard waiting != 0 else { return }
            repeat { responder = (responder + 1) % hands.count } while waiting & (1 << UInt8(responder)) == 0
            waiting &= ~(1 << UInt8(responder))
        }

        private mutating func next() {
            guard waiting == 0 else { return advance() }
            switch phase {
            case .challengeAction: proceed(to: .block)
            case .block: proceed(to: .resolve)
            default: proceed(to: .stop)
            }
        }

        private mutating func challenge() {
            guard let (seat, role) = doubted else { return }
            let isBlock = phase == .challengeBlock, challenger = responder
            chances[challenger] += 1
            doubts[challenger] += 1
            if let index = hands[seat].index(of: role) {
                write(.challenged(by: challenger, seat, role, had: true))
                // Mostrou: a carta volta ao monte e entra outra no lugar, sem que ninguém mais a veja.
                deck.append(hands[seat][index])
                random.shuffle(&deck)
                hands[seat][index] = deck.removeLast()
                claimed[seat] &= ~(1 << UInt8(role.rawValue))
                lose(challenger, then: isBlock ? .stop : .block)
            } else {
                write(.challenged(by: challenger, seat, role, had: false))
                caught[seat] += 1
                claimed[seat] &= ~(1 << UInt8(role.rawValue))
                if isBlock {
                    lose(seat, then: .resolve)
                } else {
                    // A ação não aconteceu, então o pagamento volta.
                    coins[turn] += Self.cost(of: action)
                    lose(seat, then: .endTurn)
                }
            }
        }

        private mutating func lose(_ seat: Int, then step: Step) {
            if hands[seat].count == 2 {
                phase = .lose(seat, then: step)
            } else {
                if hands[seat].count == 1 { fall(seat, 0) }
                proceed(to: step)
            }
        }

        private mutating func fall(_ seat: Int, _ index: Int) {
            let card = hands[seat].remove(at: index)
            guard let role = Role(rawValue: Int(card)) else { return }
            fallen[role.rawValue * hands.count + seat] += 1
            claimed[seat] &= ~(1 << UInt8(role.rawValue))
            // Fora do jogo, as moedas voltam para a mesa.
            if hands[seat].count == 0 { coins[seat] = 0 }
            write(.lost(seat, role))
        }

        private mutating func proceed(to step: Step) {
            var left = 0
            for hand in hands where hand.count > 0 { left += 1 }
            guard left > 1 else {
                phase = .over
                return
            }
            switch step {
            case .block:
                guard action.blocker != nil, isAlive(turn) else { return proceed(to: .resolve) }
                phase = .block
                if let target {
                    guard isAlive(target) else { return proceed(to: .resolve) }
                    waiting = 0
                    responder = target
                } else {
                    ask(everyoneBut: turn, from: (turn + 1) % hands.count)
                }
            case .resolve: resolve()
            case .stop:
                var reward = 0
                if action == .denounce, options.paysLawyer { reward = ConchavoOptions.denounceCost / 2 }
                if action == .potluck, options.paysTrickster { reward = 1 }
                coins[blocker!] += reward
                write(.stopped(turn, action, by: blocker!, coins: reward))
                endTurn()
            case .endTurn: endTurn()
            }
        }

        private mutating func resolve() {
            func take(_ amount: Int) -> Int {
                guard let target else { return 0 }
                let taken = min(amount, coins[target])
                coins[target] -= taken
                return taken
            }
            let gain = switch action {
            case .work, .fortune: 1
            case .potluck: 2
            case .tax: 2 + take(1)
            case .swindle: take(2)
            case .scandal, .denounce: 0
            }
            coins[turn] += gain
            write(.succeeded(turn, action, target: target, coins: gain))
            switch action {
            case .scandal, .denounce: lose(target!, then: .endTurn)
            case .fortune where !deck.isEmpty:
                drawn = deck.removeLast()
                phase = .fortune
            default: endTurn()
            }
        }

        private mutating func endTurn() {
            repeat { turn = (turn + 1) % hands.count } while !isAlive(turn)
            phase = .act
            target = nil
            blocker = nil
        }
    }
}
