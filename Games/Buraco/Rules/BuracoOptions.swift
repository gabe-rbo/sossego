import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas brasileiras divergem é um campo.
public struct BuracoOptions: Codable, Hashable, Sendable {
    public enum Table: String, CaseIterable, Codable, Sendable {
        case duel, pairs

        public var name: String { self == .duel ? "Um contra um" : "Em duplas" }
        public var seatCount: Int { self == .duel ? 2 : 4 }
    }

    /// Que cartas podem formar trinca. O 2 é sempre curinga em uma trinca, nunca o valor dela.
    public enum SetRule: String, CaseIterable, Codable, Sendable {
        case none, aces, acesAndKings, any

        public var name: String {
            switch self {
            case .none: "Não valem"
            case .aces: "Só de ases"
            case .acesAndKings: "De ases e de reis"
            case .any: "De qualquer valor"
            }
        }

        func allows(_ rank: Rank) -> Bool {
            switch self {
            case .none: false
            case .aces: rank == .ace
            case .acesAndKings: rank == .ace || rank == .king
            case .any: rank != .two
            }
        }
    }

    public enum Pile: String, CaseIterable, Codable, Sendable {
        /// Só a carta de cima aparece, e quem leva o lixo precisa usá-la na hora.
        case closed
        /// Todas aparecem e o lixo pode ser levado sem condição.
        case open

        public var name: String { self == .closed ? "Fechado" : "Aberto" }
    }

    /// A canastra que a dupla precisa ter para bater.
    public enum GoingOut: String, CaseIterable, Codable, Sendable {
        case any, clean

        public var name: String { self == .any ? "Limpa ou suja" : "Só limpa" }
    }

    public enum Jokers: String, CaseIterable, Codable, Sendable {
        case none, twenty, fifty

        public var name: String {
            switch self {
            case .none: "Sem coringas"
            case .twenty: "Valem 20"
            case .fifty: "Valem 50"
            }
        }
    }

    public enum Target: Int, CaseIterable, Codable, Sendable {
        case singleHand = 0, short = 1500, standard = 3000, long = 5000

        public var name: String { self == .singleHand ? "Uma rodada" : "\(rawValue.formatted(.number.locale(.init(identifier: "pt_BR")))) pontos" }
    }

    // Não são regras: as variantes prontas preservam estes três.
    public var table: Table
    public var level: ComputerLevel
    public var target: Target

    public var sets: SetRule
    public var pile: Pile
    /// No lixo fechado, a carta de cima também pode ir para um jogo já baixado.
    public var pileFitsMelds: Bool
    public var goingOut: GoingOut
    /// Bater exige descartar a última carta. Não vale para pegar o morto.
    public var mustDiscardToGoOut: Bool
    /// O 2 que servia de curinga vira carta comum, e a canastra fica limpa, quando a sequência do naipe
    /// dele chega à posição certa.
    public var twosCanTurnNatural: Bool
    /// Canastra limpa de 13 cartas vale 500 e a de ás a ás, 1000.
    public var bigCanastras: Bool
    public var jokers: Jokers
    /// Pontos do 2: 10 ou 20.
    public var twoPoints: Int
    /// Bônus por bater: 100 ou 50.
    public var goingOutPoints: Int
    /// Quem não pega o morto, tendo o outro lado pegado, perde 100.
    public var mortoPenalty: Bool
    /// A partir da metade dos pontos da partida, a primeira baixada da rodada precisa somar 75.
    public var vulnerable: Bool

    public init(
        table: Table = .duel, level: ComputerLevel = .casual, target: Target = .short,
        sets: SetRule = .any, pile: Pile = .closed, pileFitsMelds: Bool = true, goingOut: GoingOut = .any,
        mustDiscardToGoOut: Bool = false, twosCanTurnNatural: Bool = true, bigCanastras: Bool = true,
        jokers: Jokers = .twenty, twoPoints: Int = 10, goingOutPoints: Int = 100, mortoPenalty: Bool = true,
        vulnerable: Bool = false
    ) {
        self.table = table
        self.level = level
        self.target = target
        self.sets = sets
        self.pile = pile
        self.pileFitsMelds = pileFitsMelds
        self.goingOut = goingOut
        self.mustDiscardToGoOut = mustDiscardToGoOut
        self.twosCanTurnNatural = twosCanTurnNatural
        self.bigCanastras = bigCanastras
        self.jokers = jokers
        self.twoPoints = twoPoints
        self.goingOutPoints = goingOutPoints
        self.mortoPenalty = mortoPenalty
        self.vulnerable = vulnerable
    }

    /// Com trinca, e bate com canastra suja.
    public static let closed = BuracoOptions()
    /// "Sem trinca, bate limpa".
    public static let stbl = BuracoOptions(sets: .none, goingOut: .clean)
    public static let open = BuracoOptions(sets: .none, pile: .open, goingOut: .clean)

    public static let presets: [(name: String, options: BuracoOptions)] = [
        ("Fechado", .closed), ("STBL", .stbl), ("Aberto", .open),
    ]

    /// As regras de `preset` com a mesa, o nível e a duração atuais.
    public func with(rulesOf preset: BuracoOptions) -> BuracoOptions {
        var result = preset
        (result.table, result.level, result.target) = (table, level, target)
        return result
    }

    // MARK: Consequências

    public var seatCount: Int { table.seatCount }
    /// Com dois jogadores, cada um é o seu próprio lado.
    public func team(of seat: Int) -> Int { seat % 2 }

    /// Pontos da carta, na mesa ou na mão.
    public func points(_ card: Card) -> Int {
        guard let rank = card.rank else { return jokers == .fifty ? 50 : 20 }
        switch rank {
        case .ace: return 15
        case .two: return twoPoints
        case .three, .four, .five, .six, .seven: return 5
        default: return 10
        }
    }

    public func points(_ cards: some Sequence<Card>) -> Int { cards.reduce(0) { $0 + points($1) } }

    /// Pontos que a primeira baixada precisa somar quando o lado está vulnerável.
    public static let openingMinimum = 75

    func needsOpening(score: Int) -> Bool {
        vulnerable && target != .singleHand && score * 2 >= target.rawValue
    }
}
