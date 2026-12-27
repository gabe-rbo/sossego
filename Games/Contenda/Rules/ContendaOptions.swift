import SuiteCore

/// Uma partida: quem joga, onde e com que regras. Cada regra que muda de mesa para mesa é um campo.
public struct ContendaOptions: Codable, Hashable, Sendable {
    public enum Map: String, CaseIterable, Codable, Sendable { case innerSea, twoShores }

    /// O que é preciso para vencer.
    public enum Aim: String, CaseIterable, Codable, Sendable {
        /// Cada um recebe um objetivo que os outros não veem.
        case secret
        /// Ter três quintos do mapa.
        case share
        /// Ser o último.
        case all
    }

    /// Quanto vale uma troca de cartas.
    public enum Exchange: String, CaseIterable, Codable, Sendable {
        /// Cada troca da mesa vale mais que a anterior.
        case growing
        /// Depende só das figuras.
        case fixed
        /// Joga-se sem cartas.
        case none
    }

    public enum Redeploy: String, CaseIterable, Codable, Sendable {
        /// Quantas vezes quiser entre vizinhas, e cada tropa uma vez só.
        case neighbors
        /// Uma vez só, por qualquer caminho de terras próprias.
        case path
    }

    public var players = 4
    public var level = ComputerLevel.casual
    public var map = Map.innerSea
    public var aim = Aim.secret
    /// Dados de quem defende: 3 ou 2.
    public var defenseDice = 3
    /// Uma tropa por vez a cada tantas terras.
    public var landsPerTroop = 2
    /// Tropas em cada terra no começo.
    public var opening = 1
    /// O bônus de uma região só entra nela.
    public var keepsBonusHome = true
    public var exchange = Exchange.growing
    /// Quem conquista leva no máximo as tropas que lançaram dados. Sem isso, leva quantas quiser.
    public var limitsAdvance = true
    public var redeploy = Redeploy.neighbors
    /// Na primeira rodada ninguém ataca.
    public var opensInPeace = true
    /// Rodadas até contar as terras, ou 0 para jogar até o fim. O limite evita que exércitos enormes
    /// se vigiem para sempre. Entre adversários fortes, quase toda partida acaba bem antes; entre iniciantes, muitas chegam lá.
    public var rounds = 30

    public init() {}

    public static let playerRange = 2...6
    public static let openings = [1, 2, 3]
    public static let roundLimits = [0, 10, 15, 20, 30]

    /// Objetivos secretos, defesa com três dados e bônus preso à região.
    public static let classic = ContendaOptions()

    /// Dois dados na defesa, um só remanejamento longo e conquista de boa parte do mapa.
    public static let open: ContendaOptions = {
        var options = ContendaOptions()
        options.aim = .share
        options.defenseDice = 2
        options.landsPerTroop = 3
        options.opening = 3
        options.keepsBonusHome = false
        options.limitsAdvance = false
        options.redeploy = .path
        options.opensInPeace = false
        return options
    }()

    /// Objetivos secretos com fim marcado.
    public static let quick: ContendaOptions = {
        var options = ContendaOptions()
        options.defenseDice = 2
        options.opening = 2
        options.limitsAdvance = false
        options.opensInPeace = false
        options.rounds = 10
        return options
    }()

    /// As regras de `rules` com as pessoas, o nível e o mapa daqui.
    public func with(rulesOf rules: Self) -> Self {
        var next = rules
        (next.players, next.level, next.map) = (players, level, map)
        return next
    }

    /// Tropas a mais na primeira vez, por lugar depois de quem começa. Começar é uma vantagem: em 400 partidas entre
    /// computadores iguais, sem isto, quem começava vencia 72% a dois, 46% a três e 40% a quatro. Com isto, perto do acaso.
    var lateBonus: Int {
        let most = switch players {
        case 2: 5
        case 3: 3
        case 4: 2
        default: 1
        }
        return opensInPeace ? most : (most + 1) / 2
    }

    /// Um arquivo mexido não deve virar uma partida impossível.
    var isValid: Bool {
        Self.playerRange.contains(players) && (2...3).contains(defenseDice) && (2...3).contains(landsPerTroop)
            && Self.openings.contains(opening) && (0...99).contains(rounds)
    }

    public var world: World { map.world }
}

extension ContendaOptions.Map {
    public var world: World { self == .innerSea ? .innerSea : .twoShores }
}
