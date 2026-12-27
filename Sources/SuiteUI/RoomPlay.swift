import Foundation
import RoomCore
import SuiteCore

public enum RoomRole {
    /// Este Mac abriu a sala e conduz a partida.
    case host(HostRoom)
    case guest(GuestRoom)
}

/// O que `RoomRules` diz de um jogo, sem exigir dele que `R` seja de sala: assim as telas dos outros jogos não mudam.
struct RoomPlay<R: GameRules> {
    let seatCount: (R.Options) -> Int
    let roomOptions: (R.Options) -> R.Options
    let newGame: @Sendable (R.Options, UInt64) throws -> R.State
    let seating: (Set<Int>, R.State) -> R.State?
    let hostSeat: (R.State) -> Seat
    let seatToMove: (R.State) -> Seat?
    let view: (R.State, Seat) -> R.State
    let tableMove: (R.Move, Seat, R.State) -> R.Move
    let shownMove: (R.Move, _ author: Seat, _ viewer: Seat, R.State) -> R.Move
    let isIntermission: (R.State) -> Bool
    let needsEveryone: (R.Move, R.State) -> Bool
    let isIndependent: (R.Move, R.State) -> Bool
    let isPredictable: (R.Move, R.State) -> Bool

    /// `nil` se o jogo não sabe jogar em sala.
    static func find() -> RoomPlay? {
        func make<Q: RoomRules>(_: Q.Type) -> RoomPlay? { RoomPlay<Q>(rules: ()) as? RoomPlay }
        return (R.self as? any RoomRules.Type).flatMap { make($0) }
    }
}

extension RoomPlay where R: RoomRules {
    init(rules: Void) {
        seatCount = R.seatCount
        roomOptions = R.roomOptions
        newGame = { try R.newRoomGame(options: $0, seed: $1) }
        seating = { R.seating($0, in: $1) }
        hostSeat = R.hostSeat
        seatToMove = R.seatToMove
        view = { R.view(of: $0, for: $1) }
        tableMove = { R.tableMove($0, from: $1, in: $2) }
        shownMove = { R.shownMove($0, by: $1, to: $2, in: $3) }
        isIntermission = R.isIntermission
        needsEveryone = { R.needsEveryone($0, in: $1) }
        isIndependent = { R.isIndependent($0, in: $1) }
        isPredictable = { R.isPredictable($0, in: $1) }
    }
}

// MARK: Quem abriu a sala

extension GameSession {
    var isGuest: Bool { if case .guest = room { true } else { false } }

    /// O jogo pode ser jogado em sala.
    public var supportsRooms: Bool { roomPlay != nil }

    /// Começa a primeira partida da sala, com quem já entrou. A partida local fica guardada como estava.
    public func startRoom(_ host: HostRoom, options: R.Options) {
        guard room == nil, roomPlay != nil else { return }
        stopWork()
        flush()
        room = .host(host)
        host.onMove = { [weak self] in self?.receive($3, from: $0, match: $1, cursor: $2) }
        host.onArrival = { [weak self] in self?.sendWholeTable(to: $0) }
        host.onChange = { [weak self] in self?.peopleChanged() }
        RoomCenter.shared.onEnd = { [weak self] in self?.endRoom() }
        startTable(in: host, options: options, seed: .random(in: .min ... .max))
    }

    func startTable(in host: HostRoom, options: R.Options, seed: UInt64) {
        guard let roomPlay else { return }
        failure = nil
        let count = roomPlay.seatCount(options)
        guard count > host.guestCount else {
            failure = "Há mais gente na sala do que lugares nesta mesa. Escolha uma mesa maior."
            return
        }
        // A mesa antiga sai antes de os lugares mudarem.
        table = nil
        isMyTurn = false
        host.setSeatCount(count)
        let (options, newGame) = (roomPlay.roomOptions(options), roomPlay.newGame)
        prepare({ Match(options: options, seed: seed, initial: try newGame(options, seed)) }, then: { [weak self] in
            self?.begin($0, in: host)
        })
    }

    private func begin(_ table: Match<R>, in host: HostRoom) {
        guard let roomPlay else { return }
        // O número que identifica a partida nas telas não pode ser a semente: com ela se refaz o baralho.
        tableID = .random(in: .min ... .max)
        self.table = table
        if let seated = roomPlay.seating(peopleSeats, table.state) { self.table?.revise(seated) }
        guard let table = self.table else { return }
        ready = []
        readyMove = nil
        match = Match(options: table.options, seed: tableID,
                      initial: roomPlay.view(table.state, roomPlay.hostSeat(table.state)))
        host.setPlaying(true)
        for person in guests { sendWholeTable(to: person.id) }
        refreshOwnTurn()
        resumeComputer()
    }

    private var guests: [RoomPerson] {
        guard case .host(let host) = room else { return [] }
        return host.info.seats.dropFirst().compactMap { $0 }
    }

    private var people: [RoomPerson] {
        guard case .host(let host) = room else { return [] }
        return host.info.seats.compactMap { $0 }
    }

    private func seat(of person: UUID) -> Seat? {
        guard case .host(let host) = room, let table, let roomPlay,
              let index = host.info.seats.firstIndex(where: { $0?.id == person }) else { return nil }
        return Seat((roomPlay.hostSeat(table.state).index + index) % host.info.seats.count)
    }

    /// Os lugares de pessoas, também das que caíram e podem voltar.
    private var peopleSeats: Set<Int> { Set(people.compactMap { seat(of: $0.id)?.index }) }

    private func person(at seat: Seat) -> RoomPerson? {
        guard case .host(let host) = room, let table, let roomPlay else { return nil }
        let count = host.info.seats.count
        return host.info.seats[(seat.index - roomPlay.hostSeat(table.state).index + count) % count]
    }

    /// Em sala, os lugares das pessoas e as pausas não são do computador.
    func isPersonsTurn(in state: R.State) -> Bool {
        guard room != nil, let roomPlay else { return false }
        return roomPlay.isIntermission(state) || roomPlay.seatToMove(state).flatMap(person) != nil
    }

    /// Quem a mesa espera agora.
    private var awaited: [RoomPerson] {
        guard let table, let roomPlay, !table.status.isFinished else { return [] }
        if roomPlay.isIntermission(table.state) {
            return people.filter { $0.isConnected && !ready.contains($0.id) }
        }
        return roomPlay.seatToMove(table.state).flatMap(person).map { [$0] } ?? []
    }

    /// Aplica uma jogada já escrita como a mesa a entende e mostra o resultado a cada lugar.
    @discardableResult
    func advance(_ move: R.Move, by author: MoveAuthor) -> Bool {
        guard case .host(let host) = room, let roomPlay, var next = table,
              let mover = roomPlay.seatToMove(next.state) else { return false }
        let old = next.state
        guard next.play(move, by: author) else { return false }
        stopWork()
        table = next
        if !(roomPlay.isIntermission(old) && roomPlay.isIndependent(move, old)) {
            ready = []
            readyMove = nil
        }
        for person in guests where person.isConnected {
            guard let seat = seat(of: person.id) else { continue }
            let step = step(move, by: mover, from: old, to: next.state, for: seat)
            send(steps: [step].compactMap { $0 }, to: person.id, through: host)
        }
        let own = roomPlay.hostSeat(next.state)
        match?.adopt(roomPlay.shownMove(move, mover, own, old), by: mover == own ? .human : .computer,
                     leadingTo: roomPlay.view(next.state, own))
        refreshOwnTurn()
        resumeComputer()
        return true
    }

    private func step(
        _ move: R.Move, by mover: Seat, from old: R.State, to new: R.State, for viewer: Seat
    ) -> TableUpdate.Step? {
        guard let roomPlay, let state = try? JSONEncoder().encode(roomPlay.view(new, viewer)),
              let move = try? JSONEncoder().encode(roomPlay.shownMove(move, mover, viewer, old)) else { return nil }
        return .init(move: move, isMine: mover == viewer, state: state)
    }

    private func send(steps: [TableUpdate.Step], options: Data? = nil, to person: UUID, through host: HostRoom) {
        guard let table, let index = host.info.seats.firstIndex(where: { $0?.id == person }) else { return }
        let awaited = awaited
        host.send(
            TableUpdate(
                match: tableID, cursor: table.cursor, options: options, steps: steps,
                isYourTurn: awaited.contains { $0.id == person },
                names: host.info.seats.map { $0?.name }.rotated(from: index),
                waitingFor: awaited.filter { $0.id != person }.map(\.name)),
            to: person)
    }

    /// Para quem entra ou volta no meio: todas as posições, como esse lugar as viu.
    private func sendWholeTable(to person: UUID) {
        guard case .host(let host) = room, let table, let roomPlay, let seat = seat(of: person),
              let options = try? JSONEncoder().encode(table.options) else { return }
        var steps: [TableUpdate.Step] = []
        var size = 0
        // De trás para a frente: em uma partida enorme, o que fica de fora é o começo.
        for index in stride(from: table.cursor, to: 0, by: -1) {
            let old = table.state(after: index - 1)
            guard let mover = roomPlay.seatToMove(old),
                  let step = step(table.entries[index - 1].move, by: mover, from: old,
                                  to: table.state(after: index), for: seat) else { return }
            size += step.state.count + step.move.count
            if size > 4 << 20 { break }
            steps.append(step)
        }
        let start = table.cursor - steps.count
        guard let first = try? JSONEncoder().encode(roomPlay.view(table.state(after: start), seat)) else { return }
        steps.append(.init(move: Data(), isMine: false, state: first))
        send(steps: steps.reversed(), options: options, to: person, through: host)
    }

    private func refreshOwnTurn() {
        guard case .host(let host) = room else { return }
        let awaited = awaited
        isMyTurn = awaited.contains { $0.id == host.host.id }
        RoomCenter.shared.names = host.info.seats.map { $0?.name }
        RoomCenter.shared.waitingFor = awaited.filter { $0.id != host.host.id }.map(\.name)
    }

    /// Avisa a todos de quem é a vez, sem posição nova.
    private func publishTurn() {
        guard case .host(let host) = room, table != nil else { return }
        for person in guests where person.isConnected { send(steps: [], to: person.id, through: host) }
        refreshOwnTurn()
    }

    private func peopleChanged() {
        guard let roomPlay, let state = table?.state else { return }
        if let seated = roomPlay.seating(peopleSeats, state) {
            stopWork()
            table?.revise(seated)
            match?.revise(roomPlay.view(seated, roomPlay.hostSeat(seated)))
            for person in guests where person.isConnected { sendWholeTable(to: person.id) }
        }
        guard let table else { return }
        if roomPlay.isIntermission(table.state), let readyMove, awaited.isEmpty {
            advance(readyMove, by: .human)
        } else {
            // O computador pode estar pensando no lugar de alguém que acabou de entrar.
            if isThinking, isPersonsTurn(in: table.state) { stopWork() }
            publishTurn()
            resumeComputer()
        }
    }

    private func receive(_ data: Data, from person: UUID, match: UInt64, cursor: Int) {
        guard case .host(let host) = room else { return }
        guard match == tableID, let move = try? JSONDecoder().decode(R.Move.self, from: data),
              isCurrent(move, madeAt: cursor), play(move, from: person) else {
            // Quem mandou esperava uma resposta: a vez continua como estava.
            return send(steps: [], to: person, through: host)
        }
    }

    /// A jogada foi feita sobre a posição de agora ou, em uma pausa, não depende do que os outros fizeram desde então.
    private func isCurrent(_ move: R.Move, madeAt cursor: Int) -> Bool {
        guard let table, let roomPlay else { return false }
        if cursor == table.cursor { return true }
        guard (0..<table.cursor).contains(cursor) else { return false }
        return (cursor...table.cursor).allSatisfy {
            let state = table.state(after: $0)
            return roomPlay.isIntermission(state) && roomPlay.isIndependent(move, state)
        }
    }

    /// Uma jogada de qualquer pessoa, como ela a vê do seu lugar.
    private func play(_ move: R.Move, from person: UUID) -> Bool {
        guard let table, let roomPlay, let seat = seat(of: person), awaited.contains(where: { $0.id == person })
        else { return false }
        let move = roomPlay.tableMove(move, seat, table.state)
        guard roomPlay.isIntermission(table.state), roomPlay.needsEveryone(move, table.state) else { return advance(move, by: .human) }
        guard R.applying(move, to: table.state) != nil else { return false }
        ready.insert(person)
        readyMove = move
        if awaited.isEmpty { return advance(move, by: .human) }
        publishTurn()
        return true
    }

    // MARK: Dos dois lados

    /// Já se pediu para seguir, mas falta alguém.
    var isWaitingToGoOn: Bool {
        guard room != nil, !isMyTurn, !status.isFinished, let state, let roomPlay else { return false }
        return roomPlay.isIntermission(state)
    }

    /// Como `playAutomatically`, passando cada jogada pela mesa. Para se outra jogada chegar no meio.
    func playAutomaticallyInRoom(_ moves: [R.Move], every interval: Duration) {
        Task { [weak self] in
            for move in moves {
                let place = self.map { ($0.match?.seed, $0.match?.cursor) }
                try? await Task.sleep(for: interval)
                guard let self, let place, place == (match?.seed, match?.cursor), playInRoom(move) else { return }
            }
        }
    }

    func playInRoom(_ move: R.Move) -> Bool {
        guard acceptsInput, let roomPlay else { return false }
        switch room {
        case .host(let host): return play(move, from: host.host.id)
        case .guest(let guest):
            guard let state, R.applying(move, to: state) != nil, let data = try? JSONEncoder().encode(move) else {
                return false
            }
            if roomPlay.isPredictable(move, state) { match?.play(move) }
            isMyTurn = false
            guest.play(data)
            return true
        case nil: return false
        }
    }

    /// Volta à partida que estava neste Mac antes da sala.
    func endRoom() {
        guard room != nil else { return }
        let wasGuest = isGuest
        stopWork()
        room = nil
        table = nil
        match = nil
        failure = nil
        isMyTurn = false
        // Quem só entrou na sala volta à biblioteca depois do aviso: uma partida nova aqui apareceria em "Continuar".
        if wasGuest, RoomCenter.shared.notice?.isEmpty == false, store.read(game) == nil { return }
        if isOpen { open() }
    }

    // MARK: Quem entrou na sala

    func join(_ guest: GuestRoom) {
        guard room == nil, roomPlay != nil else { return }
        stopWork()
        flush()
        match = nil
        room = .guest(guest)
        guest.onTable = { [weak self] in self?.show($0) }
        RoomCenter.shared.onEnd = { [weak self] in self?.endRoom() }
        if let table = guest.table { show(table) }
    }

    private func show(_ update: TableUpdate) {
        do {
            let decoder = JSONDecoder()
            var steps = update.steps[...]
            var next: Match<R>
            if let options = update.options, let first = steps.popFirst() {
                next = Match(options: try decoder.decode(R.Options.self, from: options), seed: update.match,
                             initial: try decoder.decode(R.State.self, from: first.state))
            } else {
                guard let match else { return }
                next = match
                // O que se previu dá lugar ao que aconteceu.
                next.rewind(to: confirmed)
            }
            for step in steps {
                next.adopt(try decoder.decode(R.Move.self, from: step.move), by: step.isMine ? .human : .computer,
                           leadingTo: try decoder.decode(R.State.self, from: step.state))
            }
            confirmed = next.cursor
            match = next
            isMyTurn = update.isYourTurn
            RoomCenter.shared.names = update.names
            RoomCenter.shared.waitingFor = update.waitingFor
        } catch {
            RoomCenter.shared.leave(notice: "Não foi possível mostrar a mesa. Os dois Macs precisam ter a mesma versão do Sossego.")
        }
    }
}
