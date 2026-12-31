import Foundation
import SuiteCore

/// Pesos de um nível. Todos veem o mesmo; mudam o que levam em conta, a atenção e o quanto antecipam.
@_spi(Tuning) public struct VeredasSkill: Sendable {
    /// Erro, em pontos, ao comparar jogadas.
    public var noise: Double
    /// Conta quais peças faltam para saber o que ainda pode se fechar.
    public var countsTiles: Bool
    public var usesMeadows: Bool
    /// Quanto pesa o que os outros têm, de 0 a 1.
    public var rivalry: Double
    /// Quanto vale uma bandeirinha na mão no começo da partida.
    public var flagWorth: Double
    /// Jogadas que examina com as respostas de todos até a próxima vez. Zero: não antecipa.
    public var candidates = 0
    /// Sorteios de peças por jogada examinada.
    public var samples = 0

    /// Chance de alguém usar uma peça que serve em uma casa aberta: parte de quem quer fechar, parte dos outros.
    public var reach = 0.5
    public var luck = 0.02
    public var meadowTrust = 0.4
    /// Quanto vale o beija-flor na mão, em pontos, enquanto ainda há onde pousar.
    public var birdWorth = 6.5

    public init(noise: Double, countsTiles: Bool, usesMeadows: Bool, rivalry: Double, flagWorth: Double,
                candidates: Int = 0, samples: Int = 0) {
        self.noise = noise
        self.countsTiles = countsTiles
        self.usesMeadows = usesMeadows
        self.rivalry = rivalry
        self.flagWorth = flagWorth
        self.candidates = candidates
        self.samples = samples
    }

    public static func of(_ level: ComputerLevel) -> VeredasSkill {
        switch level {
        case .iniciante:
            VeredasSkill(noise: 7, countsTiles: false, usesMeadows: false, rivalry: 0, flagWorth: 0.5)
        case .casual:
            VeredasSkill(noise: 3.2, countsTiles: false, usesMeadows: false, rivalry: 0.3, flagWorth: 1.5)
        case .intermediario:
            VeredasSkill(noise: 1.4, countsTiles: false, usesMeadows: true, rivalry: 0.7, flagWorth: 2.5)
        case .forte:
            VeredasSkill(noise: 0.3, countsTiles: true, usesMeadows: true, rivalry: 1, flagWorth: 4)
        case .mestre:
            VeredasSkill(noise: 0, countsTiles: true, usesMeadows: true, rivalry: 1, flagWorth: 4,
                         candidates: 8, samples: 16)
        }
    }
}

/// Estima com quantos pontos cada um termina, só com o que está na mesa e as peças que faltam.
struct VeredasEvaluator {
    let skill: VeredasSkill
    let options: VeredasOptions
    /// Peças que ainda virão.
    private let left: Double
    /// Parte da partida que ainda falta.
    private let future: Double
    /// Chance de uma casa vazia ser preenchida, para cada combinação de bordas exigidas.
    private let chances: [Double]
    /// Quanto vale ter o beija-flor na mão agora.
    private let birdWorth: Double

    init(skill: VeredasSkill, options: VeredasOptions, remaining: [Int]) {
        self.skill = skill
        self.options = options
        let total = remaining.reduce(0, +)
        left = Double(total)
        future = Double(total) / Double(options.tileCount)
        let draws = skill.reach / Double(options.players) + skill.luck
        // Sem contar as peças, supõe que uma casa comum aceita uma parte fixa do que falta.
        var chances = [Double](repeating: 0, count: 1 << 12)
        for demand in chances.indices.dropFirst() {
            let sides = (0..<4).map { demand >> ($0 * 3) & 7 }
            guard sides.allSatisfy({ $0 <= 4 }) else { continue }
            // O rio sempre continua.
            if sides.contains(Int(Terrain.river.rawValue)) { chances[demand] = 1; continue }
            var fitting = 0.0
            if skill.countsTiles {
                for kind in remaining.indices where remaining[kind] > 0 && Tile.all[kind].river == 0 {
                    if Tile.all[kind].rotations.contains(where: { Landscape.fits(kind, $0, demand: demand) }) {
                        fitting += Double(remaining[kind])
                    }
                }
            } else {
                fitting = left * [0, 0.75, 0.35, 0.12, 0.04][sides.count { $0 != 0 }]
            }
            chances[demand] = 1 - exp(-fitting * draws)
        }
        self.chances = chances
        // Mirantes e jardins que ainda devem sair na vez de cada um.
        let nooks = remaining.indices.reduce(0.0) { $0 + (Tile.all[$1].nook == nil ? 0 : Double(remaining[$1])) }
        birdWorth = skill.birdWorth * (1 - exp(-nooks / Double(options.players)))
    }

    /// Vantagem de `player` sobre os outros, em pontos esperados no fim.
    func advantage(of player: Int, on table: VeredasTable) -> Double {
        let totals = expected(on: table)
        guard skill.rivalry > 0 else { return totals[player] }
        var best = -Double.infinity, sum = 0.0
        for (other, total) in totals.enumerated() where other != player {
            best = max(best, total)
            sum += total
        }
        // Com vários adversários, o que está na frente importa mais.
        let mean = sum / Double(totals.count - 1)
        return totals[player] - skill.rivalry * (0.6 * best + 0.4 * mean)
    }

    func expected(on table: VeredasTable) -> [Double] {
        let land = table.land
        var totals = table.scores.map(Double.init)
        // Para cada região, a chance de se fechar.
        var closing = [Double](repeating: 1, count: land.regions.count)
        var seen: [Int] = []
        let watchesMeadows = skill.usesMeadows && options.scoresMeadows

        for (index, placed) in land.tiles.enumerated() {
            let offset = land.offsets[index], tile = placed.tile
            for edge in 0..<4 {
                let local = tile.edgeSegment[(edge - placed.rotation) & 3]
                guard local >= 0 else { continue }
                let next = placed.point.moved(GridDirection(rawValue: edge)!)
                guard land.index(at: next) == nil else { continue }
                let root = land.root(offset + local)
                guard land.regions[root].flags != 0 || (watchesMeadows && land.regions[root].landmark == .forest)
                else { continue }
                // Uma peça só pode fechar dois lados da mesma casa.
                let key = root << 16 | land.cell(next)
                guard !seen.contains(key) else { continue }
                seen.append(key)
                closing[root] *= chances[land.demand(at: next)]
            }
        }

        var freed = [Double](repeating: 0, count: totals.count), birds = freed
        for (index, placed) in land.tiles.enumerated() {
            let offset = land.offsets[index]
            for local in placed.tile.segments.indices {
                let segment = offset + local
                guard land.owners[segment] >= 0 else { continue }
                let root = land.root(segment), region = land.regions[root]
                guard region.landmark != .meadow else { continue }
                var chance = closing[root], value: Double
                switch region.landmark {
                case .lookout, .garden:
                    chance = 1
                    value = 1
                    for row in -1...1 {
                        for column in -1...1 where row != 0 || column != 0 {
                            let point = GridPoint(placed.point.row + row, placed.point.column + column)
                            if land.index(at: point) != nil { value += 1; continue }
                            let demand = land.demand(at: point)
                            // Uma casa ainda sem vizinhas espera outra ser preenchida antes.
                            let filled = demand == 0 ? 0.6 * future : chances[demand]
                            value += filled
                            chance *= filled
                        }
                    }
                default:
                    let size = Double(region.size + region.ipes)
                    let unfinished = options.scoresUnfinished ? size : 0
                    let finished = region.landmark == .forest ? 2 * size : size
                    value = chance * finished + (1 - chance) * unfinished
                }
                let holders = region.winners, owner = Int(land.owners[segment])
                // Duas bandeirinhas na mesma região não contam duas vezes: cada uma leva a sua parte.
                if holders & (1 << owner) != 0 {
                    totals[owner] += value / Double(region.flags >> UInt64(owner * 8) & 0xFF)
                }
                if table.perches.contains(segment) { birds[owner] = chance } else { freed[owner] += chance }
            }
        }

        if watchesMeadows {
            for pair in land.meadowBorders(where: { _ in true }) {
                let field = land.regions[pair >> 16], forest = pair & 0xFFFF
                let chance = land.regions[forest].open == 0 ? 1 : closing[forest] * skill.meadowTrust
                let holders = field.winners
                for player in totals.indices where holders & (1 << player) != 0 { totals[player] += 3 * chance }
            }
        }
        for player in totals.indices {
            // A primeira bandeirinha na mão vale muito mais do que a sétima.
            var worth = 0.0
            for count in 0..<table.flags[player] { worth += 1 / (1 + 0.6 * Double(count)) }
            worth += freed[player] * 0.5 / (1 + 0.6 * Double(table.flags[player]))
            totals[player] += skill.flagWorth * worth * future.squareRoot()
            if !table.perches.isEmpty { totals[player] += birdWorth * (table.hasBirdInHand(player) ? 1 : 0.5 * birds[player]) }
        }
        return totals
    }
}
