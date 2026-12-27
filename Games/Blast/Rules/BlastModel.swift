import SuiteCore

/// As regras que dá para escolher.
public struct BlastOptions: Codable, Hashable, Sendable {
    public enum Arena: String, Codable, CaseIterable, Hashable, Sendable {
        case pillars, galleries, crossroads, yard

        public var name: String {
            switch self {
            case .pillars: "Pilares"
            case .galleries: "Galerias"
            case .crossroads: "Encruzilhada"
            case .yard: "Curral"
            }
        }
    }

    /// Pessoas no mesmo teclado: 1 ou 2.
    public var people = 1
    /// Tatus do computador. Com a pessoa, fecham de dois a quatro.
    public var computers = 3
    public var level: ComputerLevel = .casual
    /// Rodadas que dão a partida.
    public var wins = 3
    /// `nil` troca de pedreira a cada rodada.
    public var arena: Arena?
    /// Segundos até a chuva começar a alagar.
    public var seconds = 90
    /// Se caem os reforços de coice, casco e unha.
    public var kick = true
    public var shell = true
    public var dig = true

    public init() {}

    public var seats: Int { people + computers }

    /// As opções dentro dos limites: de dois a quatro tatus, com uma ou duas pessoas.
    public var normalized: BlastOptions {
        var result = self
        result.people = min(max(people, 1), 2)
        result.computers = min(max(computers, result.people == 1 ? 1 : 0), 4 - result.people)
        result.wins = min(max(wins, 1), 9)
        result.seconds = min(max(seconds, 20), 600)
        return result
    }
}

public enum BlastTile: UInt8, Codable, Hashable, Sendable {
    case floor, rock, crate, water
}

/// O que sai dos caixotes.
public enum BlastItem: UInt8, Codable, CaseIterable, Hashable, Sendable {
    /// Estouro uma casa mais longo.
    case powder
    /// Mais uma bomba de cada vez.
    case satchel
    /// Anda mais depressa.
    case sandals
    /// Empurrar uma bomba a manda deslizando.
    case kick
    /// Aguenta um estouro.
    case shell
    /// Cava um caixote andando contra ele.
    case claw

    public var name: String {
        switch self {
        case .powder: "Pólvora"
        case .satchel: "Bornal"
        case .sandals: "Alpercata"
        case .kick: "Coice"
        case .shell: "Casco"
        case .claw: "Unha"
        }
    }

    public var explanation: String {
        switch self {
        case .powder: "o estouro vai uma casa mais longe"
        case .satchel: "um pote a mais de cada vez"
        case .sandals: "o tatu anda mais depressa"
        case .kick: "andar contra um pote o manda deslizando"
        case .shell: "aguenta um estouro"
        case .claw: "cava um caixote sem gastar pote"
        }
    }
}

/// Uma bomba no chão ou deslizando. As posições são em unidades: `BlastRules.unit` por casa.
public struct BlastBomb: Codable, Hashable, Sendable {
    public var owner: Int
    public var x: Int
    public var y: Int
    /// Passos até estourar.
    public var timer: Int
    /// Casas que o estouro alcança em cada direção.
    public var range: Int
    public var slide: GridDirection?

    public init(owner: Int, cell: Int, timer: Int = BlastRules.fuse, range: Int = 2) {
        self.owner = owner
        x = BlastRules.center(cell).x
        y = BlastRules.center(cell).y
        self.timer = timer
        self.range = range
    }

    public var cell: Int { BlastRules.cell(x: x, y: y) }
}

public struct BlastTatu: Codable, Hashable, Sendable {
    public var x: Int
    public var y: Int
    public var facing: GridDirection = .down
    /// A direção que a pessoa ou o computador está segurando.
    public var holding: GridDirection?
    /// A casa para onde um clique mandou.
    public var goal: Int?
    public var isAlive = true
    public var capacity = 1
    public var range = 2
    public var sandals = 0
    public var kick = false
    public var shell = false
    public var claws = 0
    /// Passos sem se ferir, depois de o casco quebrar.
    public var invulnerable = 0
    /// Há quantos passos está cavando.
    public var digging = 0
    /// Passos desde que caiu, para a animação.
    public var fallen = 0

    public init(cell: Int) {
        x = BlastRules.center(cell).x
        y = BlastRules.center(cell).y
    }

    public var cell: Int { BlastRules.cell(x: x, y: y) }
    /// Unidades andadas por passo.
    public var speed: Int { 12 + 2 * sandals }
}

public struct BlastState: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        /// A contagem antes da rodada.
        case ready
        case playing
        /// Sobrou um ou nenhum; o que já está aceso ainda estoura.
        case ending
        /// A partida acabou.
        case over
    }

    public var options: BlastOptions
    public var random: SeededGenerator
    public var round = 1
    public var arena: BlastOptions.Arena
    public var tiles: [BlastTile]
    public var items: [BlastItem?]
    public var bombs: [BlastBomb] = []
    public var tatus: [BlastTatu]
    /// Passos que o fogo ainda dura em cada casa.
    public var flames: [UInt8]
    public var wins: [Int]
    public var phase = Phase.ready
    /// Passos jogados nesta rodada.
    public var clock = 0
    /// Passos que faltam na contagem ou no fim da rodada.
    public var wait = BlastRules.readyTicks
    /// Quem levou a última rodada; `nil` é empate.
    public var roundWinner: Int?
    /// Quem levou a partida; `nil` é empate. Só vale com `phase == .over`.
    public var champion: Int?
    /// O que cada computador lembra. Os lugares das pessoas não usam a sua.
    public var memories: [BlastMemory]

    public func isPerson(_ seat: Int) -> Bool { seat < options.people }
    public var alive: [Int] { tatus.indices.filter { tatus[$0].isAlive } }
    /// Há pessoa jogando e nenhuma continua de pé.
    public var peopleAreOut: Bool { !(0..<options.people).contains { tatus[$0].isAlive } }
}

public enum BlastInput: Codable, Hashable, Sendable {
    /// A direção que a pessoa está segurando, ou nenhuma.
    case hold(player: Int, direction: GridDirection?)
    case drop(player: Int)
    /// Andar até uma casa, pelo clique.
    case go(player: Int, cell: Int)
}
