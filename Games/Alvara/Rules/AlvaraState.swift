import Foundation
import SuiteCore

public enum Terrain: String, Codable, CaseIterable, Sendable {
    case valley, hills, coast, island
}

public enum Challenge: Int, Codable, CaseIterable, Sendable {
    case calm, normal, tight, harsh

    /// O dinheiro do primeiro dia.
    public var funds: Int { [20000, 14000, 11000, 9000][rawValue] }
    /// Quanto custa manter a cidade, em porcentagem.
    var upkeep: Int { [80, 100, 120, 140][rawValue] }
}

public struct AlvaraOptions: Codable, Hashable, Sendable {
    public var terrain: Terrain
    public var challenge: Challenge
    /// Três meses no vermelho encerram o mandato, em vez de trazer uma intervenção.
    public var canFail: Bool

    public init(terrain: Terrain = .valley, challenge: Challenge = .normal, canFail: Bool = false) {
        self.terrain = terrain
        self.challenge = challenge
        self.canFail = canFail
    }
}

/// A última obra, para desfazê-la enquanto é recente.
struct Work: Codable, Equatable, Sendable {
    var cells: [Int]
    var blocks: [Block]
    var levels: [UInt8]
    var ground: [Ground]
    var price: Int
    var day: Int
}

/// As contas de um mês.
public struct Balance: Codable, Equatable, Sendable {
    public var income = 0
    public var upkeep = 0
}

public struct AlvaraState: Equatable, Sendable {
    public static let ticksPerDay = 90
    public static let daysPerMonth = 10
    public static let taxes = 0...20
    public static let patience = 3

    public let options: AlvaraOptions
    public internal(set) var ground: [Ground]
    public internal(set) var blocks: [Block]
    public internal(set) var levels: [UInt8]
    /// Dias seguidos de problema em cada lote.
    var strain: [UInt8]
    public internal(set) var clock = 0
    public internal(set) var money: Int
    public internal(set) var tax = 9
    /// Quantos marcos de população já foram alcançados.
    public internal(set) var milestone = 0
    /// A população que cada marco pede neste mapa.
    public let goals: [Int]
    public internal(set) var lastMonth = Balance()
    /// População no fim de cada mês.
    public internal(set) var history: [Int] = []
    public internal(set) var monthsInDebt = 0
    public internal(set) var interventions = 0
    /// Enquanto durar a intervenção, o imposto é do Estado.
    public internal(set) var interventionEnds = 0
    public internal(set) var hasFailed = false
    /// O que os moradores pedem agora.
    public internal(set) var request: Request?
    public internal(set) var requestsMet = 0
    /// Sobe a cada obra: a tela só refaz o que não se mexe quando ele muda.
    public internal(set) var revision = 0
    var lastWork: Work?
    var random: SeededGenerator
    /// Calculado, nunca salvo.
    public internal(set) var survey = Survey()

    init(options: AlvaraOptions, ground: [Ground], random: SeededGenerator) {
        self.options = options
        self.ground = ground
        self.random = random
        blocks = Array(repeating: .empty, count: Land.count)
        levels = Array(repeating: 0, count: Land.count)
        strain = levels
        money = options.challenge.funds
        let room = ground.count { $0 != .water }
        goals = [200, 900, 2500, 6000].map { max(150, $0 * min(1200, room) / 1200 / 50 * 50) }
        survey = Survey(of: self)
    }

    public var day: Int { clock / Self.ticksPerDay }
    public var month: Int { day / Self.daysPerMonth }
    public var isUnderIntervention: Bool { month < interventionEnds }

    /// Dá para voltar atrás por alguns dias; em pausa, sem pressa.
    public var canUndo: Bool { lastWork.map { day - $0.day < 8 } ?? false }

    /// O que a cidade arrecada e gasta por mês do jeito que está.
    public var forecast: Balance {
        let base = survey.population * 6 + survey.jobs * 8
        let cost = blocks.reduce(0) { $0 + $1.upkeep }
        return Balance(income: base * tax / 100, upkeep: cost * options.challenge.upkeep / 100)
    }
}

extension AlvaraState: Codable {
    private enum Key: String, CodingKey {
        case options, ground, blocks, levels, strain, clock, money, tax, milestone, goals, lastMonth, history
        case monthsInDebt, interventions, interventionEnds, hasFailed, request, requestsMet, revision, lastWork, random
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Key.self)
        try box.encode(options, forKey: .options)
        try box.encode(Data(ground.map(\.rawValue)), forKey: .ground)
        try box.encode(Data(blocks.map(\.rawValue)), forKey: .blocks)
        try box.encode(Data(levels), forKey: .levels)
        try box.encode(Data(strain), forKey: .strain)
        try box.encode(clock, forKey: .clock)
        try box.encode(money, forKey: .money)
        try box.encode(tax, forKey: .tax)
        try box.encode(milestone, forKey: .milestone)
        try box.encode(goals, forKey: .goals)
        try box.encode(lastMonth, forKey: .lastMonth)
        try box.encode(history, forKey: .history)
        try box.encode(monthsInDebt, forKey: .monthsInDebt)
        try box.encode(interventions, forKey: .interventions)
        try box.encode(interventionEnds, forKey: .interventionEnds)
        try box.encode(hasFailed, forKey: .hasFailed)
        try box.encodeIfPresent(request, forKey: .request)
        try box.encode(requestsMet, forKey: .requestsMet)
        try box.encode(revision, forKey: .revision)
        try box.encodeIfPresent(lastWork, forKey: .lastWork)
        try box.encode(random, forKey: .random)
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        func cells<T>(_ key: Key, _ make: (UInt8) -> T?) throws -> [T] {
            let values = try [UInt8](box.decode(Data.self, forKey: key)).compactMap(make)
            guard values.count == Land.count else {
                throw DecodingError.dataCorruptedError(forKey: key, in: box, debugDescription: "mapa inválido")
            }
            return values
        }
        options = try box.decode(AlvaraOptions.self, forKey: .options)
        ground = try cells(.ground) { Ground(rawValue: $0) }
        blocks = try cells(.blocks) { Block(rawValue: $0) }
        levels = try cells(.levels) { $0 <= 3 ? $0 : nil }
        strain = try cells(.strain) { $0 }
        clock = try box.decode(Int.self, forKey: .clock)
        money = try box.decode(Int.self, forKey: .money)
        tax = try box.decode(Int.self, forKey: .tax)
        milestone = try box.decode(Int.self, forKey: .milestone)
        goals = try box.decode([Int].self, forKey: .goals)
        lastMonth = try box.decode(Balance.self, forKey: .lastMonth)
        history = try box.decode([Int].self, forKey: .history)
        monthsInDebt = try box.decode(Int.self, forKey: .monthsInDebt)
        interventions = try box.decode(Int.self, forKey: .interventions)
        interventionEnds = try box.decode(Int.self, forKey: .interventionEnds)
        hasFailed = try box.decode(Bool.self, forKey: .hasFailed)
        request = try box.decodeIfPresent(Request.self, forKey: .request)
        requestsMet = try box.decode(Int.self, forKey: .requestsMet)
        revision = try box.decode(Int.self, forKey: .revision)
        lastWork = try box.decodeIfPresent(Work.self, forKey: .lastWork)
        random = try box.decode(SeededGenerator.self, forKey: .random)
        survey = Survey(of: self)
    }
}
