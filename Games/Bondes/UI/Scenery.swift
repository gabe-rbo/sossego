import ArcadeKit
import BondesRules
import SuiteCore
import SwiftUI

/// Terra, morros, água e árvores. Só é refeito quando a vista se abre.
struct SceneryView: View, Equatable {
    let town: Int
    let camera: Camera

    var body: some View {
        Canvas { context, size in Scenery.all[town].draw(in: context, size: size, camera: camera) }
            .accessibilityHidden(true)
    }
}

/// O enfeite fixo de uma cidade, sorteado uma vez.
struct Scenery: Sendable {
    let water: [Water]
    /// Camadas de papel, de baixo para cima.
    let hills: [[Vector]]
    let trees: [(place: Vector, size: Double)]
    let waves: [Vector]

    static let all = Town.all.indices.map { Scenery(Town.all[$0], seed: UInt64($0) + 41) }

    init(_ town: Town, seed: UInt64) {
        var random = SeededGenerator(seed: seed)
        func fraction() -> Double { Double(random.int(below: 1001)) / 1000 }
        func somewhere() -> Vector { Vector(-1 + fraction() * 28, -1 + fraction() * 18) }
        func isDry(_ place: Vector, _ margin: Double) -> Bool {
            !town.isWater(place) && (0..<8).allSatisfy { step in
                let angle = Double(step) * .pi / 4
                return !town.isWater(place + Vector(cos(angle), sin(angle)) * margin)
            }
        }
        water = town.water
        var hills: [[Vector]] = []
        for _ in 0..<9 {
            let center = somewhere(), radius = 1.8 + fraction() * 1.6, phase = fraction() * 6
            for layer in 0..<3 {
                let scale = radius * (1 - Double(layer) * 0.3)
                hills.append((0..<28).map { step in
                    let angle = Double(step) * 2 * .pi / 28
                    let wobble = 1 + 0.12 * sin(angle * 3 + phase) + 0.07 * sin(angle * 5 + phase * 2)
                    return center + Vector(cos(angle) * 1.35, sin(angle)) * (scale * wobble)
                })
            }
        }
        self.hills = hills
        var trees: [(Vector, Double)] = []
        for _ in 0..<46 {
            let center = somewhere()
            for _ in 0..<(1 + random.int(below: 4)) {
                let place = center + Vector(fraction() - 0.5, fraction() - 0.5) * 1.3
                if isDry(place, 0.45) { trees.append((place, 0.17 + fraction() * 0.13)) }
            }
        }
        self.trees = trees.sorted { $0.0.y < $1.0.y }
        waves = (0..<500).map { _ in somewhere() }.filter { place in
            town.isWater(place) && town.isWater(place + Vector(0.4, 0.1)) && town.isWater(place - Vector(0.4, 0.1))
        }
    }

    func draw(in context: GraphicsContext, size: CGSize, camera: Camera) {
        let unit = camera.unit
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.land))
        for hill in hills { context.fill(camera.path(hill, closed: true), with: .color(Palette.hill.opacity(0.5))) }
        for (extra, color) in [(0.34, Palette.shore), (0, Palette.water)] {
            for body in water {
                switch body.shape {
                case .river(let width):
                    context.stroke(camera.path(body.points), with: .color(color),
                                   style: StrokeStyle(lineWidth: (width + extra) * unit, lineCap: .round, lineJoin: .round))
                case .lake:
                    let path = camera.path(body.points, closed: true)
                    context.fill(path, with: .color(color))
                    if extra > 0 { context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: extra * unit, lineJoin: .round)) }
                }
            }
        }
        var marks = Path()
        for wave in waves {
            marks.move(to: camera.point(wave - Vector(0.2, 0)))
            marks.addQuadCurve(to: camera.point(wave), control: camera.point(wave - Vector(0.1, 0.1)))
            marks.addQuadCurve(to: camera.point(wave + Vector(0.2, 0)), control: camera.point(wave + Vector(0.1, 0.1)))
        }
        context.stroke(marks, with: .color(Palette.wave), style: StrokeStyle(lineWidth: max(1, unit * 0.05), lineCap: .round))
        for tree in trees {
            context.fill(camera.circle(tree.place + Vector(0.04, 0.05), tree.size), with: .color(Palette.treeShade))
            context.fill(camera.circle(tree.place, tree.size * 0.86), with: .color(Palette.tree))
        }
    }
}
