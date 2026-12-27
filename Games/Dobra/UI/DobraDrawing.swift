import SuiteUI
import SwiftUI

/// Peças de papel: cada dobra ganha uma cor mais funda e uma orelha no canto. Tudo opaco.
enum DobraPalette {
    private static let paper: [(light: UInt32, dark: UInt32)] = [
        (0xBFE0D9, 0x2F4A46), (0x9DD1CA, 0x2F5D58), (0x7CC2C0, 0x2B6E6B), (0x6FB7C0, 0x2A7585),
        (0x5A9CC4, 0x2F6C9C), (0x5B7EC0, 0x3A5AA3), (0x6D62B4, 0x55489C), (0x8A52A6, 0x71398C),
        (0xA8488A, 0x8C2F6E), (0xBE4A66, 0x9E3050), (0xC9653F, 0xA34A26), (0xC98A22, 0xA36C0B),
    ]

    static func fill(_ exponent: Int) -> Color {
        let color = paper[min(exponent, paper.count) - 1]
        return Color(light: color.light, dark: color.dark)
    }

    /// Tinta escura nos papéis claros, clara nos escuros.
    static func ink(_ exponent: Int) -> Color {
        Color(light: exponent <= 4 ? 0x14302E : 0xFFFFFF, dark: 0xF1F4F4)
    }
}

struct DobraTileView: View {
    let exponent: Int
    let size: CGFloat

    var body: some View {
        Canvas { context, _ in
            let rect = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * 0.05, dy: size * 0.05)
            let radius = size * 0.12, fold = rect.width * 0.24
            var sheet = Path()
            sheet.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
            sheet.addLine(to: CGPoint(x: rect.maxX - fold, y: rect.minY))
            sheet.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + fold))
            sheet.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                         tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
            sheet.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                         tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
            sheet.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY),
                         tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: radius)
            sheet.closeSubpath()
            context.fill(sheet, with: .color(DobraPalette.fill(exponent)))

            var ear = Path()
            ear.move(to: CGPoint(x: rect.maxX - fold, y: rect.minY))
            ear.addLine(to: CGPoint(x: rect.maxX - fold, y: rect.minY + fold * 0.8))
            ear.addQuadCurve(to: CGPoint(x: rect.maxX - fold * 0.8, y: rect.minY + fold),
                             control: CGPoint(x: rect.maxX - fold, y: rect.minY + fold))
            ear.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + fold))
            ear.closeSubpath()
            context.fill(ear, with: .color(.white.opacity(0.38)))

            let text = "\(1 << exponent)"
            let font = size * (text.count <= 2 ? 0.42 : text.count == 3 ? 0.34 : text.count == 4 ? 0.27 : 0.22)
            context.draw(
                Text(verbatim: text).font(.system(size: font, weight: .bold, design: .rounded))
                    .foregroundStyle(DobraPalette.ink(exponent)),
                at: CGPoint(x: rect.midX, y: rect.midY + size * 0.02))
        }
    }
}

/// A mesa atrás das peças, com os lugares vazios.
struct DobraGround: View {
    let side: Int
    let cell: CGFloat

    var body: some View {
        Canvas { context, _ in
            let length = cell * CGFloat(side)
            context.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: length, height: length), cornerRadius: cell * 0.18),
                         with: .color(Theme.line.opacity(0.55)))
            for i in 0..<side * side {
                let rect = CGRect(x: CGFloat(i % side) * cell, y: CGFloat(i / side) * cell, width: cell, height: cell)
                    .insetBy(dx: cell * 0.05, dy: cell * 0.05)
                context.fill(Path(roundedRect: rect, cornerRadius: cell * 0.12), with: .color(Theme.cell.opacity(0.6)))
            }
        }
        .frame(width: cell * CGFloat(side), height: cell * CGFloat(side))
    }
}

struct DobraArtwork: View {
    private static let pieces: [(row: Int, column: Int, exponent: Int)] = [
        (0, 0, 1), (1, 0, 2), (2, 0, 4), (2, 1, 6), (2, 2, 9), (1, 1, 3), (0, 2, 1),
    ]

    var body: some View {
        GeometryReader { proxy in
            let cell = (min(proxy.size.width, proxy.size.height) * 0.86 / 3).rounded(.down)
            ZStack(alignment: .topLeading) {
                DobraGround(side: 3, cell: cell)
                ForEach(Self.pieces.indices, id: \.self) { i in
                    DobraTileView(exponent: Self.pieces[i].exponent, size: cell)
                        .frame(width: cell, height: cell)
                        .offset(x: CGFloat(Self.pieces[i].column) * cell, y: CGFloat(Self.pieces[i].row) * cell)
                }
            }
            .frame(width: cell * 3, height: cell * 3, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
