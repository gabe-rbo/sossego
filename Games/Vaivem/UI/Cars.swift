import ArcadeKit
import SwiftUI
import VaivemRules

/// Carros e viadutos: tudo o que é refeito a cada quadro entre as ruas e os telhados.
struct CarsDrawing {
    let state: VaivemState
    let camera: Camera
    /// Fração do próximo passo.
    let ahead: Double

    private static let lane = 0.125

    func draw(in context: GraphicsContext) {
        var ground = Fleet(), raised = Fleet()
        for car in state.cars where car.cell != nil {
            let spot = spot(of: car)
            let isLoaded = if case .returning = car.task { true } else { false }
            if car.viaduct == nil { ground.add(spot, kind: state.homes[car.home].kind, isLoaded: isLoaded, camera) } else {
                raised.add(spot, kind: state.homes[car.home].kind, isLoaded: isLoaded, camera)
            }
        }
        ground.draw(in: context, camera)
        drawViaducts(context)
        raised.draw(in: context, camera)
    }

    /// Carros juntados por cor: um traço para cada parte, e não um por carro.
    private struct Fleet {
        var shadows = Path(), windows = Path(), loads = Path()
        var bodies = [Path](repeating: Path(), count: VaivemState.kinds)

        mutating func add(_ spot: (place: Vector, heading: Vector), kind: Int, isLoaded: Bool, _ camera: Camera) {
            let unit = camera.unit, center = camera.point(spot.place)
            let turn = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: atan2(spot.heading.y, spot.heading.x))
            func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ corner: Double) -> Path {
                Path(roundedRect: CGRect(x: x * unit, y: y * unit, width: width * unit, height: height * unit), cornerRadius: corner * unit).applying(turn)
            }
            shadows.addPath(box(-0.18, -0.08, 0.39, 0.23, 0.07))
            bodies[kind].addPath(box(-0.195, -0.1, 0.39, 0.2, 0.065))
            windows.addPath(box(0.035, -0.075, 0.07, 0.15, 0.02))
            if isLoaded { loads.addPath(box(-0.155, -0.065, 0.13, 0.13, 0.02)) } else { windows.addPath(box(-0.135, -0.07, 0.045, 0.14, 0.015)) }
        }

        func draw(in context: GraphicsContext, _ camera: Camera) {
            guard !shadows.isEmpty else { return }
            context.fill(shadows, with: .color(.black.opacity(0.22)))
            for (kind, path) in bodies.enumerated() where !path.isEmpty {
                context.fill(path, with: .color(Palette.kind(kind)))
                context.stroke(path, with: .color(.white.opacity(0.85)), lineWidth: max(0.5, 0.022 * camera.unit))
            }
            context.fill(windows, with: .color(Palette.hex(0x24323D)))
            context.fill(loads, with: .color(Palette.crateLight))
        }
    }

    private func drawViaducts(_ context: GraphicsContext) {
        let unit = camera.unit
        guard !state.viaducts.isEmpty else { return }
        let edge = context.resolve(.color(Palette.roadEdge)), deck = context.resolve(.color(Palette.deck))
        for bridge in state.viaducts {
            let path = camera.path([Hex.position(bridge.a), Hex.position(bridge.b)])
            var shade = context
            shade.translateBy(x: 0.1 * unit, y: 0.2 * unit)
            shade.stroke(path, with: .color(.black.opacity(0.18)), style: StrokeStyle(lineWidth: 0.5 * unit, lineCap: .round))
            context.stroke(path, with: edge, style: StrokeStyle(lineWidth: 0.62 * unit, lineCap: .round))
            context.stroke(path, with: deck, style: StrokeStyle(lineWidth: 0.51 * unit, lineCap: .round))
        }
    }

    private static func right(_ heading: Vector) -> Vector { Vector(-heading.y, heading.x) }

    private func spot(of car: Car) -> (place: Vector, heading: Vector) {
        let cell = car.cell!, here = Hex.position(cell), moved = car.travelled + car.speed * ahead
        func bridgeWay(_ index: Int) -> Vector {
            let bridge = state.viaducts[index], gap = Hex.position(bridge.other(than: cell)) - here
            return gap * (1 / gap.length)
        }
        if let index = car.viaduct {
            let way = bridgeWay(index)
            return (here + way * moved + Self.right(way) * Self.lane, way)
        }
        let time = min(1, moved)
        if state.roundabouts.contains(cell), car.entry < 6, car.exit < 6 { return circling(car, here, time) }
        let up = state.viaduct(at: cell).map(bridgeWay) ?? Vector(1, 0)
        let into = car.entry < 6 ? Hex.ways[car.entry] * -1 : up * -1, out = car.exit < 6 ? Hex.ways[car.exit] : up
        let start = car.entry < 6 ? into * -0.5 + Self.right(into) * Self.lane : Self.right(into) * Self.lane
        let end = car.exit < 6 ? out * 0.5 + Self.right(out) * Self.lane : Self.right(out) * Self.lane
        // Na meia-volta, a curva passa além do centro.
        let bend = car.entry == car.exit ? into * 0.25 : (Self.right(into) + Self.right(out)) * Self.lane
        let place = start * ((1 - time) * (1 - time)) + bend * (2 * time * (1 - time)) + end * (time * time)
        let slope = (bend - start) * (1 - time) + (end - bend) * time
        return (here + place, slope.length > 0.01 ? slope : out)
    }

    /// Gira em volta da ilha, no sentido anti-horário.
    private func circling(_ car: Car, _ here: Vector, _ time: Double) -> (Vector, Vector) {
        func place(_ time: Double) -> Vector {
            let from = Double(car.entry) * .pi / 3 - 0.25
            var to = Double(car.exit) * .pi / 3 + 0.25
            while to > from - 0.1 { to -= 2 * .pi }
            let ease = time * time * (3 - 2 * time), angle = from + (to - from) * ease
            let radius = 0.32 + 0.2 * pow(abs(time * 2 - 1), 3)
            return Vector(cos(angle), sin(angle)) * radius
        }
        let a = place(max(0, time - 0.02)), b = place(min(1, time + 0.02))
        return (here + place(time), b - a)
    }
}
