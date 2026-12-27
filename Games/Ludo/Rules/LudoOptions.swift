import SuiteCore

/// Uma escolha por regra: cada casa joga ludo de um jeito.
public struct LudoOptions: Codable, Hashable, Sendable {
    public enum Exit: String, CaseIterable, Codable, Hashable, Sendable {
        case six, oneOrSix
    }

    public enum Finish: String, CaseIterable, Codable, Hashable, Sendable {
        /// Só anda quem tira o número certo ou menos.
        case exact
        /// O que sobra se anda para trás.
        case bounce
    }

    public enum Shelter: String, CaseIterable, Codable, Hashable, Sendable {
        case starts, startsAndStars
    }

    /// O que valem duas ou mais peças da mesma cor em uma casa comum.
    public enum Tower: String, CaseIterable, Codable, Hashable, Sendable {
        /// Nada: caem todas.
        case weak
        /// Ninguém de fora pode parar ali.
        case safe
        /// Ninguém de fora pode parar nem passar.
        case wall
    }

    /// 2, 3 ou 4.
    public var players = 4
    /// Com quem está em frente. Só com 4.
    public var hasTeams = false
    public var level = ComputerLevel.casual
    /// Todos os lugares são de pessoas neste Mac.
    public var isShared = false

    /// 4 ou 2.
    public var pieces = 4
    public var exit = Exit.oneOrSix
    public var finish = Finish.bounce
    public var shelter = Shelter.starts
    public var tower = Tower.safe
    public var captureRollsAgain = false
    public var arrivalRollsAgain = false
    /// O terceiro seis seguido não anda e passa a vez.
    public var threeSixesPass = false
    /// Quem não tem peça na pista tenta até três vezes.
    public var hasThreeTries = false
    /// Uma peça já começa na casa de saída.
    public var startsOutside = false

    public init() {}

    /// Como nos tabuleiros de papelão brasileiros.
    public static let traditional = LudoOptions()

    /// Como nos aplicativos: casas com estrela, e capturar ou chegar vale outra jogada.
    public static let stars: LudoOptions = {
        var options = LudoOptions()
        options.exit = .six
        options.finish = .exact
        options.shelter = .startsAndStars
        options.captureRollsAgain = true
        options.arrivalRollsAgain = true
        options.threeSixesPass = true
        return options
    }()

    /// Metade das peças e pouca espera.
    public static let quick: LudoOptions = {
        var options = LudoOptions.stars
        options.pieces = 2
        options.exit = .oneOrSix
        options.hasThreeTries = true
        options.startsOutside = true
        return options
    }()

    /// Estas regras com os jogadores de `other`.
    public func seated(like other: LudoOptions) -> LudoOptions {
        var options = self
        (options.players, options.hasTeams, options.level, options.isShared) = (other.players, other.hasTeams, other.level, other.isShared)
        return options
    }

    /// As mesmas opções sem combinações impossíveis.
    public var valid: LudoOptions {
        var options = self
        options.players = min(max(players, 2), 4)
        if options.players != 4 { options.hasTeams = false }
        options.pieces = pieces == 2 ? 2 : 4
        return options
    }
}
