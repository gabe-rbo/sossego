import ArcadeKit

/// Quanto falta para cada destino, refeito só quando a rede muda.
///
/// `ride` é o tempo de quem já está no bonde; `wait` soma a espera pela condução. Quem segue a tabela só
/// diminui o tempo que falta, então ninguém anda em círculos.
struct Timetable: Sendable {
    static let never = 1e9
    static let topSpeed = 2.7 / 60
    private static let stopTime = 1.1

    private(set) var isReady = false
    fileprivate(set) var tracks: [Int: Track] = [:]
    /// Por ponto e destino.
    private var wait: [Double] = []
    /// Por linha; em cada uma, por posição, sentido e destino.
    private var ride: [[Double]] = []

    static func key(_ first: Int, _ second: Int) -> Int { first * 64 + second }

    func waitTime(at stop: Int, to place: Place) -> Double { wait[stop * Place.allCases.count + place.rawValue] }

    func rideTime(line: Int, index: Int, direction: Int, to place: Place) -> Double {
        ride[line][(index * 2 + (direction > 0 ? 1 : 0)) * Place.allCases.count + place.rawValue]
    }

    mutating func rebuild(for state: BondesState) {
        let kinds = Place.allCases.count
        var fresh: [Int: Track] = [:]
        func keep(_ a: Int, _ b: Int) {
            guard a != b else { return }
            let (first, second) = (min(a, b), max(a, b)), key = Self.key(first, second)
            guard fresh[key] == nil else { return }
            fresh[key] = tracks[key]
                ?? Track(from: state.stops[first].position, to: state.stops[second].position, in: state.town)
        }
        for line in state.lines { for (a, b) in line.segments { keep(a, b) } }
        for tram in state.trams {
            keep(tram.from, tram.to)
            keep(tram.previous, tram.from)
        }
        tracks = fresh

        func time(_ a: Int, _ b: Int) -> Double {
            fresh[Self.key(min(a, b), max(a, b))]!.length / (Self.topSpeed * 60) + Self.stopTime
        }
        wait = Array(repeating: Self.never, count: state.stops.count * kinds)
        ride = state.lines.map { Array(repeating: Self.never, count: $0.stops.count * 2 * kinds) }
        // A espera média é meia volta dividida pelos bondes.
        let delays = state.lines.indices.map { index -> Double? in
            let count = state.trams(on: index)
            guard count > 0, state.lines[index].isDrawn else { return nil }
            let lap = state.lines[index].segments.reduce(0) { $0 + time($1.0, $1.1) } * (state.lines[index].isLoop ? 1 : 2)
            return 2 + lap / Double(2 * count)
        }
        var changed = true
        while changed {
            changed = false
            for (number, line) in state.lines.enumerated() {
                guard let delay = delays[number] else { continue }
                for index in line.stops.indices {
                    for bit in 0...1 {
                        let next = line.next(after: index, direction: bit * 2 - 1)
                        let target = line.stops[next.index]
                        let leg = time(line.stops[index], target)
                        for kind in 0..<kinds {
                            let onward = state.stops[target].place.rawValue == kind ? 0 : min(
                                ride[number][(next.index * 2 + (next.direction > 0 ? 1 : 0)) * kinds + kind],
                                wait[target * kinds + kind])
                            guard onward < Self.never else { continue }
                            let slot = (index * 2 + bit) * kinds + kind
                            if leg + onward < ride[number][slot] - 1e-9 {
                                ride[number][slot] = leg + onward
                                changed = true
                            }
                            let here = line.stops[index] * kinds + kind
                            if delay + ride[number][slot] < wait[here] - 1e-9 {
                                wait[here] = delay + ride[number][slot]
                                changed = true
                            }
                        }
                    }
                }
            }
        }
        isReady = true
    }
}

/// Dá para refazer a partir da posição: não vai para o arquivo nem entra na comparação.
extension Timetable: Codable, Equatable {
    init(from decoder: any Decoder) throws {}
    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(true)
    }
    static func == (a: Self, b: Self) -> Bool { true }
}
