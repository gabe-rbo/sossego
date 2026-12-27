import ReversiRules
import SuiteCore
import SuiteUI
import SwiftUI

enum ReversiStyle {
    static let board = Color(light: 0x5F9C78, dark: 0x2E5A46)
    static let boardLine = Color(light: 0x3F7557, dark: 0x1C3B2D)
    static let lastSquare = Color(light: 0xD8E58A, dark: 0x8F9A45)
    static let blackDisc = Color(light: 0x23262A, dark: 0x101214)
    static let blackEdge = Color(light: 0x565C63, dark: 0x656C74)
    static let whiteDisc = Color(light: 0xFAF8F2, dark: 0xE9E6DD)
    static let whiteEdge = Color(light: 0xB9B5A8, dark: 0x9C988C)
    /// Marca da última peça posta. Aparece bem nas duas cores.
    static let lastMark = Color(light: 0xE0603F, dark: 0xF07A55)
    /// Destinos e coordenadas sobre o verde.
    static let onBoard = Color.white

    /// As brancas têm um anel, então a cor nunca é a única pista.
    static func draw(_ context: inout GraphicsContext, _ color: ReversiColor, in rect: CGRect) {
        let isWhite = color == .white
        let side = rect.width
        let disc = Path(ellipseIn: rect.insetBy(dx: side * 0.09, dy: side * 0.09))
        context.fill(disc.offsetBy(dx: 0, dy: side * 0.035), with: .color(.black.opacity(0.3)))
        context.fill(disc, with: .color(isWhite ? whiteDisc : blackDisc))
        context.stroke(disc, with: .color(isWhite ? whiteEdge : blackEdge), lineWidth: max(1, side * 0.035))
        if isWhite {
            context.stroke(Path(ellipseIn: rect.insetBy(dx: side * 0.24, dy: side * 0.24)), with: .color(whiteEdge),
                           lineWidth: max(1, side * 0.045))
        }
    }
}

struct ReversiDiscView: View {
    let color: ReversiColor

    var body: some View {
        Canvas { context, size in ReversiStyle.draw(&context, color, in: CGRect(origin: .zero, size: size)) }
    }
}

/// Peça que vira em torno do eixo vertical: 0 graus mostra a preta e 180 a branca.
struct ReversiFlippingDisc: View, Animatable {
    nonisolated var angle: Double

    init(color: ReversiColor) { angle = color == .white ? 180 : 0 }

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let turn = abs(cos(angle * .pi / 180))
        ReversiDiscView(color: angle < 90 ? .black : .white)
            .scaleEffect(x: max(0.06, turn), y: 1 + 0.08 * (1 - turn))
    }
}

struct ReversiArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ReversiStyle.board))
            let cell = size.height / 3.4
            // Casas contadas a partir do cruzamento no centro do cartão.
            func rect(_ row: Int, _ column: Int) -> CGRect {
                CGRect(x: size.width / 2 + CGFloat(column) * cell, y: size.height / 2 + CGFloat(row) * cell,
                       width: cell, height: cell)
            }
            let reach = Int((size.width / cell).rounded(.up))
            var lines = Path()
            for row in -2...2 {
                for column in -reach...reach { lines.addRect(rect(row, column)) }
            }
            context.stroke(lines, with: .color(ReversiStyle.boardLine), lineWidth: 1.5)
            let discs: [(Int, Int, ReversiColor)] = [
                (-1, -1, .white), (-1, 0, .black), (0, -1, .black), (0, 0, .white),
                (0, 1, .black), (-1, -2, .black),
            ]
            for (row, column, color) in discs {
                ReversiStyle.draw(&context, color, in: rect(row, column))
            }
        }
    }
}
