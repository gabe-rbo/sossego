import ArcadeKit
import SwiftUI
import VaivemRules

/// O que o jogador está fazendo com as ruas.
struct Sketch: Equatable {
    enum Mode: Equatable { case drawing, erasing, viaduct }
    var mode: Mode
    /// Casas por onde a rua já passou neste traço.
    var cells: [Int]
    /// Se a ligação que chega a cada casa foi feita agora, e pode ser desfeita ao voltar.
    var isNew: [Bool] = [false]
    /// Saída que a casa do começo tinha antes deste traço.
    var oldExit: Int?
    var pointer: Vector
    var problem: BuildProblem?
}

/// Avisos por cima dos telhados: construções que surgem, anéis, cursor e o traço em andamento.
struct SignalsDrawing {
    let state: VaivemState
    let camera: Camera
    let sketch: Sketch?
    /// Começo do viaduto escolhido com um clique.
    let anchor: Int?
    let cursor: Int?
    let isPenDown: Bool

    func draw(in context: GraphicsContext) {
        let unit = camera.unit
        for (building, age) in Building.all(state, settled: false) {
            let time = min(1, Double(age) / 30)
            building.draw(in: context, camera: camera, pop: max(0.05, 1 + 1.7 * pow(time - 1, 3) + 0.7 * pow(time - 1, 2)))
        }
        for shop in state.shops {
            let middle = Building.center(of: shop.cells), age = Double(state.clock - shop.openedAt) / 60
            if state.clock > 120, age < 2.4 {
                let wave = age.truncatingRemainder(dividingBy: 1.2) / 1.2
                context.stroke(camera.circle(middle, 1.05 + wave * 1.2), with: .color(.white.opacity(1 - wave)), lineWidth: 0.09 * unit)
            }
            let served = Double(state.clock - shop.servedAt) / 24
            if served < 1 {
                context.stroke(camera.circle(middle, 1.02 + served * 0.3), with: .color(Palette.kind(shop.kind).opacity(0.7 * (1 - served))), lineWidth: 0.07 * unit)
            }
            if shop.crowding > 0 { drawAlarm(shop, middle, context) }
        }
        // Casa sem rua: um contorno que pulsa.
        for home in state.homes where state.roads[home.cell] == 0 && state.clock - home.openedAt > 60 {
            let pulse = 0.5 + 0.5 * sin(Double(state.clock) / 14)
            context.stroke(camera.circle(Hex.position(home.cell), 0.52 + pulse * 0.06), with: .color(Palette.notice.opacity(0.45 + 0.5 * pulse)),
                           style: StrokeStyle(lineWidth: max(1.2, 0.06 * unit), dash: [0.16 * unit, 0.12 * unit]))
        }
        if let anchor { context.stroke(camera.circle(Hex.position(anchor), 0.42), with: .color(.accentColor), lineWidth: max(2, 0.09 * unit)) }
        if let sketch { draw(sketch, context) }
        if let cursor {
            let ring = camera.path(Camera.corners(Hex.position(cursor), 0.56), closed: true)
            context.stroke(ring, with: .color(.white), lineWidth: max(3, 0.13 * unit))
            context.stroke(ring, with: .color(.accentColor), style: StrokeStyle(lineWidth: max(2, 0.08 * unit), dash: isPenDown ? [] : [0.2 * unit, 0.12 * unit]))
            if isPenDown { context.fill(camera.circle(Hex.position(cursor), 0.12), with: .color(.accentColor)) }
        }
    }

    private func drawAlarm(_ shop: Shop, _ middle: Vector, _ context: GraphicsContext) {
        let unit = camera.unit, radius = 1.12
        context.stroke(camera.circle(middle, radius), with: .color(Palette.danger.opacity(0.25)), lineWidth: 0.16 * unit)
        var arc = Path()
        arc.addArc(center: camera.point(middle), radius: radius * unit, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * shop.crowding), clockwise: false)
        context.stroke(arc, with: .color(Palette.danger), style: StrokeStyle(lineWidth: 0.16 * unit, lineCap: .round))
        guard shop.crowding > 0.4 else { return }
        // O aviso balança mais depressa perto do fim.
        let bounce = abs(sin(Double(state.clock) / (shop.crowding > 0.75 ? 7 : 12))) * 0.12, size = max(0.26, 8 / unit)
        let sign = middle + Vector(0, -radius - 0.3 - bounce)
        context.fill(camera.circle(sign, size), with: .color(Palette.danger))
        context.stroke(camera.path([sign - Vector(0, size * 0.55), sign + Vector(0, size * 0.1)]), with: .color(.white),
                       style: StrokeStyle(lineWidth: size * 0.3 * unit, lineCap: .round))
        context.fill(camera.circle(sign + Vector(0, size * 0.55), size * 0.17), with: .color(.white))
    }

    private func draw(_ sketch: Sketch, _ context: GraphicsContext) {
        let unit = camera.unit
        switch sketch.mode {
        case .erasing:
            context.stroke(camera.circle(sketch.pointer, 0.42), with: .color(Palette.danger), style: StrokeStyle(lineWidth: max(2, 0.08 * unit), dash: [0.16 * unit, 0.1 * unit]))
        case .drawing, .viaduct:
            guard let last = sketch.cells.last else { return }
            let isBlocked = sketch.problem != nil, color = isBlocked ? Palette.danger : sketch.mode == .viaduct ? Color.accentColor : Palette.road
            let start = Hex.position(last), width = (sketch.mode == .viaduct ? 0.5 : 0.3) * unit
            if (sketch.pointer - start).length > 0.3 {
                context.stroke(camera.path([start, sketch.pointer]), with: .color(color.opacity(0.8)),
                               style: StrokeStyle(lineWidth: width, lineCap: .round, dash: isBlocked ? [0.2 * unit, 0.4 * unit] : []))
            }
            context.fill(camera.circle(sketch.pointer, 0.17), with: .color(color))
            context.stroke(camera.circle(sketch.pointer, 0.17), with: .color(Palette.roadEdge), lineWidth: max(1, 0.05 * unit))
        }
    }
}

/// A grade, só enquanto se desenha.
struct GridView: View, Equatable {
    let region: Int
    let camera: Camera

    var body: some View {
        Canvas { context, _ in
            var dots = Path()
            for cell in 0..<Hex.count where Region.all[region].ground[cell] != .rock { dots.addPath(camera.circle(Hex.position(cell), 0.06)) }
            context.fill(dots, with: .color(Palette.roadEdge.opacity(0.75)))
        }
        .accessibilityHidden(true)
    }
}
