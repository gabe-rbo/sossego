import ShogiRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O que aparece escrito nas peças.
enum ShogiFace: String, CaseIterable {
    case both, kanji, letters

    static let key = "shogi-pecas"

    var name: String {
        switch self {
        case .both: "Ideograma e letra"
        case .kanji: "Só ideogramas"
        case .letters: "Só letras"
        }
    }
}

enum ShogiStyle {
    static let board = Color(light: 0xE9CF9C, dark: 0x8A6E42)
    static let line = Color(light: 0x5B4423, dark: 0x2C2010)
    static let tray = Color(light: 0xD9BC86, dark: 0x5F4B2C)
    static let marker = Color(light: 0x14261D, dark: 0x060C09)
    static let ink = Color(light: 0x1F1710, dark: 0x1B140D)
    static let promotedInk = Color(light: 0x8E140A, dark: 0x7C1009)
    static let edge = Color(light: 0x6B4F27, dark: 0x32240F)

    /// As do primeiro lado são mais claras: a direção e o tom dizem de quem é a peça.
    static func wood(_ color: ShogiColor) -> Color {
        color == .black ? Color(light: 0xFCEBC4, dark: 0xF0DCB2) : Color(light: 0xDBB374, dark: 0xCDA56A)
    }

    /// A peça de cinco lados, com a ponta para cima ou para baixo.
    static func outline(in rect: CGRect, pointsUp: Bool, scale: CGFloat) -> Path {
        let width = rect.width * 0.86 * scale, height = rect.height * 0.94 * scale
        let sign: CGFloat = pointsUp ? 1 : -1
        func corner(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + x * width / 2, y: rect.midY + sign * y * height / 2)
        }
        var path = Path()
        path.addLines([corner(0, -1), corner(0.74, -0.66), corner(1, 1), corner(-1, 1), corner(-0.74, -0.66)])
        path.closeSubpath()
        return path
    }

    static func draw(_ piece: ShogiPiece, _ face: ShogiFace, pointsUp: Bool, in rect: CGRect, smallest: CGFloat = 10.5, _ context: inout GraphicsContext) {
        let kind = piece.kind, side = rect.width
        let path = outline(in: rect, pointsUp: pointsUp, scale: kind.size)
        context.fill(path.offsetBy(dx: 0, dy: side * 0.03), with: .color(.black.opacity(0.28)))
        context.fill(path, with: .color(wood(piece.color)))
        context.stroke(path, with: .color(edge), style: StrokeStyle(lineWidth: max(1, side * 0.025), lineJoin: .round))
        let ink = kind.isPromoted ? promotedInk : Self.ink
        // O lado largo fica embaixo para quem é dono da peça.
        let base: CGFloat = pointsUp ? 1 : -1
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if face != .letters {
            let size = side * (face == .both ? 0.46 : 0.56) * (0.55 + 0.45 * kind.size)
            var turned = context
            turned.translateBy(x: center.x, y: center.y - base * side * (face == .both ? 0.09 : -0.05))
            if !pointsUp { turned.rotate(by: .degrees(180)) }
            turned.draw(Text(kind.kanji(piece.color)).font(.system(size: max(12, size), weight: .semibold, design: .serif)).foregroundStyle(ink), at: .zero)
        }
        if face != .kanji {
            let size = face == .both ? max(smallest, side * 0.23) : max(13, side * 0.4)
            let y = center.y + base * side * (face == .both ? 0.28 * kind.size : 0.08)
            // A letra fica sempre em pé, para ser lida dos dois lados.
            context.draw(Text(kind.short).font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(ink), at: CGPoint(x: center.x, y: y))
        }
    }
}

extension ShogiKind {
    /// As peças maiores valem mais, como nos jogos de madeira.
    var size: CGFloat {
        switch base {
        case .king: 1
        case .rook, .bishop: 0.97
        case .gold, .silver: 0.93
        case .knight, .lance: 0.89
        default: 0.85
        }
    }

    func kanji(_ color: ShogiColor) -> String {
        switch self {
        case .pawn: "歩"
        case .lance: "香"
        case .knight: "桂"
        case .silver: "銀"
        case .gold: "金"
        case .bishop: "角"
        case .rook: "飛"
        case .king: color == .black ? "玉" : "王"
        case .tokin: "と"
        case .promotedLance: "杏"
        case .promotedKnight: "圭"
        case .promotedSilver: "全"
        case .horse: "馬"
        case .dragon: "龍"
        }
    }

    /// Uma ou duas letras em português; as promovidas levam um +.
    var short: String {
        let letter = switch base {
        case .pawn: "P"
        case .lance: "L"
        case .knight: "C"
        case .silver: "Pr"
        case .gold: "O"
        case .bishop: "B"
        case .rook: "T"
        default: "R"
        }
        return isPromoted ? "+" + letter : letter
    }

    var isFeminine: Bool { [.lance, .silver, .rook].contains(base) }

    var name: String {
        let name = switch base {
        case .pawn: "peão"
        case .lance: "lança"
        case .knight: "cavalo"
        case .silver: "prata"
        case .gold: "ouro"
        case .bishop: "bispo"
        case .rook: "torre"
        default: "rei"
        }
        return isPromoted ? "\(name) \(isFeminine ? "promovida" : "promovido")" : name
    }
}

struct ShogiPieceView: View {
    let piece: ShogiPiece
    let face: ShogiFace
    let pointsUp: Bool
    /// A menor letra, em pontos. Na mão, onde a peça é desenhada menor, ela começa maior.
    var smallest: CGFloat = 10.5

    var body: some View {
        Canvas { context, size in
            ShogiStyle.draw(piece, face, pointsUp: pointsUp, in: CGRect(origin: .zero, size: size), smallest: smallest, &context)
        }
        .accessibilityHidden(true)
    }
}

struct ShogiArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ShogiStyle.board))
            let cell = size.height / 2.3, x = size.width / 2 - cell / 2, y = size.height / 2 - cell / 2
            var lines = Path()
            for step in -6...6 {
                lines.move(to: CGPoint(x: x + CGFloat(step) * cell, y: 0))
                lines.addLine(to: CGPoint(x: x + CGFloat(step) * cell, y: size.height))
                lines.move(to: CGPoint(x: 0, y: y + CGFloat(step) * cell))
                lines.addLine(to: CGPoint(x: size.width, y: y + CGFloat(step) * cell))
            }
            context.stroke(lines, with: .color(ShogiStyle.line), lineWidth: 1.5)
            let pieces: [(Int, Int, ShogiPiece)] = [
                (0, 0, ShogiPiece(.king, .black)), (-1, 0, ShogiPiece(.gold, .black)), (1, 0, ShogiPiece(.dragon, .white)),
                (0, -1, ShogiPiece(.silver, .white)), (1, 1, ShogiPiece(.pawn, .black)), (-1, -1, ShogiPiece(.horse, .black)),
            ]
            for (column, row, piece) in pieces {
                let rect = CGRect(x: x + CGFloat(column) * cell, y: y + CGFloat(row) * cell, width: cell, height: cell)
                ShogiStyle.draw(piece, .kanji, pointsUp: piece.color == .black, in: rect.insetBy(dx: cell * 0.04, dy: cell * 0.04), &context)
            }
        }
    }
}
