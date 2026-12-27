import ArcadeKit
import SuiteCore

public enum BondesInput: Codable, Equatable, Sendable {
    /// O trajeto inteiro de uma linha. Vazio, apaga a linha.
    case setRoute(line: Int, stops: [Int], isLoop: Bool)
    /// Usa um bonde da garagem ou compra outro.
    case addTram(line: Int)
    case addTrailer(line: Int)
    /// Devolve um bonde à garagem, com os reboques.
    case removeTram(line: Int)
    case buyLine
    case buyBridge
    case buyShelter(stop: Int)
}

/// Por que um trajeto não vale.
public enum RouteProblem: Equatable, Sendable {
    case invalid
    case needsBridge(missing: Int)
}

public enum BondesRules: RealtimeRules {
    public static let rulesVersion = 1
    public static let defaultOptions = BondesOptions()
    public static let acceptsInputWhilePaused = true

    /// Passos para uma pessoa subir ou descer.
    private static let exchangeTime = 8
    /// Passos atrás de outro bonde até passar por ele. Só uma linha com bondes demais chega a isso.
    private static let patience = 300
    private static let acceleration = Timetable.topSpeed / 45

    public static func status(of state: BondesState) -> GameStatus {
        state.closedStop == nil ? .playing : .finished(.lost)
    }

    // MARK: Começo

    public static func newGame(options: BondesOptions, seed: UInt64) throws -> BondesState {
        var state = BondesState(
            options: options, lines: Array(repeating: Line(), count: 3), spareTrams: 3,
            bridges: Town.all[options.town].bridges, coins: options.pace.startingCoins,
            random: SeededGenerator(seed: seed))
        state.landmarks = state.random.shuffled(Place.landmarks)
        for _ in 0..<3 { open(&state) }
        state.nextOpening = Int(options.pace.openingInterval * 60 * 0.6)
        state.timetable.rebuild(for: state)
        return state
    }

    // MARK: Ações

    /// `nil` se o trajeto vale. A tela usa a mesma função enquanto o jogador desenha.
    public static func problem(line: Int, stops: [Int], isLoop: Bool, in state: BondesState) -> RouteProblem? {
        guard state.lines.indices.contains(line), stops.allSatisfy(state.stops.indices.contains) else { return .invalid }
        if stops.isEmpty { return isLoop ? .invalid : nil }
        guard stops.count >= (isLoop ? 3 : 2), Set(stops).count == stops.count else { return .invalid }
        let missing = state.bridgesNeeded(replacing: line, with: stops, isLoop: isLoop) - state.bridges
        return missing > 0 ? .needsBridge(missing: missing) : nil
    }

    public static func apply(_ input: BondesInput, to state: inout BondesState) -> Bool {
        guard state.closedStop == nil else { return false }
        switch input {
        case .setRoute(let line, let stops, let isLoop):
            guard problem(line: line, stops: stops, isLoop: isLoop, in: state) == nil else { return false }
            let old = state.lines[line]
            guard old.stops != stops || old.isLoop != isLoop else { return false }
            state.lines[line].stops = stops
            state.lines[line].isLoop = isLoop
            if stops.isEmpty {
                while retire(line: line, &state) {}
            } else if !old.isDrawn, state.spareTrams > 0 {
                state.spareTrams -= 1
                place(on: line, &state)
            }
            state.revision += 1
        case .addTram(let line):
            guard isDrawn(line, state) else { return false }
            if state.spareTrams > 0 { state.spareTrams -= 1 } else if !pay(.tram, &state) { return false }
            place(on: line, &state)
        case .addTrailer(let line):
            guard isDrawn(line, state),
                  let index = state.trams.indices.filter({ state.trams[$0].line == line })
                      .min(by: { state.trams[$0].trailers < state.trams[$1].trailers }),
                  state.trams[index].trailers < Tram.maxTrailers else { return false }
            if state.spareTrailers > 0 { state.spareTrailers -= 1 } else if !pay(.trailer, &state) { return false }
            state.trams[index].trailers += 1
        case .removeTram(let line):
            guard state.lines.indices.contains(line), retire(line: line, &state) else { return false }
        case .buyLine:
            guard state.lines.count < BondesState.maxLines, pay(.line, &state) else { return false }
            state.lines.append(Line())
        case .buyBridge:
            guard pay(.bridge, &state) else { return false }
            state.bridges += 1
        case .buyShelter(let stop):
            guard state.stops.indices.contains(stop), !state.stops[stop].hasShelter, pay(.shelter, &state) else {
                return false
            }
            state.stops[stop].hasShelter = true
        }
        state.timetable.rebuild(for: state)
        return true
    }

    private static func isDrawn(_ line: Int, _ state: BondesState) -> Bool {
        state.lines.indices.contains(line) && state.lines[line].isDrawn
    }

    private static func pay(_ item: Purchase, _ state: inout BondesState) -> Bool {
        let price = state.price(of: item)
        guard state.coins >= price else { return false }
        state.coins -= price
        state.bought[item.rawValue] += 1
        return true
    }

    /// Põe um bonde no ponto da linha mais longe dos outros.
    private static func place(on number: Int, _ state: inout BondesState) {
        let line = state.lines[number]
        let others = state.trams.filter { $0.line == number }.compactMap { line.stops.firstIndex(of: $0.to) }
        func gap(_ index: Int) -> Int {
            others.map { other in
                let gap = abs(other - index)
                return line.isLoop ? min(gap, line.stops.count - gap) : gap
            }.min() ?? 0
        }
        let index = line.stops.indices.max { gap($0) < gap($1) } ?? 0
        // Em linhas circulares, metade dos bondes roda em cada sentido.
        let origin = line.stops[line.next(after: index, direction: others.count % 2 == 0 ? -1 : 1).index]
        let stop = line.stops[index]
        state.trams.append(Tram(id: state.nextTram, line: number, from: origin, to: stop, previous: origin,
                                travelled: state.track(origin, stop).length, wait: 20, fading: 20))
        state.nextTram += 1
    }

    /// Recolhe o bonde mais novo da linha. Quem estava nele desce no ponto mais próximo do caminho.
    private static func retire(line: Int, _ state: inout BondesState) -> Bool {
        guard let index = state.trams.lastIndex(where: { $0.line == line }) else { return false }
        let tram = state.trams.remove(at: index)
        for rider in tram.riders { drop(rider, at: tram.to, &state) }
        state.spareTrams += 1
        state.spareTrailers += tram.trailers
        return true
    }

    private static func drop(_ rider: Place, at stop: Int, _ state: inout BondesState) {
        if state.stops[stop].place == rider {
            state.delivered += 1
            state.coins += 1
            state.stops[stop].servedAt = state.clock
        } else {
            state.stops[stop].waiting.append(rider)
        }
    }

    // MARK: Passo

    public static func tick(_ state: inout BondesState) {
        guard state.closedStop == nil else { return }
        if !state.timetable.isReady { state.timetable.rebuild(for: state) }
        state.clock += 1
        let width = viewWidth(stops: state.stops.count)
        if state.viewWidth < width { state.viewWidth = min(width, state.viewWidth + 0.035) }
        if state.clock >= state.nextOpening, state.stops.count < BondesState.maxStops {
            open(&state)
            let growth = 1 + Double(state.stops.count) * 0.03
            state.nextOpening = state.clock + Int(state.options.pace.openingInterval * 60 * growth)
            state.timetable.rebuild(for: state)
        }
        for index in state.stops.indices { receive(at: index, &state) }
        for index in state.trams.indices { move(index, &state) }
        for index in state.stops.indices { crowd(at: index, &state) }
    }

    private static func receive(at index: Int, _ state: inout BondesState) {
        guard state.clock >= state.stops[index].nextArrival else { return }
        let pace = state.options.pace
        let mean = pace.arrivalInterval / (1 + Double(state.clock) / 60 / pace.doublingTime)
        // De metade a uma vez e meia do intervalo médio.
        state.stops[index].nextArrival = state.clock + Int(mean * 60 * Double(500 + state.random.int(below: 1001)) / 1000)
        // No modo sem fim, quem vê uma fila dessas desiste.
        guard state.stops[index].waiting.count < 35 else { return }
        let own = state.stops[index].place
        var weights = [Int](repeating: 0, count: Place.allCases.count)
        for stop in state.stops where stop.place != own {
            let kind = stop.place.rawValue
            weights[kind] = weights[kind] == 0 ? 4 : min(8, weights[kind] + 1)
        }
        var pick = state.random.int(below: max(1, weights.reduce(0, +)))
        guard let kind = weights.firstIndex(where: { weight in
            pick -= weight
            return pick < 0
        }) else { return }
        state.stops[index].waiting.append(Place(rawValue: kind)!)
        state.arrived += 1
    }

    private static func crowd(at index: Int, _ state: inout BondesState) {
        let step = 1 / (state.options.pace.tolerance * 60)
        if state.stops[index].isCrowded {
            state.stops[index].crowding = min(1, state.stops[index].crowding + step)
            if state.stops[index].crowding >= 1, !state.options.isEndless { state.closedStop = index }
        } else if state.stops[index].crowding > 0 {
            state.stops[index].crowding = max(0, state.stops[index].crowding - step * 1.5)
        }
    }

    // MARK: Bondes

    private static func move(_ index: Int, _ state: inout BondesState) {
        if state.trams[index].fading > 0 { state.trams[index].fading -= 1 }
        guard state.trams[index].isStopped else { return run(index, &state) }
        state.trams[index].wait -= 1
        guard state.trams[index].wait <= 0 else { return }

        let tram = state.trams[index], stop = tram.to, line = state.lines[tram.line]
        guard let position = line.stops.firstIndex(of: stop) else { return relocate(index, &state) }
        let direction = line.direction(at: position, from: tram.from)
        let departure = line.next(after: position, direction: direction).direction
        func ride(_ place: Place) -> Double {
            state.timetable.rideTime(line: tram.line, index: position, direction: departure, to: place)
        }
        if let rider = tram.riders.firstIndex(where: { place in
            // Quem ficou sem caminho desce, para não ocupar o banco para sempre.
            place == state.stops[stop].place || ride(place) >= Timetable.never || state.timetable.waitTime(at: stop, to: place) + 0.5 < ride(place)
        }) {
            state.trams[index].wait = exchangeTime
            return drop(state.trams[index].riders.remove(at: rider), at: stop, &state)
        }
        if tram.riders.count < tram.capacity, let person = state.stops[stop].waiting.firstIndex(where: { place in
            let time = ride(place)
            return time < Timetable.never && time <= state.timetable.waitTime(at: stop, to: place) + 0.01
        }) {
            state.trams[index].wait = exchangeTime
            return state.trams[index].riders.append(state.stops[stop].waiting.remove(at: person))
        }
        let next = line.stops[line.next(after: position, direction: direction).index]
        state.trams[index].previous = tram.from
        state.trams[index].from = stop
        state.trams[index].to = next
        state.trams[index].travelled = 0
        state.trams[index].speed = 0
        state.trams[index].isStopped = false
    }

    private static func run(_ index: Int, _ state: inout BondesState) {
        let length = state.track(state.trams[index].from, state.trams[index].to).length
        let left = length - state.trams[index].travelled, speed = state.trams[index].speed
        let gap = state.trams[index].wait < patience ? gap(ahead: index, length: length, state) : .infinity
        guard gap > 0 else {
            state.trams[index].speed = 0
            state.trams[index].wait += 1
            return
        }
        let change = speed * speed / (2 * acceleration) >= min(left, gap) ? -acceleration : acceleration
        state.trams[index].speed = min(Timetable.topSpeed, max(acceleration, speed + change), gap)
        state.trams[index].travelled += state.trams[index].speed
        guard state.trams[index].travelled >= length else { return }
        state.trams[index].travelled = length
        state.trams[index].speed = 0
        state.trams[index].isStopped = true
        state.trams[index].wait = 12
    }

    /// Espaço até o último carro do bonde da mesma linha que vai à frente, no mesmo sentido.
    private static func gap(ahead index: Int, length: Double, _ state: BondesState) -> Double {
        let tram = state.trams[index]
        var gap = Double.infinity
        for (number, other) in state.trams.enumerated() where number != index && other.line == tram.line {
            var place = other.travelled
            if other.from == tram.from, other.to == tram.to {
                guard place > tram.travelled || place == tram.travelled && number < index else { continue }
            } else if other.from == tram.to, other.previous == tram.from, other.to != tram.from {
                place += length
            } else { continue }
            gap = min(gap, place - Double(other.trailers + 1) * Tram.coupling - tram.travelled)
        }
        return gap
    }

    /// A linha mudou e não passa mais aqui: todos descem e o bonde recomeça no ponto mais próximo dela.
    private static func relocate(_ index: Int, _ state: inout BondesState) {
        let tram = state.trams[index], here = state.stops[tram.to].position, line = state.lines[tram.line]
        if !tram.riders.isEmpty {
            state.trams[index].wait = exchangeTime / 2
            return drop(state.trams[index].riders.removeFirst(), at: tram.to, &state)
        }
        let position = line.stops.indices.min {
            (state.stops[line.stops[$0]].position - here).length < (state.stops[line.stops[$1]].position - here).length
        }!
        let origin = line.stops[line.next(after: position, direction: -1).index]
        state.trams[index].from = origin
        state.trams[index].previous = origin
        state.trams[index].to = line.stops[position]
        state.trams[index].travelled = state.track(origin, line.stops[position]).length
        state.trams[index].wait = 20
        state.trams[index].fading = 20
        state.timetable.rebuild(for: state)
    }

    // MARK: Pontos novos

    private static func viewWidth(stops: Int) -> Double {
        switch stops {
        case ..<6: 13
        case ..<10: 16
        case ..<15: 19.5
        case ..<21: 23
        default: Town.width
        }
    }

    private static func open(_ state: inout BondesState) {
        let count = state.stops.count
        let place: Place
        if count < 3 {
            place = Place.common[count]
        } else if count >= 6, count % 4 == 2, !state.landmarks.isEmpty {
            place = state.landmarks.removeLast()
        } else {
            let draw = state.random.int(below: 20)
            place = draw < 9 ? .home : draw < 15 ? .market : .school
        }
        let width = viewWidth(stops: count + 1), height = width * Town.height / Town.width
        // A fila fica à direita do ponto e precisa caber na tela.
        let left = Town.center.x - width / 2 + 1, top = Town.center.y - height / 2 + 1
        for attempt in 0..<400 {
            let position = Vector(left + (width - 3.4) * Double(state.random.int(below: 1001)) / 1000,
                                  top + (height - 2) * Double(state.random.int(below: 1001)) / 1000)
            let spacing = attempt < 200 ? 2.5 : 2.0
            guard !state.town.isShore(position, margin: 0.75),
                  state.stops.allSatisfy({ ($0.position - position).length >= spacing }) else { continue }
            let first = state.clock + 60 * (3 + count + state.random.int(below: 4)) / (count < 3 ? 1 : count / 3)
            return state.stops.append(Stop(place: place, position: position, openedAt: state.clock, nextArrival: first))
        }
    }
}
