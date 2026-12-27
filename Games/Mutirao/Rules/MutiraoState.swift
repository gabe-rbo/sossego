import SuiteCore

/// O que aconteceu, na ordem, para a tela contar.
public enum MutiraoEvent: Codable, Equatable, Sendable {
    public enum Way: Int, Codable, Sendable { case road, card, post, aid }

    case moved(Int, City, Way)
    case built(Int, City)
    case treated(Int, City, Disease, Int)
    case gave(Int, to: Int, Card)
    case cured(Int, Disease)
    /// Não sobrou nenhum caso de uma doença com cura.
    case erased(Disease)
    case aided(Int, Aid, City?)
    case drew(Int, [Card])
    case discarded(Int, Card)
    case epidemic(City)
    case infected([City])
    /// A noite tranquila poupou todos.
    case spared
    case outbreak(City, Disease)
}

extension MutiraoRules {
    public enum Phase: Codable, Equatable, Hashable, Sendable {
        /// Quem está na vez age.
        case act
        /// Este lugar tem cartas demais.
        case discard(Int)
        /// Falta o contágio para a vez acabar.
        case infect
        case over
    }

    public enum Remedy: Int, Codable, Sendable { case none, found, erased }
    public enum Ending: Int, Codable, Sendable { case won, outbreaks, cases, cards }

    public struct State: Codable, Equatable, Sendable {
        public static let handLimit = 7
        public static let casesPerDisease = 24
        public static let maxPosts = 6
        public static let maxOutbreaks = 8
        /// Quantas cidades adoecem por vez, conforme as epidemias que já vieram.
        public static let pace = [2, 2, 2, 3, 3, 4, 4, 4]

        public let options: MutiraoOptions
        public internal(set) var roles: [Role]
        public internal(set) var places: [City]
        public internal(set) var hands: [[Card]]
        /// Casos por cidade e doença: `cidade * 4 + doença`.
        var cases: [UInt8]
        /// Um bit por cidade.
        var postBits: UInt64
        public internal(set) var remedies: [Remedy]
        public internal(set) var outbreaks = 0
        public internal(set) var epidemics = 0

        /// O monte dos jogadores, o topo no fim, e o tamanho de cada parte, da de cima à de baixo. Cada parte tem uma epidemia.
        var deck: [Card]
        var piles: [Int]
        public internal(set) var discard: [Card] = []

        /// O monte de contágio, o topo no fim, e quantas cartas há em cada camada, da de cima à de baixo. Quais cartas estão em
        /// uma camada todos sabem; a ordem dentro dela, ninguém.
        var threats: [City]
        var layers: [Int]
        /// As cidades que já adoeceram desde a última epidemia.
        public internal(set) var threatDiscard: [City]

        public internal(set) var turn = 0
        public internal(set) var actions = 4
        public internal(set) var phase = Phase.act
        /// Já comprou nesta vez: um descarte depois disso leva ao contágio.
        var hasDrawn = false
        public internal(set) var isCalm = false
        public internal(set) var ending: Ending?
        public internal(set) var log: [MutiraoEvent] = []
        /// Os lugares de pessoas. Os parceiros do computador não tiram cartas da mão delas.
        public internal(set) var people: Set<Int> = [0]
        var random: SeededGenerator

        public var players: Int { options.players }

        init(options: MutiraoOptions, seed: UInt64) {
            var random = SeededGenerator(seed: seed)
            self.options = options
            var pool = random.shuffled(Role.allCases)
            if let mine = options.role {
                pool.removeAll { $0 == mine }
                pool.insert(mine, at: 0)
            }
            roles = Array(pool.prefix(options.players))
            places = Array(repeating: .start, count: options.players)
            cases = Array(repeating: 0, count: City.count * 4)
            postBits = 1 << UInt64(City.start.rawValue)
            remedies = Array(repeating: .none, count: 4)

            var cards = City.all.map(Card.init) + random.shuffled(Aid.allCases).prefix(options.aids).map { Card($0) }
            random.shuffle(&cards)
            let each = 6 - options.players
            hands = (0..<options.players).map { Array(cards[$0 * each..<($0 + 1) * each]).sorted { $0.rawValue < $1.rawValue } }
            cards.removeFirst(each * options.players)
            // Partes tão iguais quanto dá, as maiores em cima.
            let count = options.epidemics
            piles = (0..<count).map { cards.count / count + ($0 < cards.count % count ? 1 : 0) + 1 }
            var stack: [Card] = []
            for size in piles.reversed() {
                let part = Array(cards.suffix(size - 1)) + [.epidemic]
                cards.removeLast(size - 1)
                stack += random.shuffled(part)
            }
            deck = stack

            threats = random.shuffled(City.all)
            threatDiscard = []
            layers = [City.count]
            self.random = random
            for index in 0..<9 {
                let city = threats.removeLast()
                threatDiscard.append(city)
                cases[city.rawValue * 4 + city.disease.rawValue] = UInt8(3 - index / 3)
            }
            layers = [threats.count]
        }

        // MARK: Leitura

        public func cases(_ disease: Disease, in city: City) -> Int { Int(cases[city.rawValue * 4 + disease.rawValue]) }
        public func total(_ disease: Disease) -> Int {
            stride(from: disease.rawValue, to: cases.count, by: 4).reduce(0) { $0 + Int(cases[$1]) }
        }
        public func hasPost(_ city: City) -> Bool { postBits & 1 << UInt64(city.rawValue) != 0 }
        public var posts: [City] { City.all.filter(hasPost) }
        public var postsLeft: Int { Self.maxPosts - postBits.nonzeroBitCount }
        public var rate: Int { Self.pace[min(epidemics, Self.pace.count - 1)] }
        public var cardsLeft: Int { deck.count }
        public var epidemicsLeft: Int { options.epidemics - epidemics }
        /// Quem decide agora. `nil` se a partida acabou.
        public var decider: Int? {
            switch phase {
            case .act, .infect: turn
            case .discard(let seat): seat
            case .over: nil
            }
        }
        /// Quantas camadas do monte entram no próximo contágio: as de baixo só quando as de cima não bastam.
        public var nextLayers: Int {
            var left = isCalm ? 0 : rate, count = 0
            while left > 0, count < layers.count {
                left -= layers[count]
                count += 1
            }
            return count
        }

        /// O que está nas camadas do monte de contágio, da de cima à de baixo, em ordem fixa.
        public var threatLayers: [[City]] {
            var end = threats.count
            return layers.map { size in
                end -= size
                return threats[end..<end + size].sorted { $0.rawValue < $1.rawValue }
            }
        }
        /// Quantas cartas faltam na parte do monte que está em cima e se a epidemia dela ainda não veio.
        public var topPile: (cards: Int, hasEpidemic: Bool) {
            guard let size = piles.first else { return (0, false) }
            return (size, options.epidemics - epidemics == piles.count)
        }
        public func cardsNeeded(by seat: Int) -> Int { options.cardsToCure - (roles[seat] == .researcher ? 1 : 0) }
        public func cards(_ disease: Disease, of seat: Int) -> [Card] { hands[seat].filter { $0.disease == disease } }

        // MARK: Jogar

        /// `false` se a jogada for ilegal; aí a posição não vale mais nada.
        mutating func apply(_ move: Move) -> Bool {
            guard let seat = decider else { return false }
            if case .aid(let aid, let city) = move { return help(seat, aid, city) }
            if case .discard(let card) = move {
                guard case .discard = phase, spend(card, of: seat) else { return false }
                log.append(.discarded(seat, card))
                if hands[seat].count <= Self.handLimit { phase = seat == turn && hasDrawn ? .infect : .act }
                return true
            }
            if phase == .infect {
                guard move == .infect else { return false }
                infect()
                return true
            }
            guard phase == .act else { return false }
            if move == .draw { return draw() }
            guard actions > 0, act(move, seat) else { return false }
            actions -= 1
            settle()
            return true
        }

        private mutating func act(_ move: Move, _ seat: Int) -> Bool {
            let here = places[seat]
            switch move {
            case .drive(let city):
                guard (1...(roles[seat] == .driver ? 2 : 1)).contains(here.distance(to: city)) else { return false }
                return go(seat, to: city, .road)
            case .fly(let city): return city != here && spend(Card(city), of: seat) && go(seat, to: city, .card)
            case .charter(let city): return city != here && spend(Card(here), of: seat) && go(seat, to: city, .card)
            case .shuttle(let city): return city != here && hasPost(here) && hasPost(city) && go(seat, to: city, .post)
            case .lift(let city, let card):
                return roles[seat] == .pilot && city != here && card.city != nil && spend(card, of: seat) && go(seat, to: city, .card)
            case .build:
                guard !hasPost(here), postsLeft > 0, roles[seat] == .builder || spend(Card(here), of: seat) else { return false }
                postBits |= 1 << UInt64(here.rawValue)
                log.append(.built(seat, here))
            case .treat(let disease):
                let count = cases(disease, in: here)
                guard count > 0 else { return false }
                let treated = roles[seat] == .nurse || remedies[disease.rawValue] != .none ? count : 1
                cases[here.rawValue * 4 + disease.rawValue] -= UInt8(treated)
                log.append(.treated(seat, here, disease, treated))
            case .give(let card, let other):
                guard canHand(card, from: seat, to: other) else { return false }
                hand(card, from: seat, to: other)
            case .take(let card, let other):
                guard canHand(card, from: other, to: seat) else { return false }
                hand(card, from: other, to: seat)
            case .cure(let disease):
                let mine = cards(disease, of: seat), needed = cardsNeeded(by: seat)
                guard hasPost(here), remedies[disease.rawValue] == .none, mine.count >= needed else { return false }
                // Ficam, se sobrarem, as cartas das cidades mais doentes.
                let order = mine.sorted {
                    let a = cases(disease, in: $0.city!), b = cases(disease, in: $1.city!)
                    return a == b ? $0.rawValue < $1.rawValue : a < b
                }
                for card in order.prefix(needed) { _ = spend(card, of: seat) }
                remedies[disease.rawValue] = .found
                log.append(.cured(seat, disease))
            default: return false
            }
            return true
        }

        private mutating func go(_ seat: Int, to city: City, _ way: MutiraoEvent.Way) -> Bool {
            places[seat] = city
            log.append(.moved(seat, city, way))
            return true
        }

        private mutating func spend(_ card: Card, of seat: Int) -> Bool {
            guard let index = hands[seat].firstIndex(of: card) else { return false }
            hands[seat].remove(at: index)
            discard.append(card)
            return true
        }

        /// Só passa a carta da cidade em que os dois estão. O professor dá qualquer uma.
        public func canHand(_ card: Card, from giver: Int, to other: Int) -> Bool {
            hands.indices.contains(giver) && hands.indices.contains(other) && giver != other && places[giver] == places[other]
                && card.city != nil && (card == Card(places[giver]) || roles[giver] == .teacher) && hands[giver].contains(card)
        }

        private mutating func hand(_ card: Card, from giver: Int, to other: Int) {
            hands[giver].removeAll { $0 == card }
            receive(card, other)
            log.append(.gave(giver, to: other, card))
            if hands[other].count > Self.handLimit { phase = .discard(other) }
        }

        private mutating func receive(_ card: Card, _ seat: Int) {
            hands[seat].insert(card, at: hands[seat].firstIndex { $0.rawValue > card.rawValue } ?? hands[seat].count)
        }

        /// Uma ajuda serve a qualquer hora da vez de quem a tem, e também para não passar do limite de cartas.
        private mutating func help(_ seat: Int, _ aid: Aid, _ city: City?) -> Bool {
            guard spend(Card(aid), of: seat) else { return false }
            switch (aid, city) {
            case (.ride, let city?):
                guard city != places[seat] else { return false }
                places[seat] = city
            case (.grant, let city?):
                guard !hasPost(city), postsLeft > 0 else { return false }
                postBits |= 1 << UInt64(city.rawValue)
            case (.vaccine, let city?):
                guard let index = threatDiscard.firstIndex(of: city) else { return false }
                threatDiscard.remove(at: index)
            case (.calm, nil):
                guard !isCalm else { return false }
                isCalm = true
            case (.shift, nil):
                guard seat == turn, !hasDrawn else { return false }
                actions += 2
            default: return false
            }
            log.append(.aided(seat, aid, city))
            if case .discard = phase, hands[seat].count <= Self.handLimit { phase = seat == turn && hasDrawn ? .infect : .act }
            settle()
            return true
        }

        /// A enfermeira limpa o que já tem cura onde estiver, e uma doença com cura e sem casos some de vez.
        private mutating func settle() {
            if let nurse = roles.firstIndex(of: .nurse) {
                for disease in Disease.allCases where remedies[disease.rawValue] != .none {
                    let count = cases(disease, in: places[nurse])
                    guard count > 0 else { continue }
                    cases[places[nurse].rawValue * 4 + disease.rawValue] = 0
                    log.append(.treated(nurse, places[nurse], disease, count))
                }
            }
            for disease in Disease.allCases where remedies[disease.rawValue] == .found && total(disease) == 0 {
                remedies[disease.rawValue] = .erased
                log.append(.erased(disease))
            }
            if !remedies.contains(.none) { finish(.won) }
        }

        private mutating func finish(_ how: Ending) {
            ending = how
            phase = .over
        }

        // MARK: O fim da vez

        private mutating func draw() -> Bool {
            hasDrawn = true
            actions = 0
            var found: [Card] = []
            for _ in 0..<2 {
                guard let card = deck.popLast() else {
                    log.append(.drew(turn, found))
                    finish(.cards)
                    return true
                }
                piles[0] -= 1
                if piles[0] == 0 { piles.removeFirst() }
                found.append(card)
            }
            log.append(.drew(turn, found))
            for card in found where card != .epidemic { receive(card, turn) }
            for card in found where card == .epidemic && ending == nil { spread() }
            guard ending == nil else { return true }
            phase = hands[turn].count > Self.handLimit ? .discard(turn) : .infect
            return true
        }

        /// Uma epidemia: a última cidade do monte adoece muito, e as que já saíram voltam para cima dele.
        private mutating func spread() {
            epidemics += 1
            let city = threats.removeFirst()
            layers[layers.count - 1] -= 1
            if layers.last == 0 { layers.removeLast() }
            threatDiscard.append(city)
            log.append(.epidemic(city))
            sicken(city, 3)
            random.shuffle(&threatDiscard)
            layers.insert(threatDiscard.count, at: 0)
            threats += threatDiscard
            threatDiscard = []
        }

        private mutating func infect() {
            if isCalm {
                isCalm = false
                log.append(.spared)
            } else {
                let cities = Array(threats.suffix(rate).reversed())
                log.append(.infected(cities))
                for city in cities where ending == nil {
                    threats.removeLast()
                    layers[0] -= 1
                    if layers[0] == 0 { layers.removeFirst() }
                    threatDiscard.append(city)
                    sicken(city, 1)
                }
            }
            guard ending == nil else { return }
            turn = (turn + 1) % players
            actions = 4
            hasDrawn = false
            phase = .act
        }

        /// O sanitarista protege a cidade dele e as vizinhas; a enfermeira, a dela, das doenças com cura.
        public func isProtected(_ city: City, from disease: Disease) -> Bool {
            if remedies[disease.rawValue] == .erased { return true }
            return roles.indices.contains { seat in
                switch roles[seat] {
                case .inspector: places[seat].distance(to: city) <= 1
                case .nurse: places[seat] == city && remedies[disease.rawValue] != .none
                default: false
                }
            }
        }

        private mutating func sicken(_ city: City, _ count: Int) {
            let disease = city.disease
            var burst: UInt64 = 0, queue = [city], isFirst = true
            while let next = queue.popLast(), ending == nil {
                let added = isFirst ? count : 1
                isFirst = false
                guard burst & 1 << UInt64(next.rawValue) == 0, !isProtected(next, from: disease) else { continue }
                let index = next.rawValue * 4 + disease.rawValue, sum = Int(cases[index]) + added
                cases[index] = UInt8(min(3, sum))
                if sum > 3 {
                    burst |= 1 << UInt64(next.rawValue)
                    outbreaks += 1
                    log.append(.outbreak(next, disease))
                    if outbreaks >= Self.maxOutbreaks { return finish(.outbreaks) }
                    queue += next.neighbors
                }
                if total(disease) > Self.casesPerDisease { return finish(.cases) }
            }
        }
    }
}
