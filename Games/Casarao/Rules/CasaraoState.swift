import SuiteCore

public enum CasaraoEvent: Codable, Equatable, Hashable, Sendable {
    case walked(Int, to: Place, byPassage: Bool)
    case stayed(Int)
    /// A posição da pergunta em `inquiries`.
    case asked(Int)
    case showed(Int)
    case accused(Int, Theory, isRight: Bool)
}

extension CasaraoRules {
    public enum Phase: Codable, Equatable, Hashable, Sendable {
        /// Andar ou ficar.
        case walk
        /// Está em um cômodo e pode perguntar.
        case ask
        /// Este lugar tem uma das três cartas e precisa mostrar uma. Também com uma só: se ela saísse sozinha, a
        /// mesa saberia que não havia escolha.
        case answer(Int)
        /// Acusar ou passar a vez.
        case close
        case over
    }

    public struct State: Codable, Equatable, Sendable {
        /// Valores de `holder` que não são um lugar.
        static let hidden: Int8 = -1, solution: Int8 = -2

        public let options: Options
        var random: SeededGenerator
        /// De quem é cada carta: um lugar, a solução, ou escondido de quem olha.
        var holder: [Int8]
        /// Quantas cartas cada lugar recebeu. Todos sabem.
        public internal(set) var handCounts: [Int]
        /// O personagem de cada lugar.
        public internal(set) var pawns: [Int]
        /// Onde está cada personagem, inclusive os que ninguém joga.
        public internal(set) var places: [Place]
        /// Personagens que uma pergunta trouxe para onde estão, e que por isso podem ficar.
        public internal(set) var called: [Bool]
        public internal(set) var isOut: [Bool]
        public internal(set) var turn: Int
        public internal(set) var dice: [Int]
        public internal(set) var phase = Phase.walk
        public internal(set) var inquiries: [Inquiry] = []
        public internal(set) var accusations: [Accusation] = []
        public internal(set) var log: [CasaraoEvent] = []
        public internal(set) var winner: Int?

        init(options: Options, seed: UInt64) {
            self.options = options
            var random = SeededGenerator(seed: seed)
            let players = options.players
            var holder = Array(repeating: State.hidden, count: Clue.count)
            for kind in Clue.Kind.allCases { holder[random.element(of: Clue.of(kind))!.rawValue] = State.solution }
            turn = random.int(below: players)
            handCounts = Array(repeating: 0, count: players)
            // As cartas que sobram da divisão vão para quem joga por último.
            for (index, clue) in random.shuffled(Clue.all.filter { holder[$0.rawValue] == State.hidden }).enumerated() {
                let seat = (turn + players - 1 - index % players) % players
                holder[clue.rawValue] = Int8(seat)
                handCounts[seat] += 1
            }
            self.holder = holder
            pawns = Array(random.shuffled(0..<6).prefix(players))
            places = House.starts
            called = Array(repeating: false, count: 6)
            isOut = Array(repeating: false, count: players)
            dice = [1 + random.int(below: 6), 1 + random.int(below: 6)]
            self.random = random
        }

        // MARK: Consulta

        public var players: Int { options.players }

        /// As cartas de um lugar, se dá para vê-las.
        public func hand(of seat: Int) -> [Clue] { Clue.all.filter { holder[$0.rawValue] == Int8(seat) } }

        /// O que aconteceu, no fim da partida ou para quem já acusou errado.
        public var solution: Theory? {
            let clues = Clue.all.filter { holder[$0.rawValue] == State.solution }
            return clues.count == 3 ? Theory(clues[0], clues[1], clues[2]) : nil
        }

        public func place(of seat: Int) -> Place { places[pawns[seat]] }

        /// As cartas que `seat` pode mostrar agora.
        public func answers(of seat: Int) -> [Clue] {
            guard phase == .answer(seat), let theory = inquiries.last?.theory else { return [] }
            return theory.clues.filter { holder[$0.rawValue] == Int8(seat) }
        }

        /// Quem decide agora.
        public var decider: Int? {
            switch phase {
            case .answer(let seat): seat
            case .over: nil
            default: turn
            }
        }

        /// Se quem joga pode perguntar sem sair do cômodo.
        public var canAskHere: Bool { place(of: turn).room != nil && (options.canStay || called[pawns[turn]]) }

        /// Até onde quem joga pode ir nesta vez.
        public func destinations() -> Set<Place> {
            guard phase == .walk else { return [] }
            let here = place(of: turn)
            var found: Set<Place>
            switch options.walking {
            case .dice: found = Set(House.steps(from: here, limit: dice[0] + dice[1]).keys)
            case .free: found = Set((0..<9).map(Place.room))
            }
            if options.hasPassages, let room = here.room, let other = House.passages[room] { found.insert(.room(other)) }
            found.remove(here)
            return found
        }

        // MARK: Jogadas

        mutating func apply(_ move: Move) -> Bool {
            switch (move, phase) {
            case (.go(let place), .walk):
                guard House.contains(place), destinations().contains(place) else { return false }
                let here = self.place(of: turn), pawn = pawns[turn]
                let byPassage = options.walking == .dice && options.hasPassages && here.room.flatMap { House.passages[$0] } == place.room
                    && place.room != nil
                places[pawn] = place
                called[pawn] = false
                log.append(.walked(turn, to: place, byPassage: byPassage))
                phase = place.room == nil ? .close : .ask
            case (.stay, .walk):
                let canAsk = canAskHere
                called[pawns[turn]] = false
                log.append(.stayed(turn))
                phase = canAsk ? .ask : .close
            case (.ask(let suspect, let tool), .ask):
                guard let room = place(of: turn).room else { return false }
                let theory = Theory(suspect, tool, .room(room))
                guard theory.isValid else { return false }
                if suspect.index != pawns[turn], places[suspect.index] != .room(room) {
                    places[suspect.index] = .room(room)
                    called[suspect.index] = true
                }
                // Quem não tem nada diz isso em voz alta, até alguém ter.
                let answerer = (1..<players).map { (turn + $0) % players }.first { seat in
                    theory.clues.contains { holder[$0.rawValue] == Int8(seat) }
                }
                inquiries.append(Inquiry(asker: turn, theory: theory, answerer: answerer))
                log.append(.asked(inquiries.count - 1))
                phase = answerer.map(Phase.answer) ?? .close
            case (.show(let clue), .answer(let seat)):
                guard answers(of: seat).contains(clue) else { return false }
                inquiries[inquiries.count - 1].shown = clue
                log.append(.showed(inquiries.count - 1))
                phase = .close
            case (.accuse(let theory), .walk), (.accuse(let theory), .ask), (.accuse(let theory), .close):
                guard theory.isValid else { return false }
                let isRight = theory.clues.allSatisfy { holder[$0.rawValue] == State.solution }
                accusations.append(Accusation(seat: turn, theory: theory))
                log.append(.accused(turn, theory, isRight: isRight))
                if isRight { return finish(turn) }
                isOut[turn] = true
                let left = isOut.indices.filter { !isOut[$0] }
                // Quem sobra resolve o caso sozinho.
                if left.count == 1 { return finish(left[0]) }
                passTurn()
            case (.end, .ask), (.end, .close):
                passTurn()
            default:
                return false
            }
            return true
        }

        private mutating func finish(_ seat: Int) -> Bool {
            winner = seat
            phase = .over
            return true
        }

        private mutating func passTurn() {
            repeat { turn = (turn + 1) % players } while isOut[turn]
            dice = [1 + random.int(below: 6), 1 + random.int(below: 6)]
            phase = .walk
        }

        // MARK: O que um lugar vê

        /// A mesma mesa sem o que `seat` não viu: as mãos dos outros, a solução, os dados que virão e as cartas
        /// mostradas a outras pessoas. No fim, tudo aparece.
        func redacted(for seat: Int) -> State {
            var view = self
            view.random = SeededGenerator(seed: 0)
            guard phase != .over else { return view }
            for card in view.holder.indices where view.holder[card] != Int8(seat) {
                // Quem errou a acusação já leu a resposta.
                if view.holder[card] == State.solution, isOut[seat] { continue }
                view.holder[card] = State.hidden
            }
            for index in view.inquiries.indices where view.inquiries[index].asker != seat && view.inquiries[index].answerer != seat {
                view.inquiries[index].shown = nil
            }
            return view
        }
    }
}
