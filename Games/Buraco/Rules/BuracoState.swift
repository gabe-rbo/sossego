import CardCore
import SuiteCore

extension BuracoRules {
    public enum Phase: String, Codable, Sendable {
        /// Falta comprar do monte ou levar o lixo.
        case draw
        /// Pode baixar jogos; a vez termina com um descarte.
        case play
        /// A rodada acabou e o placar está à mostra.
        case over
    }

    /// O que um lado fez em uma rodada. A soma é `total`.
    public struct TeamResult: Codable, Equatable, Sendable {
        public var cards = 0
        public var canastras = 0
        public var goingOut = 0
        public var morto = 0
        public var inHand = 0

        public var total: Int { cards + canastras + goingOut + morto + inHand }
    }

    public struct HandResult: Codable, Equatable, Sendable {
        public var teams: [TeamResult]
        /// Quem bateu, ou `nil` se o monte acabou.
        public var wentOut: Int?
    }

    /// A última vez de um lugar, para a tela contar o que aconteceu. Não revela nada escondido.
    public struct TurnRecord: Codable, Equatable, Sendable {
        /// Zero se comprou do monte.
        public var takenFromPile = 0
        public var laid = 0
        public var tookMorto = false
        public var discard: Card?
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: BuracoOptions
        var random: SeededGenerator
        /// Começa em 1.
        public internal(set) var handNumber = 1
        /// Lugar que abre a rodada.
        public internal(set) var starter: Int
        public internal(set) var scores = [0, 0]
        public internal(set) var results: [HandResult] = []

        /// A última carta é a próxima a sair.
        public internal(set) var stock: [Card] = []
        /// A última carta é a de cima.
        public internal(set) var pile: [Card] = []
        public internal(set) var mortos: [[Card]] = []
        public internal(set) var hands: [[Card]] = []
        /// Jogos baixados por lado.
        public internal(set) var melds: [[Meld]] = [[], []]
        public internal(set) var tookMorto = [false, false]
        public internal(set) var turn: Int
        public internal(set) var phase = Phase.draw
        /// Levou um lixo de uma carta só: não pode devolver a mesma carta nesta vez.
        public internal(set) var blocked: Card?
        /// Cartas que todos viram ir para cada mão, pelo lixo, e que ainda estão lá.
        public internal(set) var known: [[Card]] = []
        public internal(set) var turns: [TurnRecord] = []

        public var team: Int { options.team(of: turn) }

        init(options: BuracoOptions, random: SeededGenerator, starter: Int) {
            self.options = options
            self.random = random
            self.starter = starter
            turn = starter
        }

        // MARK: Consultas

        public func canTakeMorto(team: Int) -> Bool { !tookMorto[team] && !mortos.isEmpty }

        /// Se o lado pode bater com os jogos que tem na mesa. Se o morto dele virou monte, só falta a canastra.
        public func canGoOut(team: Int) -> Bool {
            (tookMorto[team] || mortos.isEmpty) && melds[team].contains { $0.allowsGoingOut(options) }
        }

        /// Se terminar agora sem o morto custa pontos a este lado.
        func losesWithoutMorto(team: Int) -> Bool {
            switch options.mortoPenalty {
            case .never: false
            case .ifOtherTook: tookMorto[1 - team]
            case .always: true
            }
        }

        /// A primeira baixada deste lado ainda precisa somar o mínimo da mesa.
        public func needsOpening(team: Int) -> Bool {
            melds[team].isEmpty && options.needsOpening(score: scores[team])
        }

        /// Todas as cartas, cada uma uma vez.
        public var allCards: [Card] {
            stock + pile + mortos.flatMap { $0 } + hands.flatMap { $0 } + melds.flatMap { $0 }.flatMap(\.cards)
        }

        /// O que cada lado ganharia se a rodada acabasse agora.
        public func result(wentOut: Int?) -> HandResult {
            let teams = (0..<2).map { team -> TeamResult in
                var result = TeamResult()
                for meld in melds[team] {
                    result.cards += options.points(meld.cards)
                    result.canastras += meld.bonus(options)
                }
                if let wentOut, options.team(of: wentOut) == team { result.goingOut = options.goingOutPoints }
                if !tookMorto[team], losesWithoutMorto(team: team) { result.morto = -100 }
                for seat in hands.indices where options.team(of: seat) == team {
                    result.inHand -= options.points(hands[seat])
                }
                return result
            }
            return HandResult(teams: teams, wentOut: wentOut)
        }

        /// Lado que venceu a partida, `nil` se ela continua ou terminou empatada.
        public var winner: Int? {
            guard isMatchOver, scores[0] != scores[1] else { return nil }
            return scores[0] > scores[1] ? 0 : 1
        }

        /// Empate com os pontos da partida atingidos pede mais uma rodada; em rodada única, vale o empate.
        public var isMatchOver: Bool {
            guard phase == .over else { return false }
            if options.target == .singleHand { return true }
            return max(scores[0], scores[1]) >= options.target.rawValue && scores[0] != scores[1]
        }
    }
}
