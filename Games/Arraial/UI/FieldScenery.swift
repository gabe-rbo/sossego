import ArraialRules
import DefenseKit
import SuiteCore
import SuiteUI
import SwiftUI

/// Chão, caminho, enfeites e pontos de construção. Não muda durante a partida, então só é desenhado uma vez.
struct FieldScenery: View, Equatable {
    let stage: Int
    let unit: CGFloat

    var body: some View {
        Canvas { context, _ in SceneryDrawing(stage: Stage.all[stage], seed: stage, unit: unit).draw(&context) }
            .frame(width: unit * ArraialState.width, height: unit * ArraialState.height)
            .accessibilityHidden(true)
    }
}

/// Cores do chão de cada cenário, no claro e no escuro.
struct SceneryPalette {
    let ground, patch, path, edge, leaf, darkLeaf: Color

    init(_ scenery: Scenery) {
        func make(_ values: [(UInt32, UInt32)]) -> [Color] { values.map { Color(light: $0.0, dark: $0.1) } }
        let colors: [Color] = switch scenery {
        case .field: make([(0xA9CB86, 0x3F5A3B), (0x9CC079, 0x385234), (0xE6CF9F, 0x8C7850), (0xC9AE79, 0x6B5A3A),
                           (0x6FA653, 0x4E7A42), (0x558941, 0x3C6234)])
        case .river: make([(0xA5CC97, 0x3B5943), (0x97C189, 0x34503B), (0xE3D0A8, 0x8A7A57), (0xC4AE82, 0x695C3F),
                           (0x5FA067, 0x467853), (0x4A8553, 0x365F42)])
        case .marsh: make([(0x9DB98C, 0x37503F), (0x8EAC80, 0x304738), (0xCDBE95, 0x7A6F52), (0xAD9E76, 0x5C543D),
                           (0x5E9068, 0x43694F), (0x497853, 0x33543F)])
        case .coffee: make([(0xC4C58C, 0x55573A), (0xB8B97E, 0x4C4E33), (0xD9A97B, 0x855F42), (0xBA8A5E, 0x654631),
                            (0x4F8A4A, 0x3E6C3C), (0x3C7039, 0x2F542E)])
        case .crossroads: make([(0xD3CB8D, 0x5D5A3C), (0xC8BF80, 0x535135), (0xEAD6AC, 0x91805A), (0xCBB484, 0x6F6143),
                                (0x8FA855, 0x647A42), (0x768E42, 0x4F6234)])
        case .mountain: make([(0xB4C3A8, 0x465248), (0xA6B69A, 0x3E4940), (0xD9CDB4, 0x837A67), (0xB7AA8E, 0x635C4D),
                              (0x5B8A6B, 0x43684F), (0x477257, 0x335240)])
        case .stream: make([(0x96C48C, 0x345640), (0x88B87E, 0x2D4C38), (0xDFCB9C, 0x867651), (0xBEA877, 0x65583B),
                            (0x4D955A, 0x3A6F48), (0x3A7A48, 0x2B5738)])
        case .night: make([(0x5F7F7A, 0x26363B), (0x567470, 0x213034), (0xA89B86, 0x5F574E), (0x867A68, 0x464039),
                           (0x3F6B62, 0x2C4C49), (0x32574F, 0x223B39)])
        }
        (ground, patch, path) = (colors[0], colors[1], colors[2])
        (edge, leaf, darkLeaf) = (colors[3], colors[4], colors[5])
    }
}

struct SceneryDrawing {
    let stage: Stage
    let seed: Int
    let unit: CGFloat
    /// Na miniatura da biblioteca, sem os pontos de construção vazios.
    var showsSpots = true

    private func point(_ place: Place) -> CGPoint { CGPoint(x: place.x * unit, y: place.y * unit) }

    static func path(_ route: Route, unit: CGFloat) -> Path {
        var path = Path()
        for (index, sample) in route.samples.enumerated() where index.isMultiple(of: 4) || index == route.samples.count - 1 {
            let point = CGPoint(x: sample.x * unit, y: sample.y * unit)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    func draw(_ context: inout GraphicsContext) {
        let palette = SceneryPalette(stage.scenery)
        let board = CGRect(x: 0, y: 0, width: ArraialState.width * unit, height: ArraialState.height * unit)
        context.clip(to: Path(roundedRect: board, cornerRadius: unit * 0.5))
        context.fill(Path(board), with: .color(palette.ground))
        var random = SeededGenerator(seed: UInt64(seed) + 77)
        for _ in 0..<26 {
            let center = CGPoint(x: Double(random.int(below: 200)) / 10 * unit, y: Double(random.int(below: 120)) / 10 * unit)
            let size = (1.2 + Double(random.int(below: 20)) / 10) * unit
            context.fill(Path(ellipseIn: CGRect(x: center.x - size, y: center.y - size * 0.4, width: size * 2, height: size * 0.8)),
                         with: .color(palette.patch))
        }
        drawWater(&context)
        let width = Stage.pathWidth * unit
        for (extra, color) in [(0.22, palette.edge), (0, palette.path)] {
            for route in stage.routes {
                context.stroke(Self.path(route, unit: unit), with: .color(color),
                               style: StrokeStyle(lineWidth: width + extra * unit, lineCap: .round, lineJoin: .round))
            }
        }
        for route in stage.routes {
            for step in stride(from: 0.4, to: route.length, by: 0.55) {
                let shift = Double(random.int(below: 100)) / 100 - 0.5
                let spot = point(route.point(at: step, offset: shift))
                let size = unit * (0.05 + Double(random.int(below: 6)) / 100)
                context.fill(Path(ellipseIn: CGRect(x: spot.x, y: spot.y, width: size * 1.6, height: size)),
                             with: .color(palette.edge.opacity(0.6)))
            }
        }
        if showsSpots { drawSpots(&context) }
        drawDecorations(&context, palette, &random)
        drawGates(&context)
    }

    /// Um rio que o caminho cruza por pontes de tábua.
    private func drawWater(_ context: inout GraphicsContext) {
        let water = Color(light: 0x7DB7D8, dark: 0x2F5F7C), shine = Color(light: 0xB5DAEC, dark: 0x4A7F9C)
        func river(_ places: [Place], _ width: Double) {
            let path = Self.path(Route(places), unit: unit)
            context.stroke(path, with: .color(Color(light: 0xDCCB98, dark: 0x5F5A42)),
                           style: StrokeStyle(lineWidth: (width + 0.3) * unit, lineCap: .round))
            context.stroke(path, with: .color(water), style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
            context.stroke(path, with: .color(shine),
                           style: StrokeStyle(lineWidth: 0.05 * unit, lineCap: .round, dash: [unit * 0.7, unit * 1.3]))
        }
        switch stage.scenery {
        case .river: river([Place(9.6, -1), Place(8.6, 5.5), Place(9.8, 9), Place(8.8, 13)], 1.4)
        case .stream: river([Place(10.6, -1), Place(9.4, 5.6), Place(1, 5.9), Place(-2, 6.4)], 0.9)
        case .marsh:
            for (place, width, height) in [(Place(1.2, 6), 3.4, 1.4), (Place(17.5, 3), 5, 2.2), (Place(10.5, 10.6), 4.4, 1.5)] {
                let center = point(place)
                let rect = CGRect(x: center.x - width * unit / 2, y: center.y - height * unit / 2, width: width * unit, height: height * unit)
                context.fill(Path(ellipseIn: rect.insetBy(dx: -unit * 0.15, dy: -unit * 0.12)), with: .color(Color(light: 0x7C9467, dark: 0x2B4033)))
                context.fill(Path(ellipseIn: rect), with: .color(water.opacity(0.85)))
                context.fill(Path(ellipseIn: rect.insetBy(dx: rect.width * 0.3, dy: rect.height * 0.42)), with: .color(shine))
            }
        default: break
        }
    }

    /// Onde dá para construir: um terreno limpo com estacas.
    private func drawSpots(_ context: inout GraphicsContext) {
        for spot in stage.spots {
            let center = point(spot)
            func ring(_ size: Double) -> Path {
                Path(ellipseIn: CGRect(x: center.x - size * unit / 2, y: center.y - size * unit * 0.36,
                                       width: size * unit, height: size * unit * 0.72))
            }
            context.fill(ring(1.4), with: .color(Color(light: 0x8E744C, dark: 0x4A3D2A)))
            context.fill(ring(1.24), with: .color(Color(light: 0xC9AC78, dark: 0x6F5F42)))
            context.stroke(ring(0.8), with: .color(Color(light: 0xA88A58, dark: 0x574A33)),
                           style: StrokeStyle(lineWidth: 0.05 * unit, dash: [unit * 0.14, unit * 0.12]))
        }
    }

    private func drawDecorations(
        _ context: inout GraphicsContext, _ palette: SceneryPalette, _ random: inout SeededGenerator
    ) {
        // Longe do caminho e das construções, e desenhados de cima para baixo.
        var places: [(place: Place, kind: Int, size: Double)] = []
        for _ in 0..<240 {
            let place = Place(Double(random.int(below: 200)) / 10, 0.7 + Double(random.int(below: 114)) / 10)
            let (kind, size) = (random.int(below: 10), 0.8 + Double(random.int(below: 40)) / 100)
            guard places.count < 46, stage.nearestPath(to: place)!.gap > 1.15,
                  stage.spots.allSatisfy({ $0.distance(to: place) > 1.15 && !(abs($0.x - place.x) < 0.9 && place.y > $0.y && place.y - $0.y < 1.7) }),
                  places.allSatisfy({ $0.place.distance(to: place) > 0.85 }) else { continue }
            places.append((place, kind, size))
        }
        for item in places.sorted(by: { $0.place.y < $1.place.y }) {
            var local = context
            local.translateBy(x: item.place.x * unit, y: item.place.y * unit)
            draw(item.kind, size: item.size, Pen(context: local, unit: unit * item.size), palette)
        }
    }

    private func draw(_ kind: Int, size: Double, _ pen: Pen, _ palette: SceneryPalette) {
        switch (stage.scenery, kind) {
        case (.coffee, 0...7):
            // Pé de café, com os frutos vermelhos.
            pen.oval(0, 0, 0.7, 0.24, .black.opacity(0.16))
            pen.oval(0, -0.26, 0.72, 0.6, palette.darkLeaf)
            pen.oval(-0.05, -0.32, 0.54, 0.44, palette.leaf)
            for (x, y) in [(-0.18, -0.3), (0.05, -0.2), (0.14, -0.4), (-0.04, -0.46)] { pen.oval(x, y, 0.09, 0.09, Ink.red) }
        case (.mountain, 0...4), (.crossroads, 0...2), (.night, 0...1), (_, 0):
            pen.oval(0.03, 0.02, 0.8, 0.28, .black.opacity(0.16))
            let stone = Color(light: 0xA3A79F, dark: 0x5E6560), shade = Color(light: 0x858A83, dark: 0x484E4A)
            pen.shape([(-0.4, 0), (-0.32, -0.3), (-0.05, -0.46), (0.25, -0.34), (0.4, 0)], stone)
            pen.shape([(0.05, 0), (-0.05, -0.46), (0.25, -0.34), (0.4, 0)], shade)
        case (.marsh, 1...5), (.stream, 1...2), (.river, 1...2):
            // Taboa.
            for (x, lean) in [(-0.16, -0.08), (0, 0.02), (0.15, 0.1)] {
                pen.line([(x, 0), (x + lean, -0.72)], 0.05, palette.darkLeaf)
                pen.line([(x + lean * 0.8, -0.56), (x + lean, -0.74)], 0.1, Ink.darkWood)
            }
        case (_, 1...2):
            pen.oval(0, 0, 0.66, 0.2, .black.opacity(0.14))
            pen.oval(-0.14, -0.14, 0.44, 0.36, palette.darkLeaf)
            pen.oval(0.12, -0.18, 0.46, 0.4, palette.leaf)
        case (.field, 3...4), (.crossroads, 3...5), (.river, 3):
            for (x, y, color) in [(-0.2, 0.0, Ink.gold), (0.05, -0.12, Ink.lime), (0.22, 0.04, Ink.gold)] {
                pen.line([(x, y), (x, y - 0.14)], 0.03, palette.darkLeaf)
                pen.oval(x, y - 0.18, 0.13, 0.13, color)
                pen.oval(x, y - 0.18, 0.05, 0.05, Ink.fire)
            }
        case (.mountain, _), (.night, 5...9):
            // Araucária.
            pen.oval(0, 0, 0.7, 0.24, .black.opacity(0.18))
            pen.line([(0, 0), (0, -1.05)], 0.12, Ink.darkWood)
            for (y, width) in [(-0.86, 1.1), (-1.06, 0.84), (-1.24, 0.5)] {
                pen.curve((-width / 2, y - 0.14), (0, y + 0.2), (width / 2, y - 0.14), 0.13, palette.darkLeaf)
                pen.curve((-width / 2, y - 0.18), (0, y + 0.12), (width / 2, y - 0.18), 0.08, palette.leaf)
            }
        default:
            pen.oval(0, 0, 0.9, 0.3, .black.opacity(0.18))
            pen.line([(0, 0), (0, -0.5)], 0.15, Ink.darkWood)
            pen.oval(0, -0.76, 1.0, 0.86, palette.darkLeaf)
            pen.oval(-0.1, -0.86, 0.78, 0.64, palette.leaf)
            pen.oval(-0.2, -0.98, 0.3, 0.2, .white.opacity(0.14))
        }
    }

    /// O pórtico do arraial em cada saída, com bandeirinhas.
    private func drawGates(_ context: inout GraphicsContext) {
        var drawn: [Place] = []
        for route in stage.routes {
            // O último trecho que ainda aparece no campo.
            var distance = route.length
            while distance > 0 {
                let place = route.point(at: distance)
                if place.x < 19.3, place.y < 11.4 { break }
                distance -= 0.1
            }
            let place = route.point(at: distance)
            guard drawn.allSatisfy({ $0.distance(to: place) > 1 }) else { continue }
            drawn.append(place)
            let heading = route.heading(at: distance)
            var local = context
            local.translateBy(x: place.x * unit, y: place.y * unit)
            let pen = Pen(context: local, unit: unit)
            let (x, y) = (-heading.y * 0.95, heading.x * 0.95)
            let (a, b) = ((min(x, -x), x < 0 ? y : -y), (max(x, -x), x < 0 ? -y : y))
            for post in [a, b] {
                pen.oval(post.0, post.1, 0.3, 0.14, .black.opacity(0.2))
                pen.line([(post.0, post.1), (post.0, post.1 - 1.0)], 0.13, Ink.darkWood)
                pen.oval(post.0, post.1 - 1.06, 0.2, 0.2, Ink.gold)
            }
            let top = (a.1 - 0.95, b.1 - 0.95)
            pen.curve((a.0, top.0), ((a.0 + b.0) / 2, (top.0 + top.1) / 2 + 0.5), (b.0, top.1), 0.035, Ink.lime)
            for step in 1...5 {
                let t = Double(step) / 6
                let flagX = a.0 + (b.0 - a.0) * t
                let flagY = top.0 + (top.1 - top.0) * t + 4 * 0.25 * t * (1 - t)
                let color = [Ink.red, Ink.gold, Ink.blue, Ink.green, Ink.fire][step - 1]
                pen.shape([(flagX - 0.09, flagY), (flagX + 0.09, flagY), (flagX + 0.09, flagY + 0.24),
                           (flagX, flagY + 0.16), (flagX - 0.09, flagY + 0.24)], color)
            }
        }
    }
}
