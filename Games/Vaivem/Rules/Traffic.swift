import ArcadeKit

/// O movimento dos carros.
///
/// Um carro sempre está atravessando uma casa, de um lado a outro, pela direita. Só entra na próxima se
/// ninguém estiver no caminho; em um cruzamento, também espera quem cruza a sua frente e só avança se couber
/// do outro lado.
enum Traffic {
    static let topSpeed = 2.1 / 60
    private static let acceleration = topSpeed / 22
    private static let braking = topSpeed / 14
    /// Passos de espera até ignorar a falta de espaço na saída, e depois qualquer preferência. Sem isto, um
    /// quarteirão cheio poderia travar para sempre.
    private static let patience = 150
    private static let despair = 720
    /// Passos até os outros darem a volta em quem parou no meio de um cruzamento.
    private static let stuck = 90

    /// Quem está em cada casa, em listas encadeadas dentro de dois vetores.
    private struct Crowd {
        var first = [Int16](repeating: -1, count: Hex.count)
        var next: [Int16]

        init(_ cars: [Car]) {
            next = Array(repeating: -1, count: cars.count)
            for index in cars.indices { if cars[index].viaduct == nil, let cell = cars[index].cell { add(index, cell) } }
        }

        mutating func add(_ car: Int, _ cell: Int) {
            next[car] = first[cell]
            first[cell] = Int16(car)
        }

        mutating func remove(_ car: Int, _ cell: Int) {
            if first[cell] == Int16(car) { return first[cell] = next[car] }
            var index = Int(first[cell])
            while index >= 0 {
                if next[index] == Int16(car) { return next[index] = next[car] }
                index = Int(next[index])
            }
        }

        func contains(_ cell: Int, where test: (Int) -> Bool) -> Bool {
            var index = Int(first[cell])
            while index >= 0 {
                if test(index) { return true }
                index = Int(next[index])
            }
            return false
        }
    }

    /// Se dois percursos na mesma casa se cruzam ou terminam na mesma saída.
    ///
    /// Em volta do hexágono, no sentido horário, cada lado tem primeiro a faixa que entra e depois a que sai.
    /// Dois percursos se cruzam quando as pontas de um separam as do outro.
    static func conflicts(_ entryA: Int, _ exitA: Int, _ entryB: Int, _ exitB: Int) -> Bool {
        if exitA == exitB { return true }
        if max(entryA, exitA, entryB, exitB) == Car.viaductSide { return true }
        let a = entryA * 2, b = exitA * 2 + 1
        func isBetween(_ port: Int) -> Bool { a < b ? port > a && port < b : port > a || port < b }
        return isBetween(entryB * 2) != isBetween(exitB * 2 + 1)
    }

    /// Se um carro na rotatória está chegando em frente à entrada `side`, girando no sentido anti-horário.
    private static func isPassing(_ car: Car, _ side: Int) -> Bool {
        guard max(car.entry, car.exit, side) < Car.viaductSide else { return car.travelled < 0.6 }
        let steps = (car.entry - side + 6) % 6, turn = (car.entry - car.exit + 5) % 6 + 1
        let gap = Double(steps) / Double(turn) - car.travelled
        return steps < turn && gap > -0.12 && gap < 0.3
    }

    static func tick(_ state: inout VaivemState) {
        var crowd = Crowd(state.cars)
        for index in state.cars.indices {
            if state.cars[index].viaduct != nil {
                fly(index, &state, &crowd)
            } else if state.cars[index].cell != nil {
                drive(index, &state, &crowd)
            } else {
                leave(index, &state, &crowd)
            }
        }
    }

    // MARK: Decisões

    /// Saída da casa `cell` que mais aproxima do destino, ou `nil` se não há caminho.
    static func exit(for car: Car, at cell: Int, entry: Int, _ state: inout VaivemState) -> Int? {
        let table: [Float]
        switch car.task {
        case .going(let shop):
            if state.shops[shop].gate == cell { return state.shops[shop].door }
            table = state.atlas.shopTable(shop, state)
        case .returning: table = state.atlas.homeTable(car.home, state)
        default: return nil
        }
        var best: (cost: Float, side: Int)?
        func offer(_ side: Int, _ next: Int, _ extra: Float) {
            // Dar meia-volta só compensa se o outro caminho for bem mais longo.
            let cost = table[next] + extra + (side == entry ? 4 : 0)
            if cost < Atlas.far, best == nil || cost < best!.cost { best = (cost, side) }
        }
        for side in 0..<6 where state.isLinked(cell, side) {
            guard let next = Hex.neighbor(cell, side) else { continue }
            // Só entra na construção que procura: a casa dele, ou nenhuma.
            if state.isBuilt[next], next != state.homes[car.home].cell || car.task.isGoing { continue }
            offer(side, next, 0)
        }
        if state.atlas.viaduct[cell] >= 0 {
            let bridge = state.viaducts[Int(state.atlas.viaduct[cell])]
            offer(Car.viaductSide, bridge.other(than: cell), Float(bridge.length) * 0.45)
        }
        return best?.side
    }

    /// Volta para casa de repente: a rua sumiu ou não há mais caminho.
    static func recall(_ index: Int, _ state: inout VaivemState) {
        if case .going(let shop) = state.cars[index].task { state.shops[shop].reserved -= 1 }
        state.cars[index] = Car(home: state.cars[index].home, restsUntil: state.clock + 60)
    }

    /// Se o carro pode começar a atravessar `cell`.
    private static func canEnter(_ index: Int, _ cell: Int, entry: Int, exit: Int, _ state: VaivemState, _ crowd: Crowd) -> Bool {
        let cars = state.cars, waited = cars[index].waited
        if crowd.contains(cell, where: { $0 != index && cars[$0].entry == entry && cars[$0].travelled < Car.length }) {
            return waited > despair * 2
        }
        guard state.atlas.degree[cell] > 2, waited < despair else { return true }
        let isRound = state.atlas.isRoundabout[cell]
        // Na rotatória todos giram para o mesmo lado: importa quem sai pelo mesmo lugar ou está passando em frente.
        if crowd.contains(cell, where: { other in
            other != index && cars[other].entry != entry && cars[other].waited < stuck && (isRound
                ? cars[other].exit == exit && cars[other].travelled < 0.5 || isPassing(cars[other], entry)
                : cars[other].travelled < 0.72 && conflicts(entry, exit, cars[other].entry, cars[other].exit))
        }) { return false }
        guard waited < patience else { return true }
        // Quem espera há bem mais tempo em outra rua passa primeiro.
        for side in 0..<6 where side != entry && state.isLinked(cell, side) {
            guard let next = Hex.neighbor(cell, side) else { continue }
            if crowd.contains(next, where: { other in
                cars[other].exit == Hex.opposite(side) && cars[other].travelled > 0.8
                    && cars[other].waited > waited + 50 && cars[other].waited < patience
            }) { return false }
        }
        // Não para em cima do cruzamento.
        guard exit != Car.viaductSide, let beyond = Hex.neighbor(cell, exit), !state.isBuilt[beyond] else { return true }
        let side = Hex.opposite(exit)
        return !crowd.contains(beyond) { cars[$0].entry == side && cars[$0].travelled < Car.length + 0.1 && cars[$0].speed < topSpeed * 0.4 }
            && !crowd.contains(cell) { $0 != index && cars[$0].exit == exit && cars[$0].speed < topSpeed * 0.4 }
    }

    // MARK: Movimento

    /// Sai de casa ou do comércio, se houver lugar na rua.
    private static func leave(_ index: Int, _ state: inout VaivemState, _ crowd: inout Crowd) {
        let car = state.cars[index]
        let cell: Int, entry: Int
        switch car.task {
        case .idle: return
        case .visiting(let shop, let until):
            guard state.clock >= until else { return }
            state.shops[shop].orders -= 1
            state.shops[shop].reserved -= 1
            state.shops[shop].servedAt = state.clock
            state.delivered += 1
            state.coins += 1
            return state.cars[index].task = .returning(from: shop)
        case .going:
            let start = state.homes[car.home].cell
            guard let side = (0..<6).first(where: { state.isLinked(start, $0) }), let next = Hex.neighbor(start, side) else {
                return recall(index, &state)
            }
            (cell, entry) = (next, Hex.opposite(side))
        case .returning(let shop):
            (cell, entry) = (state.shops[shop].gate, state.shops[shop].door)
        }
        guard let exit = exit(for: car, at: cell, entry: entry, &state) else { return recall(index, &state) }
        state.cars[index].waited += 1
        guard canEnter(index, cell, entry: entry, exit: exit, state, crowd) else { return }
        state.cars[index].cell = cell
        state.cars[index].entry = entry
        state.cars[index].exit = exit
        state.cars[index].travelled = 0
        state.cars[index].speed = topSpeed * 0.4
        state.cars[index].waited = 0
        crowd.add(index, cell)
    }

    private static func drive(_ index: Int, _ state: inout VaivemState, _ crowd: inout Crowd) {
        let car = state.cars[index], cell = car.cell!, left = 1 - car.travelled
        // Destino além da saída: outra casa de rua, o viaduto, ou uma construção, onde sempre cabe.
        let goal: Int? = if car.exit == Car.viaductSide {
            state.atlas.viaduct[cell] < 0 ? nil : state.viaducts[Int(state.atlas.viaduct[cell])].other(than: cell)
        } else {
            Hex.neighbor(cell, car.exit)
        }
        guard let goal else { return recall(index, &state) }
        let isBuilding = car.exit != Car.viaductSide && state.isBuilt[goal]

        // Distância livre até o carro da frente, nesta casa ou na próxima.
        var free = Double.infinity
        var other = Int(crowd.first[cell])
        while other >= 0 {
            let ahead = state.cars[other]
            if other != index, ahead.entry == car.entry || ahead.exit == car.exit,
               ahead.travelled > car.travelled || ahead.travelled == car.travelled && other < index {
                free = min(free, ahead.travelled - car.travelled - Car.length)
            }
            other = Int(crowd.next[other])
        }
        var next: (entry: Int, exit: Int)?
        if car.exit == Car.viaductSide {
            // No viaduto só importa quem acabou de subir.
            for ahead in state.cars where ahead.viaduct != nil && ahead.cell == cell {
                free = min(free, left + ahead.travelled - Car.length)
            }
        } else if !isBuilding {
            let entry = Hex.opposite(car.exit)
            other = Int(crowd.first[goal])
            while other >= 0 {
                if state.cars[other].entry == entry { free = min(free, left + state.cars[other].travelled - Car.length) }
                other = Int(crowd.next[other])
            }
            if left < 0.4 {
                guard let exit = exit(for: car, at: goal, entry: entry, &state) else { return recall(index, &state) }
                if canEnter(index, goal, entry: entry, exit: exit, state, crowd) { next = (entry, exit) } else {
                    free = min(free, left - 0.02)
                }
            }
        }

        if car.waited > despair * 2 { free = max(free, 0.1) }
        // Cruzamento comum é lento; a rotatória quase não atrasa.
        let limit = topSpeed * (state.atlas.degree[cell] < 3 ? 1 : state.atlas.isRoundabout[cell] ? 0.85 : 0.5)
        let safe = free <= 0 ? 0 : min(free, (2 * braking * free).squareRoot())
        let speed = min(car.speed + acceleration, limit, safe)
        state.cars[index].speed = speed
        state.cars[index].waited = speed < topSpeed * 0.05 ? car.waited + 1 : 0
        state.cars[index].travelled += speed
        guard state.cars[index].travelled >= 1 else { return }

        let extra = state.cars[index].travelled - 1
        if isBuilding {
            crowd.remove(index, cell)
            state.cars[index].cell = nil
            state.cars[index].speed = 0
            state.cars[index].waited = 0
            if case .going(let shop) = car.task {
                state.cars[index].task = .visiting(shop: shop, until: state.clock + 50)
            } else {
                state.cars[index].task = .idle
                state.cars[index].restsUntil = state.clock + 30
            }
        } else if car.exit == Car.viaductSide {
            crowd.remove(index, cell)
            state.cars[index].viaduct = Int(state.atlas.viaduct[cell])
            state.cars[index].travelled = extra
        } else if let next {
            enter(index, goal, next, extra, &state, &crowd)
        } else {
            state.cars[index].travelled = 1 - 1e-6
            state.cars[index].speed = 0
        }
    }

    private static func enter(_ index: Int, _ cell: Int, _ way: (entry: Int, exit: Int), _ extra: Double,
                              _ state: inout VaivemState, _ crowd: inout Crowd) {
        if state.cars[index].viaduct == nil, let old = state.cars[index].cell { crowd.remove(index, old) }
        state.cars[index].viaduct = nil
        state.cars[index].cell = cell
        state.cars[index].entry = way.entry
        state.cars[index].exit = way.exit
        state.cars[index].travelled = extra
        state.cars[index].waited = 0
        crowd.add(index, cell)
    }

    private static func fly(_ index: Int, _ state: inout VaivemState, _ crowd: inout Crowd) {
        let car = state.cars[index], bridge = state.viaducts[car.viaduct!]
        let goal = bridge.other(than: car.cell!), left = bridge.length - car.travelled
        var free = Double.infinity
        for (other, ahead) in state.cars.enumerated() where other != index && ahead.viaduct == car.viaduct && ahead.cell == car.cell {
            if ahead.travelled > car.travelled || ahead.travelled == car.travelled && other < index {
                free = min(free, ahead.travelled - car.travelled - Car.length)
            }
        }
        var next: (entry: Int, exit: Int)?
        if left < 1 {
            guard let exit = exit(for: car, at: goal, entry: Car.viaductSide, &state) else { return recall(index, &state) }
            if canEnter(index, goal, entry: Car.viaductSide, exit: exit, state, crowd) { next = (Car.viaductSide, exit) } else {
                free = min(free, left - 0.02)
            }
        }
        if car.waited > despair * 2 { free = max(free, 0.1) }
        let safe = free <= 0 ? 0 : min(free, (2 * braking * free).squareRoot())
        let speed = min(car.speed + acceleration, topSpeed * 2.2, safe)
        state.cars[index].speed = speed
        state.cars[index].waited = speed < topSpeed * 0.05 ? car.waited + 1 : 0
        state.cars[index].travelled += speed
        guard state.cars[index].travelled >= bridge.length else { return }
        if let next {
            state.cars[index].speed = min(speed, topSpeed)
            enter(index, goal, next, 0, &state, &crowd)
        } else {
            state.cars[index].travelled = bridge.length - 1e-6
            state.cars[index].speed = 0
        }
    }

    // MARK: Mudanças nas ruas

    /// Depois de uma obra: quem perdeu a rua volta para casa e os outros escolhem a saída de novo.
    static func reroute(_ state: inout VaivemState) {
        for index in state.cars.indices {
            let car = state.cars[index]
            guard let cell = car.cell, car.viaduct == nil else { continue }
            guard state.isPaved(cell) else {
                recall(index, &state)
                continue
            }
            // Já passou do meio e a saída ainda existe: segue em frente e decide na próxima casa.
            let isOpen: Bool
            if car.exit == Car.viaductSide {
                isOpen = state.atlas.viaduct[cell] >= 0
            } else if case .going(let shop) = car.task, state.shops[shop].gate == cell, car.exit == state.shops[shop].door {
                isOpen = true
            } else {
                isOpen = state.isLinked(cell, car.exit) && Hex.neighbor(cell, car.exit).map { !state.isBuilt[$0] || $0 == state.homes[car.home].cell } ?? false
            }
            if isOpen, car.travelled > 0.35 { continue }
            if let exit = exit(for: car, at: cell, entry: car.entry, &state) { state.cars[index].exit = exit } else { recall(index, &state) }
        }
    }
}

extension Car.Task {
    var isGoing: Bool { if case .going = self { true } else { false } }
}
