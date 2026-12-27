import Foundation
import Observation

/// A sala no Mac de quem a abriu: anuncia, recebe as pessoas, guarda os lugares e distribui a mesa.
///
/// Não conhece jogo nenhum. Quem conduz a partida ouve `onMove`, `onArrival` e `onChange`, e responde com `send`.
@MainActor @Observable
public final class HostRoom {
    public let code: RoomCode
    public private(set) var info: RoomInfo
    /// A rede falhou depois de a sala abrir.
    public private(set) var failure: String?

    /// Uma pessoa mandou uma jogada para a posição `cursor` da partida `match`.
    @ObservationIgnored public var onMove: ((_ person: UUID, _ match: UInt64, _ cursor: Int, _ move: Data) -> Void)?
    /// Alguém entrou ou voltou e precisa da mesa inteira.
    @ObservationIgnored public var onArrival: ((_ person: UUID) -> Void)?
    /// Mudou quem está em algum lugar, ou se está conectado.
    @ObservationIgnored public var onChange: (() -> Void)?

    private struct Guest {
        let token: UUID
        var link: (any RoomLink)?
        var lastHeard: ContinuousClock.Instant
    }

    @ObservationIgnored private var guests: [UUID: Guest] = [:]
    /// Conexões que já provaram ter o código mas ainda não disseram quem são.
    @ObservationIgnored private var newcomers: [ObjectIdentifier: (link: any RoomLink, since: ContinuousClock.Instant)] = [:]
    @ObservationIgnored private var listener: RoomListener?
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var isClosed = false

    /// Abre a sala na rede local.
    public static func open(name: String, game: String, rulesVersion: Int, seatCount: Int) async throws -> HostRoom {
        let (code, salt) = (RoomCode.random(), RoomCode.randomSalt())
        let key = await Task.detached { code.key(salt: salt) }.value
        let room = HostRoom(code: code, name: name, game: game, rulesVersion: rulesVersion, seatCount: seatCount)
        let listener = try RoomListener(key: key, salt: salt)
        listener.onLink = { [weak room] in room?.accept($0) }
        listener.onFailure = { [weak room] in room?.failure = $0 }
        listener.onAnnounced = { [weak room] in room?.failure = nil }
        room.listener = listener
        // O Mac não pode dormir nem frear o app enquanto os outros dependem dele.
        room.activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated, reason: "Sala aberta para outros jogadores")
        // O código só aparece quando já funciona: quem o digitasse antes não acharia a sala.
        if await !listener.waitUntilAnnounced() {
            room.failure = "A rede está demorando a mostrar esta sala. Quem tentar entrar agora pode não a encontrar."
        }
        return room
    }

    init(code: RoomCode = .random(), name: String, game: String, rulesVersion: Int, seatCount: Int) {
        self.code = code
        let others = [RoomPerson?](repeating: nil, count: max(1, seatCount - 1))
        info = RoomInfo(game: game, rulesVersion: rulesVersion, seats: [RoomPerson(name: name)] + others, isPlaying: false)
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: RoomHeartbeat.interval)
                self?.beat()
            }
        }
    }

    public var host: RoomPerson { info.seats[0]! }
    var isAnnounced: Bool { listener?.isAnnounced == true }
    public var guestCount: Int { info.seats.dropFirst().count { $0 != nil } }

    // MARK: Lugares

    /// Muda o tamanho da mesa. Devolve `false`, sem mudar nada, se há mais gente do que lugares.
    @discardableResult
    public func setSeatCount(_ count: Int) -> Bool {
        guard count != info.seats.count else { return true }
        guard count > max(1, guestCount) else { return false }
        var seats = info.seats
        while seats.count < count { seats.append(nil) }
        while seats.count > count { seats.remove(at: seats.lastIndex { $0 == nil }!) }
        update { $0.seats = seats }
        return true
    }

    /// Troca dois lugares, menos o do anfitrião. Só antes de a partida começar.
    public func swapSeats(_ a: Int, _ b: Int) {
        guard !info.isPlaying, a != b, a > 0, b > 0, info.seats.indices.contains(a), info.seats.indices.contains(b)
        else { return }
        update { $0.seats.swapAt(a, b) }
    }

    /// Tira a pessoa da sala; o computador fica com o lugar.
    public func remove(_ person: UUID) {
        guard let guest = guests[person] else { return }
        guest.link.map { dismiss($0, .removed) }
        vacate(person)
    }

    public func setPlaying(_ isPlaying: Bool) {
        if info.isPlaying != isPlaying { update { $0.isPlaying = isPlaying } }
    }

    private func vacate(_ person: UUID) {
        guests[person] = nil
        update { info in
            for seat in info.seats.indices.dropFirst() where info.seats[seat]?.id == person { info.seats[seat] = nil }
        }
    }

    private func update(_ change: (inout RoomInfo) -> Void) {
        var next = info
        change(&next)
        guard next != info else { return }
        info = next
        for guest in guests.values { transmit(.info(info), on: guest.link) }
        onChange?()
    }

    // MARK: Mensagens

    public func send(_ table: TableUpdate, to person: UUID) {
        transmit(.table(table), on: guests[person]?.link)
    }

    private func transmit(_ message: HostMessage, on link: (any RoomLink)?) {
        guard let link, let data = try? JSONEncoder().encode(message) else { return }
        link.send(data)
    }

    func accept(_ link: any RoomLink) {
        guard !isClosed, newcomers.count < 8 else { return link.close() }
        let id = ObjectIdentifier(link)
        newcomers[id] = (link, .now)
        link.onClose = { [weak self] in self?.newcomers[id] = nil }
        link.onMessage = { [weak self, weak link] data in
            guard let self, let link else { return }
            self.newcomers[id] = nil
            guard case .hello(let version, let token, let name)? = try? JSONDecoder().decode(GuestMessage.self, from: data),
                  version == RoomProtocol.version else { return self.dismiss(link, .otherVersion) }
            self.seat(link, token: token, name: name)
        }
    }

    private func dismiss(_ link: any RoomLink, _ refusal: RoomRefusal) {
        link.onMessage = nil
        link.onClose = nil
        transmit(.refused(refusal), on: link)
        link.close()
    }

    private func seat(_ link: any RoomLink, token: UUID, name: String) {
        let person: UUID
        if let known = guests.first(where: { $0.value.token == token })?.key {
            person = known
            // A conexão antiga pode ainda não ter percebido que caiu.
            if let old = guests[known]?.link {
                old.onClose = nil
                old.onMessage = nil
                old.close()
            }
            guests[known]?.link = link
            guests[known]?.lastHeard = .now
        } else {
            guard let seat = info.seats.indices.dropFirst().first(where: { info.seats[$0] == nil }) else {
                return dismiss(link, .full)
            }
            let newcomer = RoomPerson(name: uniqueName(name))
            person = newcomer.id
            guests[person] = Guest(token: token, link: link, lastHeard: .now)
            transmit(.welcome(person: person), on: link)
            listen(to: link, person: person)
            update { $0.seats[seat] = newcomer }
            onArrival?(person)
            return
        }
        transmit(.welcome(person: person), on: link)
        transmit(.info(info), on: link)
        listen(to: link, person: person)
        setConnected(person, true)
        onArrival?(person)
    }

    private func uniqueName(_ name: String) -> String {
        let clean = RoomPerson.clean(name)
        let taken = Set(info.seats.compactMap { $0?.name })
        guard taken.contains(clean) else { return clean }
        return (2...).lazy.map { "\(clean.prefix(15)) \($0)" }.first { !taken.contains($0) }!
    }

    private func listen(to link: any RoomLink, person: UUID) {
        link.onClose = { [weak self] in
            self?.guests[person]?.link = nil
            self?.setConnected(person, false)
        }
        link.onMessage = { [weak self] data in
            guard let self, self.guests[person] != nil else { return }
            self.guests[person]?.lastHeard = .now
            switch try? JSONDecoder().decode(GuestMessage.self, from: data) {
            case .move(let match, let cursor, let move): self.onMove?(person, match, cursor, move)
            case .leave:
                self.guests[person]?.link?.close()
                self.vacate(person)
            case .hello, .ping, nil: break
            }
        }
    }

    private func setConnected(_ person: UUID, _ isConnected: Bool) {
        guard let seat = info.seats.firstIndex(where: { $0?.id == person }) else { return }
        update { $0.seats[seat]?.isConnected = isConnected }
    }

    private func beat() {
        for (person, guest) in guests {
            guard let link = guest.link else { continue }
            if guest.lastHeard.duration(to: .now) > RoomHeartbeat.limit {
                link.close()
                guests[person]?.link = nil
                setConnected(person, false)
            } else {
                transmit(.ping, on: link)
            }
        }
        for (id, newcomer) in newcomers where newcomer.since.duration(to: .now) > RoomHeartbeat.limit {
            newcomer.link.close()
            newcomers[id] = nil
        }
    }

    /// Encerra para todos.
    public func close() {
        guard !isClosed else { return }
        isClosed = true
        heartbeat?.cancel()
        listener?.stop()
        for guest in guests.values {
            transmit(.closed, on: guest.link)
            guest.link?.close()
        }
        for newcomer in newcomers.values { newcomer.link.close() }
        guests = [:]
        newcomers = [:]
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        (onMove, onArrival, onChange) = (nil, nil, nil)
    }
}

enum RoomHeartbeat {
    static let interval = Duration.seconds(4)
    /// Silêncio depois do qual a conexão é dada como perdida.
    static let limit = Duration.seconds(13)
}
