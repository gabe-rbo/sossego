import AppKit
import AzulejariaRules
import SwiftUI

/// Desenha azulejos e potes. O azulejo ocupa o quadrado inteiro; a segunda camada é menor e vai por cima.
enum TileArt {
    static func draw(_ tile: Tile, in rect: CGRect, _ context: GraphicsContext) {
        guard !tile.isPot else { return drawPot(tile.potGlaze, in: rect, context) }
        for layer in 0..<tile.layerCount {
            let side = rect.width * (layer == 0 ? 1 : 0.66)
            let frame = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
            // Contorno escuro embaixo de tudo, para separar da esteira e da camada de baixo.
            for index in 0..<4 {
                guard tile.quarter(index, layer: layer) != nil else { continue }
                context.fill(shape(index, frame).strokedPath(.init(lineWidth: side * 0.09, lineJoin: .round)), with: .color(.black.opacity(0.55)))
            }
            for index in 0..<4 {
                guard let quarter = tile.quarter(index, layer: layer) else { continue }
                context.fill(shape(index, frame), with: .color(Palette.glaze(quarter.glaze)))
                var corner = context
                // Todo relevo é desenhado para o quarto de baixo à direita e girado para o lugar.
                corner.translateBy(x: frame.midX, y: frame.midY)
                corner.rotate(by: .degrees(Double(index) * 90 - 90))
                relief(quarter.motif, side: side / 2, color: Palette.relief(quarter.glaze), corner)
            }
        }
    }

    /// Um quarto do quadrado, com o canto de fora arredondado.
    private static func shape(_ index: Int, _ rect: CGRect) -> Path {
        let half = rect.width / 2
        let origin = CGPoint(x: index < 2 ? rect.midX : rect.minX, y: index == 0 || index == 3 ? rect.minY : rect.midY)
        let radius = rect.width * 0.12
        let radii = RectangleCornerRadii(
            topLeading: index == 3 ? radius : 0, bottomLeading: index == 2 ? radius : 0,
            bottomTrailing: index == 1 ? radius : 0, topTrailing: index == 0 ? radius : 0)
        return Path(roundedRect: CGRect(origin: origin, size: CGSize(width: half, height: half)), cornerRadii: radii)
    }

    /// O relevo no quadrado de (0, 0), o centro do azulejo, a (side, side).
    private static func relief(_ motif: Int, side: CGFloat, color: Color, _ context: GraphicsContext) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * side, y: y * side) }
        var path = Path()
        switch motif {
        case 1: // Pétala do centro ao canto.
            path.move(to: at(0.08, 0.08))
            path.addQuadCurve(to: at(0.86, 0.86), control: at(0.86, 0.1))
            path.addQuadCurve(to: at(0.08, 0.08), control: at(0.1, 0.86))
            context.fill(path, with: .color(color))
        case 2: // Dois arcos em volta do centro.
            for radius in [0.42, 0.78] as [CGFloat] {
                var arc = Path()
                arc.addArc(center: .zero, radius: radius * side, startAngle: .degrees(4), endAngle: .degrees(86), clockwise: false)
                context.stroke(arc, with: .color(color), lineWidth: side * 0.17)
            }
        case 3: // Triângulo no canto de fora.
            path.addLines([at(0.9, 0.14), at(0.9, 0.9), at(0.14, 0.9)])
            path.closeSubpath()
            context.fill(path, with: .color(color))
        default: // Estrela de quatro pontas no meio.
            let middle: CGFloat = 0.48
            path.addLines((0..<8).map { step in
                let angle = CGFloat(step) * .pi / 4, reach: CGFloat = step % 2 == 0 ? 0.4 : 0.15
                return at(middle + cos(angle) * reach, middle + sin(angle) * reach)
            })
            path.closeSubpath()
            context.fill(path, with: .color(color))
        }
    }

    /// Um pote visto de cima.
    private static func drawPot(_ glaze: Int, in rect: CGRect, _ context: GraphicsContext) {
        let rim = rect.insetBy(dx: rect.width * 0.06, dy: rect.width * 0.06)
        context.fill(Path(ellipseIn: rim.insetBy(dx: -rect.width * 0.05, dy: -rect.width * 0.05)), with: .color(.black.opacity(0.55)))
        context.fill(Path(ellipseIn: rim), with: .color(Palette.hex(0xF4EFE6)))
        context.fill(Path(ellipseIn: rim.insetBy(dx: rect.width * 0.13, dy: rect.width * 0.13)), with: .color(Palette.glaze(glaze)))
        context.fill(
            Path(ellipseIn: CGRect(x: rect.midX - rect.width * 0.2, y: rect.midY - rect.width * 0.22, width: rect.width * 0.17, height: rect.width * 0.12)),
            with: .color(.white.opacity(0.55)))
    }
}

/// Cada peça diferente é desenhada uma vez por tamanho e depois só copiada.
@MainActor
final class TileSprites {
    private var images: [Tile: Image] = [:]
    private var pixels = 0

    func image(_ tile: Tile, side: CGFloat, scale: CGFloat) -> Image? {
        let pixels = max(4, Int((side * scale).rounded()))
        if pixels != self.pixels || images.count > 400 { (self.pixels, images) = (pixels, [:]) }
        if let image = images[tile] { return image }
        // Uma folga em volta para o contorno.
        let size = CGFloat(pixels), inset = size * Self.margin / (1 + 2 * Self.margin)
        let renderer = ImageRenderer(content: Canvas { context, _ in
            TileArt.draw(tile, in: CGRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset), context)
        }.frame(width: size, height: size))
        renderer.scale = 1
        guard let made = renderer.cgImage else { return nil }
        let image = Image(decorative: made, scale: 1)
        images[tile] = image
        return image
    }

    /// Folga em volta da peça, como fração do lado dela.
    static let margin: CGFloat = 0.06
}

/// Um azulejo parado, para o painel e a capa.
struct TileView: View, Equatable {
    let tile: Tile

    var body: some View {
        Canvas { context, size in
            TileArt.draw(tile, in: CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.05, dy: size.height * 0.05), context)
        }
        .accessibilityHidden(true)
    }
}
