import SuiteCore

/// Um pedido dos moradores, com prêmio e sem prazo.
public struct Request: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Praças ligadas a uma rua.
        case parks
        /// Porcentagem de moradores com escola, com posto de saúde e longe da fumaça.
        case school, clinic, cleanAir
        /// Dinheiro em caixa.
        case savings
        /// Lotes no nível mais alto.
        case tallHomes, bigShops, bigWorks
        /// Porcentagem do valor médio dos bairros.
        case comfort
    }

    public let kind: Kind
    public let goal: Int
    public let reward: Int

    public func progress(in town: AlvaraState) -> Int {
        let survey = town.survey
        func lots(_ block: Block) -> Int { town.blocks.indices.count { town.blocks[$0] == block && town.levels[$0] == 3 } }
        func residents(_ isServed: (Int) -> Bool) -> Int {
            guard survey.population > 0 else { return 0 }
            let served = town.blocks.indices.reduce(0) {
                town.blocks[$1] == .homes && isServed($1) ? $0 + Block.homes.capacity(level: Int(town.levels[$1])) : $0
            }
            return served * 100 / survey.population
        }
        return switch kind {
        case .parks: town.blocks.indices.count { town.blocks[$0] == .park && survey.access[$0] >= 0 }
        case .school: residents { survey.hasSchool[$0] }
        case .clinic: residents { survey.hasClinic[$0] }
        case .cleanAir: residents { survey.pollution[$0] < 10 }
        case .savings: max(0, town.money)
        case .tallHomes: lots(.homes)
        case .bigShops: lots(.shops)
        case .bigWorks: lots(.works)
        case .comfort: survey.population > 0 ? survey.comfort : 0
        }
    }

    /// Sorteia um pedido ainda não atendido que caiba no tamanho da cidade.
    static func draw(for town: AlvaraState, _ random: inout SeededGenerator) -> Request? {
        let stage = town.milestone, reward = 600 * stage + 400
        func ask(_ kind: Kind, from stage: Int, _ goal: (Int) -> Int) -> Request? {
            guard town.milestone >= stage else { return nil }
            let now = Request(kind: kind, goal: 0, reward: 0).progress(in: town), goal = goal(now)
            return goal > now ? Request(kind: kind, goal: goal, reward: reward) : nil
        }
        let all = [
            ask(.parks, from: 1) { $0 + 1 + stage },
            ask(.school, from: 1) { min(90, max(50, ($0 + 15) / 10 * 10)) },
            ask(.clinic, from: 2) { min(90, max(40, ($0 + 15) / 10 * 10)) },
            ask(.cleanAir, from: 1) { min(95, max(50, ($0 + 14) / 5 * 5)) },
            ask(.savings, from: 1) { max(3000 * stage, ($0 / 1000 + 2 * stage) * 1000) },
            ask(.tallHomes, from: 2) { $0 + 4 * stage },
            ask(.bigShops, from: 2) { $0 + 2 * stage },
            ask(.bigWorks, from: 2) { $0 + 3 * stage },
            ask(.comfort, from: 1) { min(85, max(45, ($0 + 9) / 5 * 5)) },
        ].compactMap(\.self)
        return random.element(of: all)
    }
}
