import CanteiroRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O jardim sem a peça na mão: só é redesenhado quando a posição ou o tamanho mudam, não quando o mouse anda.
struct CanteiroGardenView: View, Equatable {
    let facts: CanteiroFacts
    let cell: CGFloat
    let showsCorners: Bool
    let act: (GridPoint) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.facts.state == b.facts.state && a.cell == b.cell && a.showsCorners == b.showsCorners
    }

    private var side: Int { facts.side }
    private var state: CanteiroState { facts.state }

    var body: some View {
        Canvas { context, _ in draw(&context) }
            .accessibilityLabel("Jardim de \(side) por \(side)")
            .accessibilityChildren { cells }
    }

    private func draw(_ context: inout GraphicsContext) {
        let length = cell * CGFloat(side)
        context.fill(Path(CGRect(x: 0, y: 0, width: length, height: length)), with: .color(CanteiroStyle.soil))
        var lines = Path()
        for index in 1..<side {
            let at = CGFloat(index) * cell
            lines.move(to: CGPoint(x: at, y: 0))
            lines.addLine(to: CGPoint(x: at, y: length))
            lines.move(to: CGPoint(x: 0, y: at))
            lines.addLine(to: CGPoint(x: length, y: at))
        }
        context.stroke(lines, with: .color(CanteiroStyle.furrow), lineWidth: 1)

        // A casa de saída de cada cor que ainda não plantou: a flor dela, apagada, em um anel.
        let started = Set(state.planted.map(\.color))
        for color in 0..<state.colorCount where !started.contains(color) && !state.stuck.contains(color) {
            let box = CanteiroStyle.rect(state.options.table.starts[color], cell)
            let flower = CanteiroFlower.all[color]
            var layer = context
            layer.opacity = color == facts.color ? 0.8 : 0.45
            layer.fill(Path(box), with: .color(flower.fill))
            flower.drawMotif(&layer, in: box, color: color)
            context.stroke(Path(ellipseIn: box.insetBy(dx: 1, dy: 1)), with: .color(Theme.ink),
                           lineWidth: color == facts.color ? 2 : 1)
        }

        for item in state.planted {
            CanteiroStyle.drawBed(&context, item.move.cells, color: item.color, cell: cell)
        }

        // O último canteiro de cada adversário, com um pesponto por dentro.
        let table = state.options.table
        let mine = state.options.opponent.level == nil ? table.seat(of: facts.color) : state.personSeat
        for color in 0..<state.colorCount where table.seat(of: color) != mine {
            guard let last = state.planted.last(where: { $0.color == color }) else { continue }
            context.stroke(CanteiroStyle.outline(last.move.cells, cell: cell, inset: max(2, cell * 0.17)),
                           with: .color(.white.opacity(0.95)),
                           style: StrokeStyle(lineWidth: max(1, cell * 0.07), dash: [cell * 0.16, cell * 0.14]))
        }

        if showsCorners, !facts.isFirst, !state.stuck.contains(facts.color) {
            var marks = Path()
            for point in facts.corners {
                let box = CanteiroStyle.rect(point, cell).insetBy(dx: cell * 0.34, dy: cell * 0.34)
                marks.move(to: CGPoint(x: box.midX, y: box.minY))
                marks.addLine(to: CGPoint(x: box.maxX, y: box.midY))
                marks.addLine(to: CGPoint(x: box.midX, y: box.maxY))
                marks.addLine(to: CGPoint(x: box.minX, y: box.midY))
                marks.closeSubpath()
            }
            let flower = CanteiroFlower.all[facts.color]
            context.fill(marks, with: .color(flower.fill))
            context.stroke(marks, with: .color(flower.edge), lineWidth: 1)
        }

        context.stroke(Path(CGRect(x: 0, y: 0, width: length, height: length).insetBy(dx: -1, dy: -1)),
                       with: .color(CanteiroStyle.frame), lineWidth: 2)
    }

    private var cells: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<side * side, id: \.self) { index in
                let point = GridPoint(index / side, index % side)
                let box = CanteiroStyle.rect(point, cell)
                Rectangle()
                    .frame(width: cell, height: cell)
                    .offset(x: box.minX, y: box.minY)
                    .accessibilityLabel(label(point))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { act(point) }
            }
        }
    }

    private func label(_ point: GridPoint) -> String {
        var text = "Linha \(point.row + 1), coluna \(point.column + 1), "
        if let color = facts.cells[point.row * side + point.column] {
            text += CanteiroFlower.all[color].name
        } else {
            text += "terra"
            if facts.corners.contains(point) {
                text += facts.isFirst ? ", sua casa de saída" : ", quina aberta"
            }
        }
        return text
    }
}
