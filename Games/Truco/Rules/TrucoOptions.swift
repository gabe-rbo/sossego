import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas divergem é um campo.
public struct TrucoOptions: Codable, Hashable, Sendable {
    public enum Table: String, CaseIterable, Codable, Sendable {
        case pairs, duel

        public var name: String { self == .duel ? "Um contra um" : "Em duplas" }
        public var seatCount: Int { self == .duel ? 2 : 4 }
    }

    public enum Manilhas: String, CaseIterable, Codable, Sendable {
        /// Sempre 4♣, 7♥, A♠ e 7♦.
        case fixed
        /// As quatro cartas do valor seguinte ao da vira.
        case vira

        public var name: String { self == .fixed ? "Fixas" : "Pela vira" }
    }

    public enum Deck: String, CaseIterable, Codable, Sendable {
        case full, clean

        public var name: String { self == .full ? "Sujo (40 cartas)" : "Limpo (sem 4 a 7)" }
    }

    /// Quanto vale a mão em cada degrau: normal, truco, seis, nove e doze.
    public enum Ladder: String, CaseIterable, Codable, Sendable {
        case mineira, mineiraOito, tentos, paulista

        public var values: [Int] {
            switch self {
            case .mineira: [2, 4, 6, 10, 12]
            case .mineiraOito: [2, 4, 8, 10, 12]
            case .tentos: [2, 4, 8, 12]
            case .paulista: [1, 3, 6, 9, 12]
            }
        }

        public var name: String { values.map(String.init).joined(separator: ", ") }
    }

    /// Quem abre a vaza seguinte a um empate.
    public enum TieLead: String, CaseIterable, Codable, Sendable {
        case opener, tier

        public var name: String { self == .opener ? "Quem abriu a vaza" : "Quem empatou" }
    }

    /// O que acontece quando as três vazas empatam.
    public enum AllTied: String, CaseIterable, Codable, Sendable {
        case nobody, first

        public var name: String { self == .nobody ? "Ninguém pontua" : "Ganha quem é mão" }
    }

    // Não são regras: as variantes prontas preservam estes dois.
    public var table: Table
    public var level: ComputerLevel

    public var manilhas: Manilhas
    public var deck: Deck
    public var ladder: Ladder
    public var tieLead: TieLead
    public var allTied: AllTied
    /// Da segunda vaza em diante dá para jogar uma carta virada para baixo, que não vale nada.
    public var allowsCovered: Bool
    /// Na mão de dez (ou de onze), os parceiros veem as cartas um do outro antes de decidir.
    public var showsPartner: Bool
    /// Com os dois lados a uma mão da vitória, ninguém vê as próprias cartas.
    public var isIronBlind: Bool

    public init(
        table: Table = .pairs, level: ComputerLevel = .casual, manilhas: Manilhas = .fixed, deck: Deck = .full,
        ladder: Ladder = .mineira, tieLead: TieLead = .opener, allTied: AllTied = .nobody,
        allowsCovered: Bool = true, showsPartner: Bool = true, isIronBlind: Bool = true
    ) {
        self.table = table
        self.level = level
        self.manilhas = manilhas
        self.deck = deck
        self.ladder = ladder
        self.tieLead = tieLead
        self.allTied = allTied
        self.allowsCovered = allowsCovered
        self.showsPartner = showsPartner
        self.isIronBlind = isIronBlind
    }

    public static let mineiro = TrucoOptions()
    public static let paulista = TrucoOptions(manilhas: .vira, ladder: .paulista)

    public static let presets: [(name: String, options: TrucoOptions)] = [
        ("Mineiro", .mineiro), ("Paulista", .paulista),
    ]

    /// As regras de `preset` com a mesa e o nível atuais.
    public func with(rulesOf preset: TrucoOptions) -> TrucoOptions {
        var result = preset
        (result.table, result.level) = (table, level)
        return result
    }

    // MARK: Consequências

    /// A partida vai sempre a doze.
    public static let target = 12

    public var seatCount: Int { table.seatCount }
    /// Parceiros sentam frente a frente. Com dois jogadores, cada um é o seu lado.
    public func team(of seat: Int) -> Int { seat % 2 }

    /// Placar em que falta uma mão simples: 10 no mineiro, 11 no paulista.
    public var specialScore: Int { Self.target - ladder.values[0] }

    // MARK: Cartas

    /// Do mais fraco ao mais forte, sem contar as manilhas.
    static let order: [Rank] = [.four, .five, .six, .seven, .queen, .jack, .king, .ace, .two, .three]

    var ranks: [Rank] { deck == .full ? Self.order : Array(Self.order.dropFirst(4)) }

    /// O baralho desta mesa. No limpo com manilhas fixas, as manilhas baixas ficam.
    public var cards: [Card] {
        [Card].decks().filter { ranks.contains($0.rank!) || (manilhas == .fixed && Self.fixedManilha($0) != nil) }
    }

    /// Naipes do mais fraco ao mais forte: ouros, espadas, copas, paus.
    private static func suitPower(_ suit: Suit) -> Int {
        switch suit {
        case .diamonds: 0
        case .spades: 1
        case .hearts: 2
        case .clubs: 3
        }
    }

    private static func fixedManilha(_ card: Card) -> Int? {
        let isManilha = switch card.suit! {
        case .clubs: card.rank == .four
        case .hearts, .diamonds: card.rank == .seven
        case .spades: card.rank == .ace
        }
        return isManilha ? suitPower(card.suit!) : nil
    }

    /// O valor das manilhas nesta mão, quando vêm da vira.
    public func manilhaRank(vira: Card?) -> Rank? {
        guard manilhas == .vira, let rank = vira?.rank, let index = ranks.firstIndex(of: rank) else { return nil }
        return ranks[(index + 1) % ranks.count]
    }

    /// De 0 (o quatro) a 9 (o três); as manilhas vão de 10 a 13 e nunca empatam.
    public func strength(_ card: Card, vira: Card?) -> Int {
        let manilha = manilhas == .fixed ? Self.fixedManilha(card)
            : card.rank == manilhaRank(vira: vira) ? Self.suitPower(card.suit!) : nil
        return manilha.map { 10 + $0 } ?? Self.order.firstIndex(of: card.rank!)!
    }

    public func isManilha(_ card: Card, vira: Card?) -> Bool { strength(card, vira: vira) >= 10 }
}
