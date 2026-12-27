import ChessRules
import SuiteUI
import SwiftUI

/// Cores do tabuleiro e das peças.
enum ChessStyle {
    static let lightSquare = Color(light: 0xEDE8DA, dark: 0x8C948B)
    static let darkSquare = Color(light: 0x93A897, dark: 0x55675D)
    /// Marca dos destinos possíveis e das coordenadas.
    static let marker = Color(light: 0x14261D, dark: 0x060C09)
    static let markerOpacity = 0.42

    static func fill(_ color: ChessColor) -> Color {
        color == .white ? Color(light: 0xFCFAF4, dark: 0xECE9E1) : Color(light: 0x33373D, dark: 0x25282D)
    }

    static func outline(_ color: ChessColor) -> Color {
        color == .white ? Color(light: 0x2C3035, dark: 0x1C1F22) : Color(light: 0x15171A, dark: 0x0C0D0F)
    }

    static func detail(_ color: ChessColor) -> Color {
        color == .white ? outline(.white) : Color(light: 0xE6E2D8, dark: 0xC9C6BD)
    }
}

/// Silhuetas originais, desenhadas num quadrado de 100 por 100.
struct ChessPieceArt {
    /// Contorno único, já com as partes unidas.
    let body: Path
    /// Traços internos.
    let lines: Path
    /// Detalhes cheios, como o olho do cavalo.
    let marks: Path

    static func of(_ kind: ChessPiece.Kind) -> ChessPieceArt { all[Int(kind.rawValue)] }

    /// Na ordem de `ChessPiece.Kind`.
    private static let all = [pawn, knight, bishop, rook, queen, king]

    private init(_ parts: [Path], lines: Path = Path(), marks: Path = Path()) {
        body = parts.dropFirst().reduce(parts[0]) { $0.union($1) }
        self.lines = lines
        self.marks = marks
    }

    private static var pawn: ChessPieceArt {
        ChessPieceArt([
            circle(50, 33, 14),
            slab(36, 44, 28, 8),
            Path { p in
                p.move(to: point(42, 50))
                p.addCurve(to: point(30, 82), control1: point(42, 66), control2: point(36, 74))
                p.addLine(to: point(70, 82))
                p.addCurve(to: point(58, 50), control1: point(64, 74), control2: point(58, 66))
                p.closeSubpath()
            },
            slab(24, 79, 52, 13),
        ])
    }

    private static var knight: ChessPieceArt {
        ChessPieceArt(
            [
                Path { p in
                    p.move(to: point(30, 83))
                    // Peito e pescoço até a garganta.
                    p.addCurve(to: point(51, 52), control1: point(30, 69), control2: point(47, 65))
                    // Ganacha e queixo.
                    p.addCurve(to: point(36, 60), control1: point(47, 59), control2: point(41, 58))
                    p.addCurve(to: point(25, 70), control1: point(32, 63), control2: point(31, 70))
                    // Focinho largo.
                    p.addCurve(to: point(13, 63), control1: point(19, 71), control2: point(14, 68))
                    p.addCurve(to: point(17, 51), control1: point(11, 58), control2: point(13, 54))
                    // Chanfro até a testa.
                    p.addCurve(to: point(37, 24), control1: point(25, 45), control2: point(31, 34))
                    // Orelhas.
                    p.addCurve(to: point(43, 8), control1: point(36, 18), control2: point(39, 11))
                    p.addCurve(to: point(49, 20), control1: point(47, 11), control2: point(49, 15))
                    p.addCurve(to: point(59, 11), control1: point(51, 16), control2: point(54, 12))
                    p.addCurve(to: point(60, 24), control1: point(62, 15), control2: point(62, 20))
                    // Crina em três mechas.
                    p.addCurve(to: point(75, 39), control1: point(67, 26), control2: point(73, 32))
                    p.addLine(to: point(71, 41))
                    p.addCurve(to: point(81, 56), control1: point(77, 44), control2: point(80, 49))
                    p.addLine(to: point(76, 57))
                    p.addCurve(to: point(80, 72), control1: point(80, 61), control2: point(81, 66))
                    p.addLine(to: point(75, 72))
                    p.addCurve(to: point(74, 83), control1: point(76, 76), control2: point(75, 80))
                    p.closeSubpath()
                },
                slab(22, 80, 58, 12),
            ],
            lines: Path { p in
                p.move(to: point(58, 29))
                p.addCurve(to: point(67, 73), control1: point(69, 39), control2: point(72, 58))
                p.move(to: point(17, 63))
                p.addQuadCurve(to: point(24, 63), control: point(20.5, 64))
                p.move(to: point(31, 81))
                p.addLine(to: point(72, 81))
            },
            marks: {
                var marks = circle(39, 34, 3.6)
                marks.addPath(circle(19.5, 55.5, 2.4))
                return marks
            }())
    }

    private static var bishop: ChessPieceArt {
        ChessPieceArt(
            [
                circle(50, 14, 6),
                Path { p in
                    p.move(to: point(50, 18))
                    p.addCurve(to: point(31, 50), control1: point(40, 25), control2: point(31, 37))
                    p.addCurve(to: point(41, 66), control1: point(31, 59), control2: point(36, 63))
                    p.addLine(to: point(59, 66))
                    p.addCurve(to: point(69, 50), control1: point(64, 63), control2: point(69, 59))
                    p.addCurve(to: point(50, 18), control1: point(69, 37), control2: point(60, 25))
                    p.closeSubpath()
                },
                slab(35, 63, 30, 9),
                skirt(top: 70, width: 22),
                slab(22, 80, 56, 12),
            ],
            lines: Path { p in
                p.move(to: point(58, 31))
                p.addLine(to: point(45, 48))
                p.move(to: point(38, 67.5))
                p.addLine(to: point(62, 67.5))
            })
    }

    private static var rook: ChessPieceArt {
        ChessPieceArt(
            [
                Path { p in
                    p.addLines([
                        point(26, 19), point(37, 19), point(37, 27), point(44.5, 27), point(44.5, 19),
                        point(55.5, 19), point(55.5, 27), point(63, 27), point(63, 19), point(74, 19),
                        point(74, 35), point(65, 43), point(67, 71), point(73, 77), point(73, 83),
                        point(27, 83), point(27, 77), point(33, 71), point(35, 43), point(26, 35),
                    ])
                    p.closeSubpath()
                },
                slab(21, 80, 58, 12),
            ],
            lines: Path { p in
                p.move(to: point(35, 42))
                p.addLine(to: point(65, 42))
                p.move(to: point(33, 72))
                p.addLine(to: point(67, 72))
            })
    }

    private static var queen: ChessPieceArt {
        ChessPieceArt(
            [
                Path { p in
                    p.addLines([
                        point(31, 66), point(17, 30), point(34, 48), point(33, 22), point(44, 46),
                        point(50, 17), point(56, 46), point(67, 22), point(66, 48), point(83, 30),
                        point(69, 66),
                    ])
                    p.closeSubpath()
                },
                circle(17, 29, 5.5), circle(33, 21, 5.5), circle(50, 15, 5.5), circle(67, 21, 5.5), circle(83, 29, 5.5),
                slab(29, 63, 42, 10),
                skirt(top: 71, width: 38),
                slab(21, 80, 58, 12),
            ],
            lines: Path { p in
                p.move(to: point(33, 64))
                p.addQuadCurve(to: point(67, 64), control: point(50, 59))
                p.move(to: point(32, 74))
                p.addLine(to: point(68, 74))
            })
    }

    private static var king: ChessPieceArt {
        ChessPieceArt(
            [
                slab(45.5, 6, 9, 28, radius: 2),
                slab(37, 12, 26, 9, radius: 2),
                Path { p in
                    p.move(to: point(50, 30))
                    p.addCurve(to: point(80, 45), control1: point(61, 26), control2: point(80, 30))
                    p.addCurve(to: point(67, 69), control1: point(80, 55), control2: point(70, 60))
                    p.addLine(to: point(33, 69))
                    p.addCurve(to: point(20, 45), control1: point(30, 60), control2: point(20, 55))
                    p.addCurve(to: point(50, 30), control1: point(20, 30), control2: point(39, 26))
                    p.closeSubpath()
                },
                slab(30, 65, 40, 9),
                skirt(top: 72, width: 36),
                slab(21, 80, 58, 12),
            ],
            lines: Path { p in
                p.move(to: point(50, 35))
                p.addLine(to: point(50, 62))
                p.move(to: point(34, 65.5))
                p.addQuadCurve(to: point(66, 65.5), control: point(50, 60))
                p.move(to: point(32, 74.5))
                p.addLine(to: point(68, 74.5))
            })
    }

    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }

    private static func slab(
        _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat = 4
    ) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
    }

    /// Saia que se abre até a base.
    private static func skirt(top: CGFloat, width: CGFloat) -> Path {
        Path { p in
            p.addLines([
                point(50 - width / 2, top), point(50 + width / 2, top),
                point(50 + width / 2 + 5, 83), point(50 - width / 2 - 5, 83),
            ])
            p.closeSubpath()
        }
    }
}

extension GraphicsContext {
    func draw(_ piece: ChessPiece, in rect: CGRect) {
        var context = self
        let side = min(rect.width, rect.height)
        context.translateBy(x: rect.midX - side / 2, y: rect.midY - side / 2)
        context.scaleBy(x: side / 100, y: side / 100)
        let art = ChessPieceArt.of(piece.kind)
        context.fill(art.body, with: .color(ChessStyle.fill(piece.color)))
        context.stroke(art.body, with: .color(ChessStyle.outline(piece.color)),
                       style: StrokeStyle(lineWidth: 4, lineJoin: .round))
        let detail = GraphicsContext.Shading.color(ChessStyle.detail(piece.color))
        context.stroke(art.lines, with: detail, style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
        context.fill(art.marks, with: detail)
    }
}

struct ChessPieceView: View {
    let piece: ChessPiece

    init(_ piece: ChessPiece) { self.piece = piece }

    var body: some View {
        Canvas { context, size in context.draw(piece, in: CGRect(origin: .zero, size: size)) }
            .accessibilityHidden(true)
    }
}
