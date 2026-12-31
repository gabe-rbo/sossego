import CardCore
import SuiteCore

extension TrucoRules {
    public struct Play: Codable, Equatable, Sendable {
        public let seat: Int
        public let card: Card
        public let isCovered: Bool
    }

    /// Uma vaza: quem abriu e as cartas na ordem em que caíram.
    public struct Trick: Codable, Equatable, Sendable {
        public let leader: Int
        public internal(set) var plays: [Play] = []
    }

    public enum Phase: String, Codable, Sendable {
        /// O lado que está a uma mão da vitória olha as cartas e decide se joga.
        case special
        case play
        /// Alguém pediu aumento e o outro lado precisa responder.
        case answer
        case over
    }

    /// O que se disse na mesa nesta mão, na ordem.
    public struct Call: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case raise, accept, run }
        public let seat: Int
        public let kind: Kind
        /// Degrau de que se falava: 1 é truco, 2 é seis, e assim por diante. Zero na mão de dez.
        public let step: Int
        /// Vaza em andamento quando se falou.
        public let trick: Int
    }

    /// Hábitos de um lado na partida: o que qualquer um na mesa pode contar.
    public struct Habits: Codable, Equatable, Sendable {
        /// Mãos em que o lado podia pedir truco.
        public internal(set) var hands = 0
        /// Mãos em que pediu algum aumento.
        public internal(set) var raisedHands = 0
        /// Aumentos que recebeu e de quantos correu.
        public internal(set) var faced = 0
        public internal(set) var ran = 0
        public init() {}
    }

    public struct HandResult: Codable, Equatable, Sendable {
        /// `nil` se ninguém pontuou.
        public let team: Int?
        public let points: Int
        /// O outro lado correu.
        public let byRunning: Bool
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: TrucoOptions
        var random: SeededGenerator
        /// As mãos ficam na ordem em que foram dadas: às cegas, uma posição não revela nada.
        public internal(set) var hands: [[Card]] = []
        public internal(set) var vira: Card?
        /// O que sobrou do baralho. Ninguém vê.
        public internal(set) var rest: [Card] = []
        public internal(set) var tricks: [Trick] = []
        /// De quem é a vez de jogar uma carta.
        public internal(set) var turn: Int
        public internal(set) var phase = Phase.play
        /// Degrau aceito na escada.
        public internal(set) var step = 0
        /// Lado que fez o último aumento e por isso não pode fazer o próximo.
        public internal(set) var lastRaiser: Int?
        public internal(set) var calls: [Call] = []
        public internal(set) var scores = [0, 0]
        /// Partidas de doze que cada lado já ganhou.
        public internal(set) var games: [Int] {
            get { wonGames ?? (options.length == .single ? scores.map { $0 >= TrucoOptions.target ? 1 : 0 } : [0, 0]) }
            set { wonGames = options.length == .single ? nil : newValue }
        }
        /// Só existe na melhor de três: em uma partida só, basta o placar, como nos arquivos da versão 0.1.0.
        private var wonGames: [Int]?
        public internal(set) var habits = [Habits(), Habits()]
        public internal(set) var handNumber = 1
        /// O "mão": quem abre a primeira vaza.
        public internal(set) var starter: Int
        public internal(set) var result: HandResult?
        /// Em uma sala, os lugares de pessoas, em ordem. `nil` quando só o lugar 0 é de alguém.
        var people: [Int]?

        init(options: TrucoOptions, random: SeededGenerator, starter: Int) {
            self.options = options
            self.random = random
            self.starter = starter
            turn = starter
        }

        // MARK: Consulta

        /// Lados a uma mão simples da vitória no começo desta mão.
        ///
        /// Depois da mão o placar já mudou, então vale o que foi guardado ao dar as cartas.
        public internal(set) var specialTeams: [Int] = []

        /// Mão de dez (ou de onze): só um lado está a uma mão da vitória.
        public var specialTeam: Int? { specialTeams.count == 1 ? specialTeams[0] : nil }
        /// Mão de ferro: os dois lados estão.
        public var isIron: Bool { specialTeams.count == 2 }

        public var isMatchOver: Bool { winner != nil }
        public var winner: Int? { games.firstIndex { $0 >= options.length.goal } }
        /// Alguém chegou a doze nesta mão.
        public var isGameOver: Bool { scores.contains { $0 >= TrucoOptions.target } }

        /// Quanto a mão vale agora.
        public var stake: Int { options.ladder.values[step] }
        /// Quanto ela passa a valer se o aumento pedido for aceito.
        public var pendingStake: Int? { phase == .answer ? options.ladder.values[step + 1] : nil }

        /// Quem fala pelo lado. No lado 0 é sempre o jogador humano; no outro, o próximo a jogar. Em uma sala vale o
        /// mesmo para os dois lados: a próxima pessoa da dupla ou, se não há nenhuma, o próximo a jogar.
        func speaker(for team: Int, after seat: Int) -> Int {
            if let people {
                let mates = (1...options.seatCount).map { (seat + $0) % options.seatCount }
                    .filter { options.team(of: $0) == team }
                return mates.first(where: people.contains) ?? mates[0]
            }
            if team == 0 { return 0 }
            let next = (seat + 1) % options.seatCount
            return options.team(of: next) == team ? next : (next + 1) % options.seatCount
        }

        /// O degrau que o lugar pode pedir agora, ou `nil`.
        public func raiseStep(for seat: Int) -> Int? {
            let team = options.team(of: seat)
            let current: Int
            switch phase {
            case .play:
                guard turn == seat, lastRaiser != team else { return nil }
                current = step
            case .answer:
                guard TrucoRules.seatToMove(in: self)?.index == seat else { return nil }
                current = step + 1
            default: return nil
            }
            guard specialTeams.isEmpty, current + 1 < options.ladder.values.count,
                  // Se o valor atual já dá a partida a quem pede, aumentar não faz sentido.
                  scores[team] + options.ladder.values[current] < TrucoOptions.target else { return nil }
            return current + 1
        }

        /// Dá para jogar virada para baixo nesta vaza.
        public var canCover: Bool {
            options.allowsCovered && !isPlayedBlind && phase == .play && tricks.count >= 2
        }

        /// Mão de ferro às cegas: ninguém vê as próprias cartas.
        public var isPlayedBlind: Bool { isIron && options.isIronBlind }

        /// O parceiro mostrou as cartas (mão de dez).
        public func seesPartner(_ seat: Int) -> Bool {
            options.table == .pairs && options.showsPartner && specialTeam == options.team(of: seat)
        }

        public func strength(_ card: Card) -> Int { options.strength(card, vira: vira) }

        /// Quem está ganhando ou ganhou a vaza.
        public func result(of trick: Trick) -> TrickResult {
            TrickResult(trick.plays.map { ($0.seat, $0.isCovered ? -1 : strength($0.card)) }, options: options)
        }

        /// As vazas completas, em ordem.
        public var finishedTricks: [TrickResult] {
            tricks.filter { $0.plays.count == options.seatCount }.map(result)
        }

        /// Todas as cartas da mão, para conferir que nenhuma some.
        public var allCards: [Card] {
            hands.flatMap { $0 } + rest + (vira.map { [$0] } ?? []) + tricks.flatMap { $0.plays.map(\.card) }
        }
    }

    public struct TrickResult: Equatable, Sendable {
        /// Lado vencedor, ou `nil` no empate.
        public let team: Int?
        /// Os lugares com a carta mais alta, na ordem em que jogaram. Dois parceiros podem dividir a vaza.
        public let best: [Int]
        /// Quem abre a próxima.
        public let nextLeader: Int

        init(_ plays: [(seat: Int, strength: Int)], options: TrucoOptions) {
            let top = plays.map(\.strength).max() ?? -1
            best = plays.filter { $0.strength == top }.map(\.seat)
            let teams = Set(best.map(options.team))
            team = teams.count == 1 ? teams.first : nil
            nextLeader = team != nil || options.tieLead != .opener && !best.isEmpty
                ? (team != nil || options.tieLead == .firstTier ? best[0] : best[best.count - 1])
                : plays.first?.seat ?? 0
        }
    }

    enum HandOutcome: Equatable { case undecided, won(Int), tied }

    /// O desfecho da mão pelas vazas já completas. `nil` é vaza empatada.
    static func outcome(of tricks: [Int?]) -> HandOutcome {
        for team in 0...1 where tricks.count(where: { $0 == team }) == 2 { return .won(team) }
        guard let first = tricks.first else { return .undecided }
        if let first {
            // Quem fez a primeira ganha com qualquer empate depois.
            return tricks.dropFirst().contains(nil) ? .won(first) : .undecided
        }
        // Empatou a primeira: vale a próxima que tiver dono.
        if let decided = tricks.compactMap({ $0 }).first { return .won(decided) }
        return tricks.count == 3 ? .tied : .undecided
    }
}
