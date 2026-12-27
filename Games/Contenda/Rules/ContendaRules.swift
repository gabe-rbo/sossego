import SuiteCore

public enum ContendaMove: Codable, Equatable, Sendable {
    case exchange([Int])
    case place(at: Int, count: Int)
    /// Lança os dados uma vez.
    case attack(from: Int, to: Int)
    /// Lança até conquistar ou até sobrarem `keep` tropas na terra que ataca.
    case assault(from: Int, to: Int, keep: Int)
    /// Leva mais tropas para a terra conquistada, ou nenhuma.
    case occupy(Int)
    case redeploy(from: Int, to: Int, count: Int)
    case endTurn
}

/// A partida inteira, com o que cada lugar esconde.
public struct ContendaState: Codable, Equatable, Sendable {
    public internal(set) var table: ContendaTable
    public internal(set) var hands: [[Int]]
    public internal(set) var goals: [Goal]
    var deck: [Int]
    public internal(set) var discards: [Int]
    var dice: SeededGenerator
}

public enum ContendaRules: MultiplayerRules {
    public typealias Options = ContendaOptions
    public typealias State = ContendaState
    public typealias Move = ContendaMove

    /// O que um lugar vê: a mesa, as próprias cartas, o próprio objetivo e as cartas já trocadas.
    public struct Observation: Equatable, Sendable {
        public var table: ContendaTable
        public var seat: Int
        public var hand: [Int]
        public var goal: Goal
        public var discards: [Int]

        public init(table: ContendaTable, seat: Int, hand: [Int], goal: Goal, discards: [Int]) {
            (self.table, self.seat, self.hand, self.goal, self.discards) = (table, seat, hand, goal, discards)
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = ContendaOptions()

    // MARK: Começo

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var state = try newRoomGame(options: options, seed: seed)
        state.table.isPerson[0] = true
        return state
    }

    /// Sem ninguém marcado como pessoa: quem está na sala é dito depois.
    public static func newRoomGame(options: Options, seed: UInt64) throws -> State {
        guard options.isValid else { throw ContendaError.badOptions }
        var random = SeededGenerator(seed: seed)
        let world = options.world, players = options.players
        let first = random.int(below: players)
        // A dois, um terço do mapa começa sem dono, para haver o que disputar.
        let shares = players == 2 ? 3 : players
        var owner = [Int8](repeating: ContendaTable.nobody, count: world.count)
        for (index, place) in random.shuffled(0..<world.count).enumerated() {
            // O que sobra da divisão vai para quem joga por último.
            let share = shares - 1 - index % shares
            if share < players { owner[place] = Int8((first + share) % players) }
        }
        let troops = owner.map { Int16($0 < 0 ? options.opening + 1 : options.opening) }
        let table = ContendaTable(
            options: options, owner: owner, troops: troops, isAlive: Array(repeating: true, count: players), turn: first, first: first,
            regional: world.regions.map { _ in 0 }, cardCounts: Array(repeating: 0, count: players),
            arrived: owner.map { _ in 0 }, isPerson: Array(repeating: false, count: players))
        var state = State(
            table: table, hands: Array(repeating: [], count: players), goals: deal(options, &random),
            deck: options.exchange == .none ? [] : random.shuffled(0..<(world.count + ContendaCards.wildCount)), discards: [], dice: random)
        beginTurn(&state)
        return state
    }

    private static func deal(_ options: Options, _ random: inout SeededGenerator) -> [Goal] {
        switch options.aim {
        case .all: return Array(repeating: .last, count: options.players)
        case .share: return Array(repeating: .lands((options.world.count * 3 + 4) / 5), count: options.players)
        case .secret:
            var pile = random.shuffled(options.goals)
            // Quem tira o objetivo de se eliminar fica com o próximo da pilha.
            return (0..<options.players).map { seat in pile.remove(at: pile.firstIndex { $0 != .eliminate(seat) }!) }
        }
    }

    private static func beginTurn(_ state: inout State) {
        let seat = state.table.turn, income = state.table.income(seat)
        state.table.reserve = income.free
        if state.table.round == 1 {
            let players = state.table.options.players
            state.table.reserve += (seat - state.table.first + players) % players * state.table.options.lateBonus
        }
        state.table.regional = income.regional
        state.table.phase = .place
        state.table.hasConquered = false
        state.table.hasActed = false
        state.table.battle = nil
        for place in state.table.arrived.indices { state.table.arrived[place] = 0 }
        state.table.tell(.began(seat, troops: state.table.waiting))
    }

    // MARK: Jogadas

    public static func applying(_ move: Move, to old: State) -> State? {
        var state = old
        guard play(move, &state) else { return nil }
        return state
    }

    private static func play(_ move: Move, _ state: inout State) -> Bool {
        let seat = state.table.turn, world = state.table.world
        switch move {
        case .exchange(let cards):
            guard state.table.canExchange, cards == cards.sorted(), cards.allSatisfy(state.hands[seat].contains), ContendaCards.isSet(cards, in: world) else { return false }
            let value = ContendaCards.value(cards, options: state.table.options, exchanges: state.table.exchanges)
            state.hands[seat].removeAll(where: cards.contains)
            state.table.cardCounts[seat] -= 3
            state.discards += cards
            state.table.exchanges += 1
            state.table.reserve += value
            state.table.phase = .place
            state.table.tell(.exchanged(seat, troops: value))
            for card in cards where card < world.count && state.table.owner[card] == seat {
                state.table.troops[card] += 2
                state.table.tell(.placed(seat, at: card, count: 2))
            }
            checkGoal(&state)

        case .place(let place, let count):
            guard state.table.phase == .place, !state.table.mustExchange, state.table.owner.indices.contains(place), count > 0, count <= state.table.room(at: place) else { return false }
            // Primeiro as que só podem ficar ali.
            let region = world.region[place], local = min(count, state.table.regional[region])
            state.table.regional[region] -= local
            state.table.reserve -= count - local
            state.table.troops[place] += Int16(count)
            state.table.tell(.placed(seat, at: place, count: count))
            if state.table.waiting == 0 { state.table.phase = .attack }
            checkGoal(&state)

        case .attack(let from, let to):
            guard state.table.canAttack(from: from, to: to) else { return false }
            fight(from, to, keep: nil, &state)

        case .assault(let from, let to, let keep):
            guard state.table.canAttack(from: from, to: to), keep >= 1, state.table.troops[from] > keep else { return false }
            fight(from, to, keep: keep, &state)

        case .occupy(let count):
            guard case .occupy(let from, let to, let extra) = state.table.phase, (0...extra).contains(count) else { return false }
            state.table.troops[from] -= Int16(count)
            state.table.troops[to] += Int16(count)
            state.table.phase = .attack
            checkGoal(&state)

        case .redeploy(let from, let to, let count):
            guard state.table.canRedeploy(from: from, to: to), (1...state.table.movable(from)).contains(count) else { return false }
            state.table.troops[from] -= Int16(count)
            state.table.troops[to] += Int16(count)
            state.table.arrived[to] += Int16(count)
            state.table.phase = .redeploy
            state.table.hasActed = true
            // A última batalha já não é o assunto: a seta e os dados saem do mapa.
            state.table.battle = nil
            state.table.tell(.moved(seat, from: from, to: to, count: count))
            checkGoal(&state)

        case .endTurn:
            guard state.table.phase == .attack || state.table.phase == .redeploy else { return false }
            if state.table.hasConquered { draw(&state) }
            pass(&state)
        }
        return true
    }

    private static func fight(_ from: Int, _ to: Int, keep: Int?, _ state: inout State) {
        let seat = state.table.turn, options = state.table.options
        var battle = Battle(from: from, to: to, attacker: seat, defender: Int(state.table.owner[to]), attackDice: [], defenseDice: [])
        state.table.hasActed = true
        repeat {
            var attack = (0..<min(3, Int(state.table.troops[from]) - 1)).map { _ in 1 + state.dice.int(below: 6) }
            var defense = (0..<min(options.defenseDice, Int(state.table.troops[to]))).map { _ in 1 + state.dice.int(below: 6) }
            attack.sort(by: >)
            defense.sort(by: >)
            for (mine, theirs) in zip(attack, defense) {
                // Empate é de quem defende.
                if mine > theirs {
                    state.table.troops[to] -= 1
                    battle.defenseLosses += 1
                } else {
                    state.table.troops[from] -= 1
                    battle.attackLosses += 1
                }
            }
            (battle.attackDice, battle.defenseDice) = (attack, defense)
            battle.rolls += 1
        } while state.table.troops[to] > 0 && keep.map { state.table.troops[from] > max(1, $0) } ?? false

        battle.isConquest = state.table.troops[to] == 0
        state.table.battle = battle
        state.table.tell(.fought(battle))
        guard battle.isConquest else { return }

        let spare = Int(state.table.troops[from]) - 1, least: Int, most: Int
        if options.limitsAdvance { (least, most) = (1, min(spare, battle.attackDice.count)) } else { (least, most) = (min(spare, battle.attackDice.count), spare) }
        state.table.owner[to] = Int8(seat)
        state.table.troops[to] = Int16(least)
        state.table.troops[from] -= Int16(least)
        state.table.hasConquered = true
        if battle.defender >= 0, state.table.lands(battle.defender) == 0 { eliminate(battle.defender, by: seat, &state) }
        if most > least, !state.table.isOver { state.table.phase = .occupy(from: from, to: to, extra: most - least) }
        checkGoal(&state)
    }

    private static func eliminate(_ loser: Int, by seat: Int, _ state: inout State) {
        state.table.isAlive[loser] = false
        state.table.tell(.eliminated(loser, by: seat))
        state.hands[seat] = (state.hands[seat] + state.hands[loser]).sorted()
        state.hands[loser] = []
        state.table.cardCounts[seat] += state.table.cardCounts[loser]
        state.table.cardCounts[loser] = 0
        for other in state.table.seats where other != seat && state.goals[other] == .eliminate(loser) {
            state.goals[other] = .lands(state.table.options.landGoal)
        }
        let alive = state.table.seats.filter { state.table.isAlive[$0] }, people = state.table.seats.filter { state.table.isPerson[$0] }
        if alive.count == 1 {
            finish(seat, .last, &state)
        } else if state.goals[seat].isMet(by: seat, in: state.table) {
            finish(seat, .goal, &state)
        } else if !people.isEmpty, people.allSatisfy({ !state.table.isAlive[$0] }) {
            finish(state.table.leader, .peopleOut, &state)
        }
    }

    /// Só vence quem cumpre o objetivo na própria vez.
    private static func checkGoal(_ state: inout State) {
        let seat = state.table.turn
        if !state.table.isOver, state.goals[seat].isMet(by: seat, in: state.table) { finish(seat, .goal, &state) }
    }

    private static func finish(_ winner: Int, _ ending: Ending, _ state: inout State) {
        state.table.phase = .over(winner: winner, ending)
        state.table.tell(.won(winner))
    }

    private static func draw(_ state: inout State) {
        guard state.table.options.exchange != .none else { return }
        if state.deck.isEmpty {
            state.deck = state.dice.shuffled(state.discards.sorted())
            state.discards = []
        }
        guard let card = state.deck.popLast() else { return }
        let seat = state.table.turn
        state.hands[seat] = (state.hands[seat] + [card]).sorted()
        state.table.cardCounts[seat] += 1
        state.table.tell(.drew(seat))
    }

    private static func pass(_ state: inout State) {
        let count = state.table.options.players
        repeat {
            state.table.turn = (state.table.turn + 1) % count
            if state.table.turn == state.table.first { state.table.round += 1 }
        } while !state.table.isAlive[state.table.turn]
        if state.table.options.rounds > 0, state.table.round > state.table.options.rounds {
            return finish(state.table.leader, .rounds, &state)
        }
        beginTurn(&state)
        checkGoal(&state)
    }

    // MARK: Consulta

    public static func status(of state: State) -> GameStatus {
        if case .over(let winner, _) = state.table.phase { .finished(.won(by: [Seat(winner)])) } else { .playing }
    }

    public static func seatToMove(in state: State) -> Seat? { state.table.isOver ? nil : Seat(state.table.turn) }

    public static func observation(of state: State, for seat: Seat) -> Observation {
        Observation(table: state.table, seat: seat.index, hand: state.hands[seat.index], goal: state.goals[seat.index], discards: state.discards)
    }

    /// Dados e cartas compradas não voltam atrás, nem o que os outros fizeram depois da vez.
    public static func reveals(_ move: Move, from old: State, to new: State) -> Bool {
        switch move {
        case .attack, .assault, .endTurn: true
        case .exchange, .place, .occupy, .redeploy: false
        }
    }

    /// Todas as jogadas de um lugar, com as quantidades de um em um. Serve aos testes; o computador planeja de outro jeito.
    public static func legalMoves(in state: State) -> [Move] {
        let table = state.table, seat = table.turn, world = table.world
        var moves: [Move] = []
        if table.canExchange { moves += ContendaCards.sets(in: state.hands[seat], world: world).map { .exchange($0) } }
        switch table.phase {
        case .place:
            if !table.mustExchange {
                for place in table.owner.indices where table.room(at: place) > 0 { moves += (1...table.room(at: place)).map { .place(at: place, count: $0) } }
            }
        case .occupy(_, _, let extra): moves += (0...extra).map { .occupy($0) }
        case .attack, .redeploy:
            for from in table.owner.indices where table.owner[from] == seat {
                for to in table.owner.indices {
                    if table.canAttack(from: from, to: to) {
                        moves.append(.attack(from: from, to: to))
                        moves += (1..<Int(table.troops[from])).map { .assault(from: from, to: to, keep: $0) }
                    } else if table.canRedeploy(from: from, to: to) {
                        moves += (1...table.movable(from)).map { .redeploy(from: from, to: to, count: $0) }
                    }
                }
            }
            moves.append(.endTurn)
        case .over: return []
        }
        return moves
    }
}

public enum ContendaError: Error { case badOptions }
