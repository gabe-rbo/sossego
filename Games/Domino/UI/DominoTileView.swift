import SuiteUI
import SwiftUI

enum DominoStyle {
    /// Marfim nos dois modos: a peça é sempre clara.
    static let face = Color(light: 0xFDFBF4, dark: 0xE9E5D8)
    static let edge = Color(light: 0x6F685A, dark: 0x0E1210)
    static let pip = Color(light: 0x22252A, dark: 0x1B1D21)
    static let back = Color(light: 0x2F5D78, dark: 0x3D6F8C)
    static let backEdge = Color(light: 0xE6EEF2, dark: 0xB9CBD6)
    static let cursor = Color(light: 0xC2620A, dark: 0xF08C1E)

    static func shape(_ short: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: max(2, short * 0.16), style: .continuous)
    }
}

/// Uma peça aberta. `first` fica em cima (ou à esquerda), `second` embaixo (ou à direita).
struct DominoTileView: View {
    let first: Int
    let second: Int
    let isVertical: Bool
    /// O lado curto, em pontos.
    let short: CGFloat

    var body: some View {
        Canvas { context, size in
            let shape = DominoStyle.shape(short).path(in: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5))
            context.fill(shape, with: .color(DominoStyle.face))
            context.stroke(shape, with: .color(DominoStyle.edge), lineWidth: max(0.8, short * 0.035))

            var divider = Path()
            let inset = short * 0.14
            if isVertical {
                divider.move(to: CGPoint(x: inset, y: size.height / 2))
                divider.addLine(to: CGPoint(x: size.width - inset, y: size.height / 2))
            } else {
                divider.move(to: CGPoint(x: size.width / 2, y: inset))
                divider.addLine(to: CGPoint(x: size.width / 2, y: size.height - inset))
            }
            context.stroke(divider, with: .color(DominoStyle.edge), lineWidth: max(0.8, short * 0.045))

            let side = min(size.width, size.height)
            for (half, number) in [first, second].enumerated() {
                let origin = CGPoint(x: isVertical ? 0 : CGFloat(half) * side, y: isVertical ? CGFloat(half) * side : 0)
                for pip in Self.pips[number] {
                    // Deitada, a peça é a de pé girada: as colunas do 6 viram linhas.
                    let (x, y) = isVertical ? (pip.0, pip.1) : (pip.1, 2 - pip.0)
                    let center = CGPoint(x: origin.x + side * (0.25 + 0.25 * CGFloat(x)),
                                         y: origin.y + side * (0.25 + 0.25 * CGFloat(y)))
                    let radius = side * 0.095
                    context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                        width: 2 * radius, height: 2 * radius)),
                                 with: .color(DominoStyle.pip))
                }
            }
        }
        .frame(width: isVertical ? short : 2 * short, height: isVertical ? 2 * short : short)
    }

    /// Posições em uma grade de 3 por 3, (coluna, linha).
    private static let pips: [[(Int, Int)]] = [
        [],
        [(1, 1)],
        [(0, 0), (2, 2)],
        [(0, 0), (1, 1), (2, 2)],
        [(0, 0), (2, 0), (0, 2), (2, 2)],
        [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2)],
        [(0, 0), (2, 0), (0, 1), (2, 1), (0, 2), (2, 2)],
    ]
}

/// O verso: nada nele distingue uma peça da outra.
struct DominoBackView: View {
    let isVertical: Bool
    let short: CGFloat

    var body: some View {
        DominoStyle.shape(short)
            .fill(DominoStyle.back)
            .overlay {
                DominoStyle.shape(short * 0.7)
                    .inset(by: max(1.5, short * 0.14))
                    .stroke(DominoStyle.backEdge.opacity(0.6), lineWidth: max(0.8, short * 0.05))
            }
            .overlay { DominoStyle.shape(short).strokeBorder(.black.opacity(0.35), lineWidth: 0.8) }
            .frame(width: isVertical ? short : 2 * short, height: isVertical ? 2 * short : short)
    }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
