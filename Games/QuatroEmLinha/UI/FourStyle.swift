import QuatroEmLinhaRules
import SuiteCore
import SuiteUI
import SwiftUI

enum FourStyle {
    static let rack = Color(light: 0xE6D3B3, dark: 0x57493B)
    static let rackEdge = Color(light: 0xB99E74, dark: 0x3A3027)
    /// O fundo visto pelos furos.
    static let hole = Color(light: 0x9A8A73, dark: 0x231E19)
    static let label = Color(light: 0x6B5636, dark: 0xCDB996)
    static let green = Color(light: 0x2C8C6C, dark: 0x35A17D)
    static let greenEdge = Color(light: 0x1B6049, dark: 0x1D6A50)
    static let orange = Color(light: 0xE98A3C, dark: 0xEE9549)
    static let orangeEdge = Color(light: 0xAF5A17, dark: 0xA9591A)
    static let mark = Color(light: 0xFFFDF5, dark: 0xFFF9EA)

    static func fill(_ color: FourColor) -> Color { color == .green ? green : orange }

    /// As verdes têm um anel e as laranjas um ponto, então a cor nunca é a única pista.
    static func draw(_ context: inout GraphicsContext, _ color: FourColor, in rect: CGRect) {
        let side = rect.width
        let edge = color == .green ? greenEdge : orangeEdge
        let disc = Path(ellipseIn: rect.insetBy(dx: side * 0.05, dy: side * 0.05))
        context.fill(disc, with: .color(fill(color)))
        context.stroke(disc, with: .color(edge), lineWidth: max(1, side * 0.04))
        if color == .green {
            context.stroke(Path(ellipseIn: rect.insetBy(dx: side * 0.27, dy: side * 0.27)), with: .color(edge),
                           lineWidth: max(1, side * 0.06))
        } else {
            context.fill(Path(ellipseIn: rect.insetBy(dx: side * 0.38, dy: side * 0.38)), with: .color(edge))
        }
    }

    /// A frente do quadro: uma placa com um furo por casa.
    static func drawRack(_ context: inout GraphicsContext, size: GridSize, cell: CGFloat, rect: CGRect, origin: CGPoint) {
        var plate = Path(roundedRect: rect, cornerRadius: cell * 0.18)
        var rims = Path()
        for point in size.points {
            let hole = CGRect(x: origin.x + CGFloat(point.column) * cell, y: origin.y + CGFloat(point.row) * cell,
                              width: cell, height: cell).insetBy(dx: cell * 0.1, dy: cell * 0.1)
            plate.addEllipse(in: hole)
            rims.addEllipse(in: hole)
        }
        context.fill(plate, with: .color(rack), style: FillStyle(eoFill: true))
        context.stroke(rims, with: .color(rackEdge), lineWidth: max(1, cell * 0.03))
        context.stroke(Path(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), cornerRadius: cell * 0.18),
                       with: .color(rackEdge), lineWidth: 1.5)
    }
}

struct FourPieceView: View {
    let color: FourColor

    var body: some View {
        Canvas { context, size in FourStyle.draw(&context, color, in: CGRect(origin: .zero, size: size)) }
    }
}

struct QuatroEmLinhaArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(FourStyle.hole))
            let cell = size.height / 3.3
            let columns = Int((size.width / cell).rounded(.up)) + 2
            let origin = CGPoint(x: size.width / 2 - CGFloat(columns) * cell / 2, y: size.height - 3.15 * cell - cell)
            let middle = columns / 2
            let pieces: [(Int, Int, FourColor)] = [
                (3, middle - 2, .green), (2, middle - 1, .green), (3, middle - 1, .orange), (1, middle, .green),
                (2, middle, .orange), (3, middle, .orange), (3, middle + 1, .green), (2, middle + 1, .orange),
                (3, middle + 2, .orange), (3, middle - 3, .orange),
            ]
            for (row, column, color) in pieces {
                FourStyle.draw(&context, color, in: CGRect(
                    x: origin.x + CGFloat(column) * cell, y: origin.y + CGFloat(row) * cell, width: cell, height: cell))
            }
            FourStyle.drawRack(
                &context, size: GridSize(rows: 4, columns: columns), cell: cell,
                rect: CGRect(x: origin.x, y: origin.y, width: CGFloat(columns) * cell, height: 5 * cell), origin: origin)
        }
    }
}
