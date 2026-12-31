import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

/// Cores e desenho das peças e das bandeirinhas. Tudo é visto de cima.
enum VeredasStyle {
    static let backdrop = Color(light: 0xDCE3D3, dark: 0x181D18)
    static let meadow = Color(light: 0xC5D88F, dark: 0x5E7443)
    static let forest = Color(light: 0x5E9159, dark: 0x2C4B33)
    static let forestEdge = Color(light: 0x3F6E42, dark: 0x1C3224)
    static let crown = Color(light: 0x3E7A48, dark: 0x3F6E48)
    static let crownLight = Color(light: 0x6DA562, dark: 0x5B8E5C)
    static let ipe = Color(light: 0xF4C120, dark: 0xF2C230)
    static let ipeLight = Color(light: 0xFFE476, dark: 0xFFE68A)
    static let trail = Color(light: 0xF3E3BC, dark: 0xD9C294)
    static let trailEdge = Color(light: 0xA9885A, dark: 0x3A2F20)
    static let wood = Color(light: 0x9A5B34, dark: 0xA9683E)
    static let stone = Color(light: 0xE9E4D8, dark: 0xB9B3A5)
    static let water = Color(light: 0x74B9DA, dark: 0x3F7C9C)
    static let waterEdge = Color(light: 0x4383A6, dark: 0x1F4357)
    static let waterLight = Color(light: 0xB4DDEE, dark: 0x6BA6C2)
    static let soil = Color(light: 0xB58A5C, dark: 0x5A4530)
    static let petals = [
        Color(light: 0xE0527E, dark: 0xD9608A), Color(light: 0xFFFFFF, dark: 0xE9E6F2), Color(light: 0xF08A34, dark: 0xE08B45),
    ]
    static let line = Color(light: 0x7F9A5A, dark: 0x2E3B25)

    struct Banner {
        let color: Color
        let mark: Color
    }

    /// Cinco cores, cada uma com uma marca diferente.
    static let banners = [
        Banner(color: Color(light: 0xD33A2C, dark: 0xE2503F), mark: .white),
        Banner(color: Color(light: 0x2459B5, dark: 0x3F7BE0), mark: .white),
        Banner(color: Color(light: 0xFFFDF6, dark: 0xFFFDF6), mark: Color(light: 0x23262B, dark: 0x23262B)),
        Banner(color: Color(light: 0x7B3AA5, dark: 0xA15CCB), mark: .white),
        Banner(color: Color(light: 0x23262B, dark: 0x101215), mark: Color(light: 0xFFD54A, dark: 0xFFD54A)),
    ]

    // MARK: Peça

    static func drawTile(
        _ context: GraphicsContext, _ kind: Int, rotation: Int, in frame: CGRect, showsTrees: Bool = true
    ) {
        let art = TileArt.all[kind], side = frame.width
        var context = context
        context.translateBy(x: frame.midX, y: frame.midY)
        context.rotate(by: .degrees(Double(rotation) * 90))
        context.scaleBy(x: side, y: side)
        context.translateBy(x: -0.5, y: -0.5)
        let square = Path(CGRect(x: 0, y: 0, width: 1, height: 1))
        context.fill(square, with: .color(meadow))
        context.clip(to: square)

        if let river = art.river {
            stroke(context, river, waterEdge, TileArt.riverWidth * 1.22)
            if let pond = art.pond { context.fill(circle(pond.center, pond.radius * 1.1), with: .color(waterEdge)) }
            stroke(context, river, water, TileArt.riverWidth)
            stroke(context, river, waterLight.opacity(0.5), TileArt.riverWidth * 0.36)
            if let pond = art.pond { drawPond(context, pond.center, pond.radius) }
        }
        for (index, trail) in art.trails.enumerated() {
            if art.bridge == index { drawBridge(context, trail) }
            stroke(context, trail, trailEdge, TileArt.trailWidth * 1.4)
            stroke(context, trail, self.trail, TileArt.trailWidth)
        }
        for forest in art.forests {
            context.fill(forest, with: .color(self.forest))
            context.stroke(forest, with: .color(forestEdge), lineWidth: 0.022)
        }
        if showsTrees { art.trees.forEach { drawTree(context, $0) } } else {
            art.trees.filter(\.isIpe).forEach { drawTree(context, $0) }
        }
        if art.hasCrossing { drawCrossing(context) }
        art.ranches.forEach { drawRanch(context, at: $0) }
        if art.hasLookout { drawLookout(context) }
        if let garden = art.garden { drawGarden(context, garden.center, garden.radius) }
        context.stroke(square, with: .color(line.opacity(0.7)), lineWidth: max(0.008, 0.6 / side))
    }

    private static func stroke(_ context: GraphicsContext, _ path: Path, _ color: Color, _ width: CGFloat) {
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private static func drawTree(_ context: GraphicsContext, _ tree: TileArt.Tree) {
        let radius = tree.radius
        context.fill(circle(CGPoint(x: tree.center.x + radius * 0.18, y: tree.center.y + radius * 0.22), radius),
                     with: .color(forestEdge.opacity(0.7)))
        context.fill(circle(tree.center, radius), with: .color(tree.isIpe ? ipe : crown))
        context.fill(circle(CGPoint(x: tree.center.x - radius * 0.25, y: tree.center.y - radius * 0.25), radius * 0.5),
                     with: .color(tree.isIpe ? ipeLight : crownLight))
    }

    /// Tábuas embaixo da trilha que passa por cima.
    private static func drawBridge(_ context: GraphicsContext, _ trail: Path) {
        let width = TileArt.trailWidth
        context.fill(Path(CGRect(x: 0.36, y: 0.5 - width * 1.25, width: 0.28, height: width * 2.5)), with: .color(wood))
        for x in stride(from: 0.385, to: 0.64, by: 0.045) {
            context.fill(Path(CGRect(x: x, y: 0.5 - width * 1.25, width: 0.01, height: width * 2.5)),
                         with: .color(trailEdge))
        }
    }

    /// Água parada: a nascente, pequena, ou a lagoa.
    private static func drawPond(_ context: GraphicsContext, _ center: CGPoint, _ radius: CGFloat) {
        context.fill(circle(center, radius), with: .color(water))
        context.stroke(circle(center, radius * 0.6), with: .color(waterLight), lineWidth: 0.014)
        context.fill(circle(center, radius * 0.22), with: .color(waterLight))
    }

    /// Um canteiro redondo de flores.
    private static func drawGarden(_ context: GraphicsContext, _ center: CGPoint, _ radius: CGFloat) {
        context.fill(circle(center, radius), with: .color(stone))
        context.fill(circle(center, radius * 0.86), with: .color(soil))
        for step in 0..<7 {
            let angle = Double(step) * .pi / 3, distance = step == 6 ? 0 : radius * 0.55
            let flower = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
            context.fill(circle(flower, radius * 0.27), with: .color(crownLight))
            context.fill(circle(flower, radius * 0.19), with: .color(petals[step % 3]))
            context.fill(circle(flower, radius * 0.07), with: .color(ipe))
        }
    }

    /// Um cruzeiro no largo onde as trilhas acabam.
    private static func drawCrossing(_ context: GraphicsContext) {
        let center = CGPoint(x: 0.5, y: 0.5)
        context.fill(circle(center, 0.115), with: .color(trailEdge))
        context.fill(circle(center, 0.09), with: .color(stone))
        context.fill(Path(CGRect(x: 0.485, y: 0.44, width: 0.03, height: 0.12)), with: .color(wood))
        context.fill(Path(CGRect(x: 0.455, y: 0.47, width: 0.09, height: 0.03)), with: .color(wood))
    }

    private static func drawRanch(_ context: GraphicsContext, at center: CGPoint) {
        let roof = CGRect(x: center.x - 0.12, y: center.y - 0.09, width: 0.24, height: 0.18)
        context.fill(Path(roof.offsetBy(dx: 0.015, dy: 0.02)), with: .color(trailEdge.opacity(0.6)))
        context.fill(Path(roof), with: .color(wood))
        context.fill(Path(CGRect(x: roof.minX, y: center.y, width: roof.width, height: roof.height / 2)),
                     with: .color(trailEdge.opacity(0.35)))
        context.stroke(Path(roof), with: .color(trailEdge), lineWidth: 0.012)
    }

    /// Um morro com uma torre de madeira no alto.
    private static func drawLookout(_ context: GraphicsContext) {
        let center = CGPoint(x: 0.5, y: 0.5), radius = TileArt.lookoutRadius
        for (scale, color) in [(1.0, trailEdge), (0.93, stone), (0.7, trailEdge.opacity(0.5)), (0.64, stone)] {
            context.fill(circle(center, radius * scale), with: .color(color))
        }
        var tower = Path()
        tower.addLines((0..<8).map { step in
            let angle = Double(step) * .pi / 4 + .pi / 8
            return CGPoint(x: center.x + cos(angle) * radius * 0.5, y: center.y + sin(angle) * radius * 0.5)
        })
        tower.closeSubpath()
        context.fill(tower, with: .color(wood))
        for step in 0..<4 {
            let angle = Double(step) * .pi / 4 + .pi / 8
            var rib = Path()
            rib.move(to: CGPoint(x: center.x - cos(angle) * radius * 0.5, y: center.y - sin(angle) * radius * 0.5))
            rib.addLine(to: CGPoint(x: center.x + cos(angle) * radius * 0.5, y: center.y + sin(angle) * radius * 0.5))
            context.stroke(rib, with: .color(trailEdge), lineWidth: 0.01)
        }
    }

    static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Bandeirinha

    /// Uma bandeirinha de festa: retângulo com um bico cortado embaixo.
    static func bannerPath(in frame: CGRect) -> Path {
        var path = Path()
        path.addLines([
            CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY),
            CGPoint(x: frame.maxX, y: frame.maxY), CGPoint(x: frame.midX, y: frame.maxY - frame.height * 0.3),
            CGPoint(x: frame.minX, y: frame.maxY),
        ])
        path.closeSubpath()
        return path
    }

    static func drawBanner(_ context: GraphicsContext, player: Int, center: CGPoint, height: CGFloat) {
        let frame = CGRect(x: center.x - height * 0.39, y: center.y - height / 2, width: height * 0.78, height: height)
        let banner = banners[player]
        context.fill(bannerPath(in: frame.offsetBy(dx: height * 0.05, dy: height * 0.07)), with: .color(.black.opacity(0.35)))
        context.fill(bannerPath(in: frame), with: .color(banner.color))
        context.stroke(bannerPath(in: frame), with: .color(player == 2 ? banner.mark : .white), lineWidth: max(1, height * 0.06))
        let mark = CGRect(x: center.x - height * 0.17, y: center.y - height * 0.33, width: height * 0.34, height: height * 0.34)
        context.fill(markPath(player, in: mark), with: .color(banner.mark))
    }

    // MARK: Beija-flor

    /// Um beija-flor de lado, com o bico para a direita, em um quadrado de lado 1.
    private static let bird = Path { path in
        path.move(to: CGPoint(x: 1, y: 0.2))
        path.addLine(to: CGPoint(x: 0.76, y: 0.33))
        path.addCurve(to: CGPoint(x: 0.12, y: 0.96), control1: CGPoint(x: 0.76, y: 0.66), control2: CGPoint(x: 0.46, y: 0.74))
        path.addLine(to: CGPoint(x: 0.3, y: 0.62))
        path.addCurve(to: CGPoint(x: 0.14, y: 0.02), control1: CGPoint(x: 0.12, y: 0.46), control2: CGPoint(x: 0.08, y: 0.2))
        path.addCurve(to: CGPoint(x: 0.55, y: 0.33), control1: CGPoint(x: 0.34, y: 0.06), control2: CGPoint(x: 0.48, y: 0.16))
        path.addCurve(to: CGPoint(x: 0.76, y: 0.24), control1: CGPoint(x: 0.56, y: 0.2), control2: CGPoint(x: 0.7, y: 0.17))
        path.closeSubpath()
    }

    /// O beija-flor de um jogador: um disco da cor dele, para não parecer uma bandeirinha, com a mesma marca.
    static func drawBird(_ context: GraphicsContext, player: Int, center: CGPoint, height: CGFloat) {
        let banner = banners[player], radius = height / 2
        context.fill(circle(CGPoint(x: center.x + height * 0.05, y: center.y + height * 0.07), radius), with: .color(.black.opacity(0.35)))
        context.fill(circle(center, radius), with: .color(banner.color))
        context.stroke(circle(center, radius * 0.95), with: .color(player == 2 ? banner.mark : .white), lineWidth: max(1, height * 0.06))
        let side = height * 0.66
        let place = CGAffineTransform(translationX: center.x - side * 0.52, y: center.y - side * 0.52).scaledBy(x: side, y: side)
        context.fill(bird.applying(place), with: .color(banner.mark))
        let mark = CGRect(x: center.x + height * 0.12, y: center.y + height * 0.12, width: height * 0.2, height: height * 0.2)
        context.fill(markPath(player, in: mark), with: .color(banner.mark))
    }

    /// Disco, triângulo, quadrado, losango e cruz.
    private static func markPath(_ player: Int, in frame: CGRect) -> Path {
        var path = Path()
        switch player {
        case 0: path.addEllipse(in: frame)
        case 1:
            path.addLines([CGPoint(x: frame.midX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.maxY),
                           CGPoint(x: frame.minX, y: frame.maxY)])
        case 2: path.addRect(frame.insetBy(dx: frame.width * 0.08, dy: frame.width * 0.08))
        case 3:
            path.addLines([CGPoint(x: frame.midX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.midY),
                           CGPoint(x: frame.midX, y: frame.maxY), CGPoint(x: frame.minX, y: frame.midY)])
        default:
            path.addRect(frame.insetBy(dx: frame.width * 0.34, dy: 0))
            path.addRect(frame.insetBy(dx: 0, dy: frame.width * 0.34))
        }
        return path
    }
}

/// O beija-flor de alguém, solto.
struct BirdIcon: View {
    let player: Int

    var body: some View {
        Canvas { context, size in
            VeredasStyle.drawBird(context, player: player, center: CGPoint(x: size.width / 2, y: size.height / 2),
                                  height: size.height * 0.92)
        }
        .accessibilityHidden(true)
    }
}

/// Uma bandeirinha solta, para a lista de jogadores.
struct BannerIcon: View {
    let player: Int

    var body: some View {
        Canvas { context, size in
            VeredasStyle.drawBanner(context, player: player, center: CGPoint(x: size.width / 2, y: size.height / 2),
                                    height: size.height * 0.86)
        }
        .accessibilityHidden(true)
    }
}
