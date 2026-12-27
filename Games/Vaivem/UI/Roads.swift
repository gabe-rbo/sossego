import ArcadeKit
import SwiftUI
import VaivemRules

/// As ruas, refeitas só quando mudam.
struct RoadsView: View, Equatable {
    let state: VaivemState
    let camera: Camera

    nonisolated static func == (a: Self, b: Self) -> Bool {
        // Entre duas partidas o número de obras pode coincidir.
        a.camera == b.camera && a.state.revision == b.state.revision && a.state.roads == b.state.roads
            && a.state.roundabouts == b.state.roundabouts && a.state.options.region == b.state.options.region
    }

    var body: some View {
        Canvas { context, _ in draw(in: context) }
            .accessibilityHidden(true)
    }

    func draw(in context: GraphicsContext) {
        let unit = camera.unit
        var streets = Path(), bridges = Path(), marks = Path(), planks = Path()
        for cell in 0..<Hex.count where state.isPaved(cell) {
            let place = Hex.position(cell), sides = (0..<6).filter { state.isLinked(cell, $0) }
            var piece = Path()
            if sides.count == 2 {
                // Uma curva macia entre os dois lados.
                piece.move(to: camera.point(place + Hex.ways[sides[0]] * 0.5))
                piece.addQuadCurve(to: camera.point(place + Hex.ways[sides[1]] * 0.5), control: camera.point(place))
                if state.region.ground[cell] == .land { marks.addPath(piece) }
            } else {
                for side in sides { piece.addPath(camera.path([place, place + Hex.ways[side] * 0.5])) }
                if sides.count == 1, state.region.ground[cell] == .land { marks.addPath(piece) }
            }
            // O caminho até a garagem de cada casa.
            for side in sides {
                guard let next = Hex.neighbor(cell, side), state.isBuilt[next] else { continue }
                piece.addPath(camera.path([place + Hex.ways[side] * 0.5, place + Hex.ways[side] * 0.8]))
            }
            streets.addPath(piece)
            if state.region.ground[cell] == .water {
                bridges.addPath(piece)
                if sides.count == 2 { planks.addPath(piece) }
            }
        }
        func stroke(_ path: Path, _ width: Double, _ color: Color, dash: [CGFloat] = [], cap: CGLineCap = .round) {
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * unit, lineCap: cap, lineJoin: .round, dash: dash))
        }
        var shade = context
        shade.translateBy(x: 0.03 * unit, y: 0.06 * unit)
        shade.stroke(streets, with: .color(.black.opacity(0.13)), style: StrokeStyle(lineWidth: 0.66 * unit, lineCap: .round, lineJoin: .round))
        stroke(streets, 0.64, Palette.roadEdge)
        stroke(bridges, 0.74, Palette.bridge, cap: .butt)
        stroke(streets, 0.54, Palette.road)
        stroke(planks, 0.54, Palette.bridge.opacity(0.35), dash: [0.05 * unit, 0.1 * unit], cap: .butt)
        stroke(marks, 0.035, Palette.roadMark, dash: [0.14 * unit, 0.12 * unit])
        for cell in state.roundabouts {
            let place = Hex.position(cell)
            context.fill(camera.circle(place, 0.52), with: .color(Palette.roadEdge))
            context.fill(camera.circle(place, 0.47), with: .color(Palette.road))
            context.fill(camera.circle(place, 0.19), with: .color(Palette.roadEdge))
            context.fill(camera.circle(place, 0.165), with: .color(Palette.tree))
            context.fill(camera.circle(place - Vector(0.03, 0.03), 0.07), with: .color(Palette.treeShade))
        }
    }
}
