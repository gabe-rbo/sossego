import SuiteCore
import SuiteUI
import SwiftUI
import TrilhaRules

enum TrilhaStyle {
    static let board = Color(light: 0xE8D9BC, dark: 0x43392D)
    static let edge = Color(light: 0xB89E72, dark: 0x5E5140)
    static let line = Color(light: 0x6E5836, dark: 0xB49F7B)
    static let white = Color(light: 0xFBF8F0, dark: 0xEDE8DC)
    static let whiteEdge = Color(light: 0x9C9078, dark: 0x9A927F)
    static let black = Color(light: 0x34302F, dark: 0x171514)
    static let blackEdge = Color(light: 0x0F0E0D, dark: 0x8A8178)
    static let mark = Color(light: 0xD5622F, dark: 0xF08A55)
    static let mill = Color(light: 0xE9A53A, dark: 0xD9962E)

    /// As brancas têm um anel, então a cor nunca é a única pista.
    static func draw(_ context: inout GraphicsContext, _ color: TrilhaColor, in rect: CGRect) {
        let side = rect.width, isWhite = color == .white
        let disc = Path(ellipseIn: rect.insetBy(dx: side * 0.06, dy: side * 0.06))
        context.fill(disc.offsetBy(dx: 0, dy: side * 0.04), with: .color(.black.opacity(0.28)))
        context.fill(disc, with: .color(isWhite ? white : black))
        context.stroke(disc, with: .color(isWhite ? whiteEdge : blackEdge), lineWidth: max(1, side * 0.045))
        if isWhite {
            context.stroke(Path(ellipseIn: rect.insetBy(dx: side * 0.27, dy: side * 0.27)), with: .color(whiteEdge),
                           lineWidth: max(1, side * 0.05))
        }
    }

    /// Os três quadrados e as linhas que os ligam.
    static func drawLines(_ context: inout GraphicsContext, cell: CGFloat, origin: CGPoint = .zero, hasDiagonals: Bool) {
        func center(_ index: Int) -> CGPoint {
            let grid = TrilhaPoint(index).grid
            return CGPoint(x: origin.x + (CGFloat(grid.column) + 0.5) * cell, y: origin.y + (CGFloat(grid.row) + 0.5) * cell)
        }
        var lines = Path()
        for ring in 0..<3 { lines.addLines((0..<8).map { center(ring * 8 + $0) }); lines.closeSubpath() }
        for spoke in 0..<8 where hasDiagonals || spoke % 2 == 1 { lines.addLines([center(spoke), center(16 + spoke)]) }
        context.stroke(lines, with: .color(line), style: StrokeStyle(lineWidth: max(1.5, cell * 0.05), lineJoin: .round))
        var dots = Path()
        for index in 0..<24 {
            let point = center(index), radius = cell * 0.11
            dots.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
        }
        context.fill(dots, with: .color(line))
    }
}

struct TrilhaPieceView: View {
    let color: TrilhaColor

    var body: some View {
        Canvas { context, size in TrilhaStyle.draw(&context, color, in: CGRect(origin: .zero, size: size)) }
    }
}

struct TrilhaArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(TrilhaStyle.board))
            let cell = size.height / 5.2
            let origin = CGPoint(x: size.width / 2 - 3.5 * cell, y: size.height / 2 - 3.5 * cell - 0.6 * cell)
            TrilhaStyle.drawLines(&context, cell: cell, origin: origin, hasDiagonals: false)
            let pieces: [(Int, TrilhaColor)] = [
                (13, .white), (12, .white), (14, .white), (20, .black), (19, .black), (15, .black), (5, .white), (23, .white),
                (3, .black),
            ]
            for (index, color) in pieces {
                let grid = TrilhaPoint(index).grid
                TrilhaStyle.draw(&context, color, in: CGRect(
                    x: origin.x + CGFloat(grid.column) * cell, y: origin.y + CGFloat(grid.row) * cell, width: cell,
                    height: cell).insetBy(dx: cell * 0.06, dy: cell * 0.06))
            }
        }
    }
}
