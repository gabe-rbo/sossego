import StainedGlassRules
import SuiteUI
import SwiftUI

/// Um caco de vidro: cor e desenho próprios, para não depender só da cor.
struct StainedGlassPane: View, Equatable {
    let color: Int
    let special: Pane.Special
    let size: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.color == b.color && a.special == b.special && a.size == b.size
    }

    static let glass: [Color] = [
        Color(light: 0xC4453F, dark: 0xD9605A),
        Color(light: 0xD98E1F, dark: 0xE8A63C),
        Color(light: 0x3E8E55, dark: 0x58AD70),
        Color(light: 0x2F6FB5, dark: 0x5590D6),
        Color(light: 0x7A55AC, dark: 0x9C79CE),
        Color(light: 0x2C9A9C, dark: 0x4DBCBE),
        Color(light: 0x8A6A4F, dark: 0xAC8A6C),
    ]
    static let names = ["vermelho", "âmbar", "verde", "azul", "violeta", "água", "terra"]

    static func name(of pane: Pane) -> String {
        let color = pane.color >= 0 ? names[pane.color % names.count] : ""
        return switch pane.special {
        case .plain: color
        case .row: "\(color), faixa de fileira"
        case .column: "\(color), faixa de coluna"
        case .burst: "\(color), estouro"
        case .rose: "rosácea"
        }
    }

    /// O desenho gravado no vidro, um por cor.
    static func motif(_ color: Int, in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = rect.width / 2
        func polygon(_ corners: Int, turn: Double = 0, inner: Double? = nil) -> Path {
            var path = Path()
            let count = inner == nil ? corners : corners * 2
            for index in 0..<count {
                let angle = (Double(index) / Double(count) + turn) * 2 * .pi - .pi / 2
                let reach = radius * (inner != nil && index % 2 == 1 ? inner! : 1)
                let point = CGPoint(x: center.x + reach * cos(angle), y: center.y + reach * sin(angle))
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
            path.closeSubpath()
            return path
        }
        return switch color % 7 {
        case 0: Path(ellipseIn: rect)
        case 1: polygon(3)
        case 2: polygon(4, turn: 0.125)
        case 3: polygon(4)
        case 4: polygon(6)
        case 5: polygon(5, inner: 0.45)
        default: polygon(4, inner: 0.38)
        }
    }

    var body: some View {
        Canvas { context, _ in draw(&context) }
            .frame(width: size, height: size)
            .id(colorScheme)
    }

    private func draw(_ context: inout GraphicsContext) {
        let pane = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * 0.05, dy: size * 0.05)
        let shape = Path(roundedRect: pane, cornerRadius: size * 0.16)
        let figure = pane.insetBy(dx: pane.width * 0.22, dy: pane.height * 0.22)
        if special == .rose {
            // Pétalas de todas as cores.
            context.fill(shape, with: .color(Theme.block))
            let center = CGPoint(x: pane.midX, y: pane.midY)
            for index in 0..<7 {
                let angle = Double(index) / 7 * 2 * .pi
                let petal = CGRect(x: center.x + cos(angle) * size * 0.25 - size * 0.12,
                                   y: center.y + sin(angle) * size * 0.25 - size * 0.12,
                                   width: size * 0.24, height: size * 0.24)
                context.fill(Path(ellipseIn: petal), with: .color(Self.glass[index]))
            }
            context.fill(Path(ellipseIn: CGRect(x: center.x - size * 0.1, y: center.y - size * 0.1,
                                                width: size * 0.2, height: size * 0.2)),
                         with: .color(Theme.onBlock))
            return
        }
        context.fill(shape, with: .color(Self.glass[color % Self.glass.count]))
        // Um reflexo no canto de cima.
        var gleam = Path()
        gleam.move(to: CGPoint(x: pane.minX + size * 0.1, y: pane.minY + size * 0.34))
        gleam.addQuadCurve(to: CGPoint(x: pane.minX + size * 0.34, y: pane.minY + size * 0.1),
                           control: CGPoint(x: pane.minX + size * 0.1, y: pane.minY + size * 0.1))
        context.stroke(gleam, with: .color(.white.opacity(0.55)),
                       style: StrokeStyle(lineWidth: size * 0.05, lineCap: .round))
        let motif = Self.motif(color, in: figure)
        context.fill(motif, with: .color(.white.opacity(0.82)))
        context.stroke(motif, with: .color(.black.opacity(0.3)), lineWidth: max(1, size * 0.025))
        var marks = Path()
        switch special {
        case .row, .column:
            for offset in [-0.3, 0.3] {
                if special == .row {
                    let y = pane.midY + size * offset
                    marks.move(to: CGPoint(x: pane.minX + size * 0.08, y: y))
                    marks.addLine(to: CGPoint(x: pane.maxX - size * 0.08, y: y))
                } else {
                    let x = pane.midX + size * offset
                    marks.move(to: CGPoint(x: x, y: pane.minY + size * 0.08))
                    marks.addLine(to: CGPoint(x: x, y: pane.maxY - size * 0.08))
                }
            }
        case .burst:
            marks.addEllipse(in: pane.insetBy(dx: size * 0.09, dy: size * 0.09))
        case .plain, .rose:
            break
        }
        context.stroke(marks, with: .color(.white), style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round))
    }
}
