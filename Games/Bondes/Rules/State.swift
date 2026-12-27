import ArcadeKit
import SuiteCore

public struct Stop: Codable, Equatable, Sendable {
    public let place: Place
    public let position: Vector
    /// Aonde quer ir cada pessoa da fila, na ordem de chegada.
    public internal(set) var waiting: [Place] = []
    /// De 0 a 1. Cheio, a partida acaba.
    public internal(set) var crowding = 0.0
    public internal(set) var hasShelter = false
    /// Passo em que o ponto abriu.
    public let openedAt: Int
    /// Passo em que alguém chegou aqui pela última vez.
    public internal(set) var servedAt = -1000
    var nextArrival: Int

    public var capacity: Int { hasShelter ? 12 : 6 }
    public var isCrowded: Bool { waiting.count > capacity }
}

public struct Line: Codable, Equatable, Sendable {
    public internal(set) var stops: [Int] = []
    public internal(set) var isLoop = false

    public init(stops: [Int] = [], isLoop: Bool = false) {
        self.stops = stops
        self.isLoop = isLoop
    }

    public var isDrawn: Bool { stops.count > 1 }

    /// Pares de pontos vizinhos, na ordem da linha.
    public var segments: [(Int, Int)] { Self.segments(stops, isLoop: isLoop) }

    public static func segments(_ stops: [Int], isLoop: Bool) -> [(Int, Int)] {
        guard stops.count > 1 else { return [] }
        var pairs = Array(zip(stops, stops.dropFirst()))
        if isLoop { pairs.append((stops[stops.count - 1], stops[0])) }
        return pairs
    }

    /// Posição na linha depois desta, e o sentido em que se sai. Na ponta, volta.
    func next(after index: Int, direction: Int) -> (index: Int, direction: Int) {
        if isLoop { return ((index + direction + stops.count) % stops.count, direction) }
        let ahead = index + direction
        return stops.indices.contains(ahead) ? (ahead, direction) : (index - direction, -direction)
    }

    /// Sentido de quem chegou a `index` vindo do ponto `origin`.
    func direction(at index: Int, from origin: Int) -> Int {
        let after = next(after: index, direction: 1).index
        let before = next(after: index, direction: -1).index
        return stops[after] == origin && stops[before] != origin ? -1 : 1
    }
}

public struct Tram: Codable, Equatable, Sendable {
    public let id: Int
    public internal(set) var line: Int
    /// Trecho atual. Parado, `to` é o ponto onde ele está.
    public internal(set) var from: Int
    public internal(set) var to: Int
    /// Ponto antes de `from`, para o reboque saber de onde vem.
    public internal(set) var previous: Int
    public internal(set) var travelled = 0.0
    public internal(set) var speed = 0.0
    public internal(set) var isStopped = true
    /// Parado, passos até a próxima ação. Andando, há quantos passos espera o bonde da frente.
    var wait = 0
    /// Passos que faltam para reaparecer depois de mudar de lugar.
    public internal(set) var fading = 0
    public internal(set) var trailers = 0
    public internal(set) var riders: [Place] = []

    public static let seats = 6
    public static let maxTrailers = 3
    /// Do meio de um carro ao meio do seguinte.
    public static let coupling = 1.2
    public var capacity: Int { Self.seats * (1 + trailers) }
}

/// O que se compra com as passagens.
public enum Purchase: Int, Codable, CaseIterable, Sendable {
    case tram, trailer, line, bridge, shelter

    var basePrice: Int { [18, 14, 24, 10, 16][rawValue] }
    var raise: Int { [5, 5, 12, 4, 6][rawValue] }
}

public struct BondesState: Codable, Equatable, Sendable {
    public static let maxLines = 7
    public static let maxStops = 34

    public let options: BondesOptions
    public internal(set) var clock = 0
    public internal(set) var stops: [Stop] = []
    /// Só as linhas já liberadas. As que ainda não foram desenhadas estão vazias.
    public internal(set) var lines: [Line]
    public internal(set) var trams: [Tram] = []
    public internal(set) var spareTrams: Int
    public internal(set) var spareTrailers = 0
    public internal(set) var bridges: Int
    public internal(set) var coins: Int
    public internal(set) var delivered = 0
    /// Pessoas que já apareceram.
    public internal(set) var arrived = 0
    /// Compras de cada tipo, que encarecem a próxima.
    public internal(set) var bought = [Int](repeating: 0, count: Purchase.allCases.count)
    /// Largura visível, em quadras. Cresce com a cidade.
    public internal(set) var viewWidth = 13.0
    /// Muda quando os trilhos mudam.
    public internal(set) var revision = 0
    var nextOpening = 0
    var nextTram = 0
    var landmarks: [Place] = []
    var random: SeededGenerator
    public internal(set) var closedStop: Int?
    var timetable = Timetable()

    public var town: Town { Town.all[options.town] }
    public var viewHeight: Double { viewWidth * Town.height / Town.width }
    public var seconds: Int { clock / 60 }

    public func price(of item: Purchase) -> Int { item.basePrice + item.raise * bought[item.rawValue] }

    public func trams(on line: Int) -> Int { trams.reduce(0) { $0 + ($1.line == line ? 1 : 0) } }
    public func trailers(on line: Int) -> Int { trams.reduce(0) { $0 + ($1.line == line ? $1.trailers : 0) } }

    /// Medalhas conquistadas, de 0 a 3.
    public var medals: Int { options.pace.medals.filter { delivered >= $0 }.count }

    public func track(_ a: Int, _ b: Int) -> Track {
        let (first, second) = (min(a, b), max(a, b))
        return timetable.tracks[Timetable.key(first, second)]
            ?? Track(from: stops[first].position, to: stops[second].position, in: town)
    }

    /// Lugar e direção no trecho de `from` a `to`, na distância dada.
    public func position(from: Int, to: Int, at distance: Double) -> (place: Vector, heading: Vector) {
        let track = track(from, to)
        if from <= to { return track.position(at: distance) }
        let (place, heading) = track.position(at: track.length - distance)
        return (place, heading * -1)
    }

    // MARK: Pontes

    /// Uma ponte liga dois pontos vizinhos e serve a todas as linhas que passam por ela.
    public func bridgesNeeded(replacing line: Int? = nil, with stops: [Int] = [], isLoop: Bool = false) -> Int {
        var pairs: [Int] = []
        func add(_ segments: [(Int, Int)]) {
            for (a, b) in segments {
                let key = Timetable.key(min(a, b), max(a, b))
                if !pairs.contains(key) { pairs.append(key) }
            }
        }
        for (index, other) in lines.enumerated() where index != line { add(other.segments) }
        add(Line.segments(stops, isLoop: isLoop))
        return pairs.reduce(0) { $0 + track($1 / 64, $1 % 64).crossings }
    }
}
