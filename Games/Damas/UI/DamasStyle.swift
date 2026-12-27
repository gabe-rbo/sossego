import DamasRules
import SuiteUI
import SwiftUI

enum DamasStyle {
    static let lightSquare = Color(light: 0xF1E4CC, dark: 0xB9A88A)
    static let darkSquare = Color(light: 0x8C6A4F, dark: 0x5B4535)
    static let whitePiece = Color(light: 0xFBF7EE, dark: 0xF1ECE0)
    static let whiteEdge = Color(light: 0xC9BDA6, dark: 0xB9AC93)
    static let blackPiece = Color(light: 0x33302F, dark: 0x2A2726)
    static let blackEdge = Color(light: 0x6B6462, dark: 0x7A7270)
    /// Marcas sobre casas escuras.
    static let marker = Color(light: 0xF6E7A9, dark: 0xF0DD96)

    /// Pedra ou dama. A dama tem uma coroa, e as pretas um anel a mais, então a cor nunca é a única pista.
    static func draw(_ context: inout GraphicsContext, _ piece: DamasPosition.Piece, in rect: CGRect) {
        let isWhite = piece.color == .white
        let (fill, edge) = isWhite ? (whitePiece, whiteEdge) : (blackPiece, blackEdge)
        let side = rect.width
        let disc = Path(ellipseIn: rect.insetBy(dx: side * 0.08, dy: side * 0.08))
        context.fill(disc.offsetBy(dx: 0, dy: side * 0.045), with: .color(.black.opacity(0.35)))
        context.fill(disc, with: .color(fill))
        context.stroke(disc, with: .color(edge), lineWidth: max(1, side * 0.045))
        if piece.isKing {
            let crown = context.resolve(Text(Image(systemName: "crown.fill"))
                .font(.system(size: side * 0.36)).foregroundStyle(isWhite ? Color(light: 0xB27A1E, dark: 0xA06C16) : marker))
            context.draw(crown, at: CGPoint(x: rect.midX, y: rect.midY))
        } else {
            let ring = rect.insetBy(dx: side * 0.24, dy: side * 0.24)
            context.stroke(Path(ellipseIn: ring), with: .color(edge), lineWidth: max(1, side * 0.035))
            if !isWhite {
                context.stroke(Path(ellipseIn: ring.insetBy(dx: side * 0.1, dy: side * 0.1)), with: .color(edge),
                               lineWidth: max(1, side * 0.035))
            }
        }
    }
}

struct DamasPieceView: View, Equatable {
    let piece: DamasPosition.Piece

    nonisolated static func == (a: Self, b: Self) -> Bool { a.piece == b.piece }

    var body: some View {
        Canvas { context, size in DamasStyle.draw(&context, piece, in: CGRect(origin: .zero, size: size)) }
    }
}

struct DamasArtwork: View {
    /// Casas contadas a partir do centro do cartão.
    private static let pieces: [(row: Int, column: Int, piece: DamasPosition.Piece)] = [
        (0, 0, .init(color: .black, isKing: false)), (1, -1, .init(color: .white, isKing: false)),
        (-1, 1, .init(color: .white, isKing: true)), (-1, -1, .init(color: .black, isKing: false)),
        (1, 1, .init(color: .white, isKing: false)),
    ]

    var body: some View {
        Canvas { context, size in
            let cell = size.height / 3.3
            func rect(_ row: Int, _ column: Int) -> CGRect {
                CGRect(x: size.width / 2 + (CGFloat(column) - 0.5) * cell,
                       y: size.height / 2 + (CGFloat(row) - 0.5) * cell, width: cell, height: cell)
            }
            let reach = Int((size.width / cell).rounded(.up))
            for row in -2...2 {
                for column in -reach...reach {
                    let color = (row + column) % 2 == 0 ? DamasStyle.darkSquare : DamasStyle.lightSquare
                    context.fill(Path(rect(row, column)), with: .color(color))
                }
            }
            for item in Self.pieces { DamasStyle.draw(&context, item.piece, in: rect(item.row, item.column)) }
        }
    }
}
