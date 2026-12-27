import SuiteCore

/// O computador da batalha naval. Os níveis só mudam onde ele atira; as frotas são sorteadas do mesmo jeito em todos.
public struct BatalhaNavalComputer: ComputerPlayer {
    public typealias Rules = BatalhaNavalRules

    public let level: ComputerLevel
    /// Frotas imaginadas a cada tiro do Mestre.
    static let samples = 1200

    public init(level: ComputerLevel) { self.level = level }

    public func chooseMove(
        from sea: BatalhaNavalObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> BatalhaNavalRules.Move {
        try Task.checkCancellation()
        // Os dois primeiros níveis ainda atiram em volta de navios afundados.
        let chart = Chart(sea, readsWakes: level >= .intermediario)
        let target: Int? = switch level {
        // Nem sempre lembra de terminar o que começou.
        case .iniciante: random.chance(1, in: 2) ? chart.nearHit(&random) : nil
        case .casual: chart.nearHit(&random)
        case .intermediario: chart.nearHit(&random, followsLines: true)
        case .forte: chart.nearHit(&random, followsLines: true) ?? chart.spaced(&random)
        case .mestre: chart.likeliest(try chart.imaginedFleets(Self.samples, &random) ?? chart.densities(), &random)
        }
        guard let index = target ?? random.element(of: chart.open.indices) else { throw CancellationError() }
        return .fire(chart.harbor.point(index))
    }
}

/// O mar visto por quem atira, em conjuntos de casas.
struct Chart {
    let harbor: Harbor
    /// Casas onde ainda pode haver navio e que ainda não receberam tiro.
    let open: Cells
    /// Acertos em navios que ainda não se sabe que afundaram.
    let hits: Cells
    /// Os lugares que cada navio ainda flutuando pode ocupar, na ordem de `lengths`.
    let berths: [[Berth]]
    let lengths: [Int]

    /// `readsWakes`: sabe que em volta de um navio afundado só há água, quando eles não se encostam.
    init(_ sea: BatalhaNavalObservation, readsWakes: Bool = true) {
        harbor = sea.options.harbor
        var shut = Cells(), hits = Cells(), unknown = Cells()
        for (index, mark) in sea.marks.enumerated() {
            switch mark {
            case .unknown: unknown.insert(index)
            case .miss: shut.insert(index)
            case .hit: hits.insert(index)
            case .sunk:
                shut.insert(index)
                if readsWakes { shut = shut | harbor.berths(1).first { $0.cells.contains(index) }!.reach }
            }
        }
        self.hits = hits
        lengths = sea.afloat
        berths = sea.afloat.map { length in
            sea.options.harbor.berths(length).filter {
                // Se o afundamento fosse avisado, um navio todo atingido já teria aparecido.
                !$0.cells.meets(shut) && !(sea.options.announcesSunk && $0.cells.subtracting(hits).isEmpty)
            }
        }
        let clear = unknown.subtracting(shut)
        open = clear.isEmpty ? unknown : clear
    }

    // MARK: Palpites simples

    /// Uma casa ao lado de um acerto. Seguindo linhas, prefere continuar dois acertos em fila.
    func nearHit(_ random: inout SeededGenerator, followsLines: Bool = false) -> Int? {
        var near: [Int] = [], inLine: [Int] = []
        for hit in hits.indices.map(harbor.point) {
            for (row, col) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                let next = GridPoint(hit.row + row, hit.column + col), back = GridPoint(hit.row - row, hit.column - col)
                guard harbor.size.contains(next), open.contains(harbor.index(next)) else { continue }
                near.append(harbor.index(next))
                if harbor.size.contains(back), hits.contains(harbor.index(back)) { inLine.append(harbor.index(next)) }
            }
        }
        return random.element(of: followsLines && !inLine.isEmpty ? inLine : near)
    }

    /// Uma casa de um xadrez largo o bastante para o menor navio não escapar.
    func spaced(_ random: inout SeededGenerator) -> Int? {
        let step = max(2, lengths.min() ?? 2)
        return random.element(of: open.indices.filter { index in
            let point = harbor.point(index)
            return (point.row + point.column) % step == 0
        })
    }

    // MARK: Probabilidades

    /// De quantos modos cada casa pode ter um navio, um navio de cada vez, sem ver se os outros cabem.
    func densities() -> [Double] {
        var totals = [Double](repeating: 0, count: harbor.size.count)
        for list in berths {
            for berth in list {
                let covered = (berth.cells & hits).count
                // Com acertos abertos, só interessam os lugares que passam por eles.
                guard covered > 0 || hits.isEmpty else { continue }
                let weight = covered == 0 ? 1 : Double(covered * covered)
                for index in berth.cells.indices { totals[index] += weight }
            }
        }
        return totals
    }

    /// A chance de haver navio em cada casa, contada em frotas inteiras coerentes com todos os tiros. `nil` se nenhuma
    /// foi encontrada.
    ///
    /// Cada frota é sorteada passo a passo e pesa o produto do número de escolhas de cada passo, o que corrige o fato
    /// de umas frotas saírem mais que outras. Primeiro vêm os navios que explicam os acertos, depois os demais.
    func imaginedFleets(_ samples: Int, _ random: inout SeededGenerator) throws -> [Double]? {
        var totals = [Double](repeating: 0, count: harbor.size.count)
        var found = 0
        var choices: [(slot: Int, berth: Int)] = []
        // Com muitos acertos soltos, boa parte das tentativas não fecha.
        for attempt in 0..<samples * 8 where found < samples {
            if attempt & 127 == 0 { try Task.checkCancellation() }
            var left = Array(lengths.indices), taken = Cells(), fleet = Cells(), uncovered = hits, weight = 1.0
            var isPossible = true
            while isPossible, !left.isEmpty {
                let isCovering = !uncovered.isEmpty
                let hit = isCovering ? uncovered.first : 0
                choices.removeAll(keepingCapacity: true)
                var previous = 0
                for slot in left {
                    // Navios do mesmo tamanho são iguais: basta tentar um deles.
                    if isCovering, lengths[slot] == previous { continue }
                    previous = lengths[slot]
                    for (index, berth) in berths[slot].enumerated()
                    where !berth.cells.meets(taken) && (!isCovering || berth.cells.contains(hit)) {
                        choices.append((slot, index))
                    }
                    if !isCovering { break }
                }
                guard let choice = random.element(of: choices) else {
                    isPossible = false
                    break
                }
                weight *= Double(choices.count)
                // Navios iguais postos em ordem repetem a mesma frota.
                if !isCovering { weight /= Double(left.count { lengths[$0] == lengths[choice.slot] }) }
                let berth = berths[choice.slot][choice.berth]
                left.removeAll { $0 == choice.slot }
                taken = taken | berth.reach
                fleet = fleet | berth.cells
                uncovered = uncovered.subtracting(berth.cells)
            }
            guard isPossible, uncovered.isEmpty else { continue }
            found += 1
            for index in fleet.indices { totals[index] += weight }
        }
        return found > 0 ? totals : nil
    }

    /// A casa aberta de maior valor; entre iguais, qualquer uma.
    func likeliest(_ values: [Double], _ random: inout SeededGenerator) -> Int? {
        guard let best = open.indices.map({ values[$0] }).max() else { return nil }
        return random.element(of: open.indices.filter { values[$0] >= best * 0.999_999 })
    }
}
