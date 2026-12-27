import ArcadeKit
import SuiteCore
import SwiftUI
import VaivemRules

/// Lavouras, água, morros e árvores. Só é refeito quando a vista se abre.
struct SceneryView: View, Equatable {
    let region: Int
    let camera: Camera

    var body: some View {
        Canvas { context, size in Scenery.all[region].draw(in: context, size: size, camera: camera) }
            .accessibilityHidden(true)
    }
}

/// O enfeite fixo de uma região, sorteado uma vez.
struct Scenery: Sendable {
    private struct Field: Sendable {
        var cells: [Vector] = []
        var furrows: [(Vector, Vector)] = []
    }

    private var fields = [Field](repeating: Field(), count: 3)
    /// Trechos que, engrossados, formam a água e os morros.
    private var water: [(Vector, Vector)] = []
    private var rock: [(Vector, Vector)] = []
    private var peaks: [(place: Vector, size: Double)] = []
    private var trees: [(place: Vector, size: Double)] = []
    private var waves: [Vector] = []

    static let all = Region.all.indices.map { Scenery(Region.all[$0], seed: UInt64($0) + 17) }

    init(_ region: Region, seed: UInt64) {
        var random = SeededGenerator(seed: seed)
        func fraction() -> Double { Double(random.int(below: 1001)) / 1000 }
        // Cada casa pertence à lavoura da semente mais próxima.
        let seeds = (0..<34).map { index in
            (place: Vector(-1 + fraction() * 30, -1 + fraction() * 18), tone: index % 3, angle: Double(random.int(below: 3)) * .pi / 3)
        }
        for row in -2..<Hex.rows + 2 {
            for column in -2..<Hex.columns + 2 {
                let place = Vector(Double(column) + (abs(row) % 2 == 1 ? 0.5 : 0), Double(row) * Hex.rowHeight)
                let field = seeds.min { ($0.place - place).length < ($1.place - place).length }!
                fields[field.tone].cells.append(place)
                let along = Vector(cos(field.angle), sin(field.angle)) * 0.36, across = Vector(-sin(field.angle), cos(field.angle)) * 0.29
                for step in -1...1 { fields[field.tone].furrows.append((place + across * Double(step) - along, place + across * Double(step) + along)) }
            }
        }
        for cell in 0..<Hex.count where region.ground[cell] != .land {
            let kind = region.ground[cell], here = Hex.position(cell)
            var links = [(here, here + Vector(0.001, 0))]
            for side in 0..<3 {
                if let next = Hex.neighbor(cell, side), region.ground[next] == kind { links.append((here, Hex.position(next))) }
            }
            // Na borda, a água segue para fora do mapa.
            let row = cell / Hex.columns, column = cell % Hex.columns
            if row == 0 { links.append((here, here - Vector(0, 2))) }
            if row == Hex.rows - 1 { links.append((here, here + Vector(0, 2))) }
            if column == 0 { links.append((here, here - Vector(2, 0))) }
            if column == Hex.columns - 1 { links.append((here, here + Vector(2, 0))) }
            if kind == .water {
                water += links
                if random.chance(1, in: 2) { waves.append(here + Vector(fraction() - 0.5, fraction() - 0.5) * 0.4) }
            } else {
                rock += links
                peaks.append((here + Vector(fraction() - 0.5, fraction() - 0.5) * 0.2, 0.34 + fraction() * 0.2))
            }
        }
        // Árvores nos cantos entre três casas, onde a rua quase não passa.
        for cell in 0..<Hex.count where random.chance(1, in: 5) {
            let around = [cell, Hex.neighbor(cell, 0), Hex.neighbor(cell, 1)].compactMap { $0 }
            guard around.count == 3, around.allSatisfy({ region.ground[$0] == .land }) else { continue }
            let corner = around.reduce(Vector(0, 0)) { $0 + Hex.position($1) } * (1 / 3)
            for _ in 0..<(1 + random.int(below: 3)) {
                trees.append((corner + Vector(fraction() - 0.5, fraction() - 0.5) * 0.34, 0.1 + fraction() * 0.07))
            }
        }
        trees.sort { $0.place.y < $1.place.y }
        peaks.sort { $0.place.y < $1.place.y }
    }

    func draw(in context: GraphicsContext, size: CGSize, camera: Camera) {
        let unit = camera.unit
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.fields[0]))
        for (index, field) in fields.enumerated() {
            var cells = Path(), furrows = Path()
            for cell in field.cells { cells.addPath(camera.path(Camera.corners(cell, 0.59), closed: true)) }
            for furrow in field.furrows { furrows.addPath(camera.path([furrow.0, furrow.1])) }
            context.fill(cells, with: .color(Palette.fields[index]))
            context.stroke(furrows, with: .color(Palette.furrow.opacity(0.4)), style: StrokeStyle(lineWidth: max(0.5, 0.035 * unit), lineCap: .round))
        }
        func blob(_ links: [(Vector, Vector)], _ width: Double, _ color: Color, shift: Vector = Vector(0, 0)) {
            var path = Path()
            for link in links { path.addPath(camera.path([link.0 + shift, link.1 + shift])) }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
        }
        blob(water, 1.32, Palette.shore)
        blob(water, 1.08, Palette.water)
        var marks = Path()
        for wave in waves {
            marks.move(to: camera.point(wave - Vector(0.2, 0)))
            marks.addQuadCurve(to: camera.point(wave), control: camera.point(wave - Vector(0.1, 0.1)))
            marks.addQuadCurve(to: camera.point(wave + Vector(0.2, 0)), control: camera.point(wave + Vector(0.1, 0.1)))
        }
        context.stroke(marks, with: .color(Palette.wave), style: StrokeStyle(lineWidth: max(1, unit * 0.05), lineCap: .round))
        blob(rock, 1.08, Palette.rockDark, shift: Vector(0.03, 0.06))
        blob(rock, 1.04, Palette.rock)
        for peak in peaks {
            // Uma pedra facetada: uma face clara e uma escura.
            let top = peak.place - Vector(0.02, peak.size * 0.55), left = peak.place + Vector(-peak.size, peak.size * 0.5)
            let right = peak.place + Vector(peak.size, peak.size * 0.5), middle = peak.place + Vector(peak.size * 0.15, peak.size * 0.62)
            context.fill(camera.path([top, left, middle], closed: true), with: .color(Palette.rockLight))
            context.fill(camera.path([top, middle, right], closed: true), with: .color(Palette.rockDark))
        }
        for tree in trees {
            context.fill(camera.circle(tree.place + Vector(0.03, 0.04), tree.size), with: .color(Palette.treeShade))
            context.fill(camera.circle(tree.place, tree.size * 0.86), with: .color(Palette.tree))
        }
    }
}
