import ArcadeKit
import BondesRules
import SuiteCore
import SwiftUI

/// A ponta de uma linha: uma plaquinha com o número, que se arrasta para prolongar.
struct Handle: Equatable {
    let line: Int
    let isStart: Bool
    let stop: Int
    let position: Vector
}

/// Onde passa cada trilho: linhas que dividem um trecho correm lado a lado.
struct Network: Equatable {
    let lines: [Line]
    let handles: [Handle]
    let queueSides: [QueueSide]
    private let lanes: [Int: [Int]]
    static let laneGap = 0.32

    init(_ state: BondesState, lines: [Line]) {
        self.lines = lines
        var lanes: [Int: [Int]] = [:]
        for (number, line) in lines.enumerated() {
            for (a, b) in line.segments { lanes[Self.key(a, b), default: []].append(number) }
        }
        self.lanes = lanes

        let queueSides = Self.queueSides(state, lines)
        self.queueSides = queueSides
        let rooms = zip(state.stops, queueSides).map { $1.room(of: $0.position).insetBy(dx: -0.3, dy: -0.3) }

        var handles: [Handle] = []
        for (number, line) in lines.enumerated() where line.isDrawn && !line.isLoop {
            for isStart in [true, false] {
                let stop = isStart ? line.stops[0] : line.stops[line.stops.count - 1]
                let neighbor = isStart ? line.stops[1] : line.stops[line.stops.count - 2]
                let center = state.stops[stop].position
                let ahead = state.position(from: neighbor, to: stop, at: .infinity).heading
                // A saída mais reta que não cubra a fila, outra placa ou um trilho.
                var best: (cost: Double, position: Vector)?
                for step in 0..<24 {
                    let angle = Double(step) * .pi / 12, way = Vector(cos(angle), sin(angle))
                    let position = center + way * 1.08
                    var cost = 1 - (way.x * ahead.x + way.y * ahead.y)
                    if rooms.contains(where: { $0.contains(CGPoint(x: position.x, y: position.y)) }) { cost += 2 }
                    for other in handles where (other.position - position).length < 0.62 { cost += 3 }
                    for other in state.stops.indices where other != stop && (state.stops[other].position - position).length < 0.95 { cost += 3 }
                    for other in lines { for (a, b) in other.segments where a == stop || b == stop {
                        if state.track(a, b).distance(to: position) < 0.42 { cost += 1.5 }
                    } }
                    let edge = Vector(state.viewWidth, state.viewHeight) * 0.5, gap = position - Town.center
                    if abs(gap.x) > edge.x - 0.35 || abs(gap.y) > edge.y - 0.35 { cost += 4 }
                    if best == nil || cost < best!.cost { best = (cost, position) }
                }
                handles.append(Handle(line: number, isStart: isStart, stop: stop, position: best!.position))
            }
        }
        self.handles = handles
    }

    /// Para cada fila, o lado que cobre menos pontos, outras filas e trilhos.
    private static func queueSides(_ state: BondesState, _ lines: [Line]) -> [QueueSide] {
        let field = Vector(state.viewWidth, state.viewHeight) * 0.5
        let view = CGRect(x: Town.center.x - field.x, y: Town.center.y - field.y, width: field.x * 2, height: field.y * 2)
        let tracks = lines.flatMap { line in line.segments.map { state.track($0.0, $0.1) } }
        var rooms: [CGRect] = []
        return state.stops.indices.map { index in
            func cost(_ side: QueueSide) -> Double {
                let room = side.room(of: state.stops[index].position)
                // À direita por costume; em cima fica o aviso de lotação.
                var cost = [QueueSide.right: 0, .left: 0.1, .below: 0.3, .above: 0.9][side]!
                if !view.contains(room) { cost += 8 }
                for (other, stop) in state.stops.enumerated() where other != index {
                    // Com o anel de lotação em volta.
                    let near = Vector(min(max(stop.position.x, room.minX), room.maxX), min(max(stop.position.y, room.minY), room.maxY))
                    if (near - stop.position).length < 0.82 { cost += 4 }
                }
                for other in rooms where other.insetBy(dx: -0.08, dy: -0.08).intersects(room) { cost += 3 }
                for track in tracks {
                    let along = [0.15, 0.5, 0.85].map { Vector(room.minX + room.width * $0, room.midY) }
                    cost += 0.25 * Double(along.count { track.distance(to: $0) < 0.4 })
                }
                return cost
            }
            let costs = QueueSide.allCases.map { (side: $0, cost: cost($0)) }
            let side = costs.min { $0.cost < $1.cost }!.side
            rooms.append(side.room(of: state.stops[index].position))
            return side
        }
    }

    private static func key(_ a: Int, _ b: Int) -> Int { min(a, b) * 64 + max(a, b) }

    func isTrack(_ a: Int, _ b: Int, of line: Int) -> Bool { lanes[Self.key(a, b)]?.contains(line) ?? false }

    func laneCount(_ a: Int, _ b: Int) -> Int { lanes[Self.key(a, b)]?.count ?? 0 }

    /// Desvio para o lado, medido no sentido do ponto menor para o maior.
    func offset(_ a: Int, _ b: Int, line: Int) -> Double {
        guard let lane = lanes[Self.key(a, b)], let index = lane.firstIndex(of: line) else { return 0 }
        return (Double(index) - Double(lane.count - 1) / 2) * Self.laneGap
    }

    /// O trilho de uma linha entre dois pontos.
    func path(_ a: Int, _ b: Int, line: Int, _ state: BondesState, _ camera: Camera) -> Path {
        let track = state.track(a, b), shift = offset(a, b, line: line)
        func side(_ way: Vector) -> Vector { Vector(-way.y, way.x) * (shift / max(way.length, 1e-9)) }
        var path = Path()
        path.move(to: camera.point(track.start + side(track.control - track.start)))
        path.addQuadCurve(to: camera.point(track.end + side(track.end - track.control)),
                          control: camera.point(track.control + side(track.end - track.start)))
        return path
    }
}

/// Casas, pontes, trilhos e placas. Só é refeito quando a rede muda.
struct NetworkView: View, Equatable {
    let state: BondesState
    let network: Network
    let camera: Camera
    let selection: Int?

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.network == b.network && a.camera == b.camera && a.selection == b.selection
            && a.state.stops.count == b.state.stops.count && a.state.stops[0].position == b.state.stops[0].position
    }

    var body: some View {
        Canvas { context, _ in draw(context) }
            .accessibilityHidden(true)
    }

    func draw(_ context: GraphicsContext) {
        Houses.draw(state, network, in: context, camera: camera)
        bridges(context)
        if let selection, network.lines.indices.contains(selection) {
            for (a, b) in network.lines[selection].segments {
                context.stroke(network.path(a, b, line: selection, state, camera), with: .color(Palette.paper),
                               style: StrokeStyle(lineWidth: 0.52 * camera.unit, lineCap: .round))
            }
        }
        for number in network.lines.indices { rails(number, context) }
        for handle in network.handles { draw(handle, context) }
    }

    private func bridges(_ context: GraphicsContext) {
        var seen: [Int] = []
        for line in network.lines {
            for (a, b) in line.segments {
                let key = min(a, b) * 64 + max(a, b)
                guard !seen.contains(key) else { continue }
                seen.append(key)
                let track = state.track(a, b), width = Double(network.laneCount(a, b) - 1) * Network.laneGap + 0.54
                for span in track.spans(in: state.town) {
                    let (from, to) = (span.lowerBound - 0.18, span.upperBound + 0.18)
                    let deck = camera.path((0...10).map { track.position(at: from + (to - from) * Double($0) / 10).place })
                    context.stroke(deck, with: .color(Palette.stoneEdge), lineWidth: (width + 0.14) * camera.unit)
                    context.stroke(deck, with: .color(Palette.stone), lineWidth: width * camera.unit)
                }
            }
        }
    }

    private func rails(_ number: Int, _ context: GraphicsContext) {
        let unit = camera.unit, color = Palette.line(number)
        var path = Path()
        for (a, b) in network.lines[number].segments { path.addPath(network.path(a, b, line: number, state, camera)) }
        for handle in network.handles where handle.line == number {
            path.move(to: camera.point(state.stops[handle.stop].position))
            path.addLine(to: camera.point(handle.position))
        }
        Self.rails(path, color: color, unit: unit, context)
    }

    /// Leito da cor da linha, dormentes e dois trilhos claros.
    static func rails(_ path: Path, color: Color, unit: CGFloat, _ context: GraphicsContext) {
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 0.29 * unit, lineCap: .round, lineJoin: .round))
        context.stroke(path, with: .color(.black.opacity(0.2)), style: StrokeStyle(lineWidth: 0.23 * unit, dash: [0.06 * unit, 0.15 * unit]))
        context.stroke(path, with: .color(Palette.paper.opacity(0.85)), style: StrokeStyle(lineWidth: 0.16 * unit))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 0.095 * unit))
    }

    private func draw(_ handle: Handle, _ context: GraphicsContext) {
        let radius = max(0.27, 8 / camera.unit)
        context.fill(camera.circle(handle.position, radius), with: .color(Palette.line(handle.line)))
        context.stroke(camera.circle(handle.position, radius), with: .color(Palette.paper), lineWidth: max(1.2, 0.05 * camera.unit))
        context.draw(Text("\(handle.line + 1)").font(.system(size: radius * 1.25 * camera.unit, weight: .bold, design: .rounded))
            .foregroundStyle(.white), at: camera.point(handle.position))
    }
}

/// O bairro que cresce em volta de cada ponto. Casas no caminho de um trilho somem.
private enum Houses {
    static func draw(_ state: BondesState, _ network: Network, in context: GraphicsContext, camera: Camera) {
        var tracks: [Track] = []
        for line in network.lines { for (a, b) in line.segments { tracks.append(state.track(a, b)) } }
        for (index, stop) in state.stops.enumerated() {
            var random = SeededGenerator(seed: UInt64(index) &* 7919 &+ UInt64(abs(stop.position.x) * 1000))
            for _ in 0..<9 {
                let angle = Double(random.int(below: 360)) * .pi / 180, reach = 1.05 + Double(random.int(below: 90)) / 100
                let place = stop.position + Vector(cos(angle) * 1.15, sin(angle)) * reach
                let turn = Double(random.int(below: 4)) * 0.22 - 0.33, size = 0.34 + Double(random.int(below: 16)) / 100
                guard !state.town.water.contains(where: { water in
                    water.points.contains { ($0 - place).length < 0.9 } }), !state.town.isWater(place),
                      state.stops.allSatisfy({ ($0.position - place).length > 0.95 }),
                      tracks.allSatisfy({ $0.distance(to: place) > 0.45 }) else { continue }
                var local = context
                let center = camera.point(place), unit = camera.unit
                local.translateBy(x: center.x, y: center.y)
                local.rotate(by: .radians(turn))
                let width = size * unit, height = size * 0.74 * unit
                local.fill(Path(CGRect(x: -width / 2 + unit * 0.04, y: -height / 2 + unit * 0.05, width: width, height: height)),
                           with: .color(.black.opacity(0.1)))
                local.fill(Path(CGRect(x: -width / 2, y: -height / 2, width: width, height: height)), with: .color(Palette.roof))
                local.fill(Path(CGRect(x: -width / 2, y: -height / 2, width: width, height: height / 2)), with: .color(Palette.roofLight))
            }
        }
    }
}
