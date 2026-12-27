import BlastRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Os quatro tatus: nome, cor e a marca no casco, para não depender só da cor.
struct TatuStyle {
    enum Mark { case stripe, dots, chevron, ring }

    let name: String
    let color: Color
    let mark: Mark

    static let all = [
        TatuStyle(name: "Anil", color: Color(light: 0x3563C9, dark: 0x6C95EE), mark: .stripe),
        TatuStyle(name: "Urucum", color: Color(light: 0xC2472D, dark: 0xEC7357), mark: .dots),
        TatuStyle(name: "Mostarda", color: Color(light: 0xB98600, dark: 0xE9B936), mark: .chevron),
        TatuStyle(name: "Jenipapo", color: Color(light: 0x6A4C93, dark: 0xA98AD6), mark: .ring),
    ]

    /// "Você" para a única pessoa; com duas, e para o computador, o nome do tatu.
    static func name(_ seat: Int, people: Int) -> String {
        seat == 0 && people == 1 ? "Você" : all[seat].name
    }
}

enum BlastPalette {
    static let ground = Color(light: 0xE6D3B1, dark: 0x3B3126)
    static let groundAlternate = Color(light: 0xDFCBA6, dark: 0x41362A)
    static let rock = Color(light: 0x8B8F98, dark: 0x70747E)
    static let rockLight = Color(light: 0xACB0B8, dark: 0x8F939D)
    static let crate = Color(light: 0xB77B3F, dark: 0x9A6635)
    static let crateDark = Color(light: 0x7E4F24, dark: 0x5F3C1D)
    static let water = Color(light: 0x5C9BC4, dark: 0x2F6488)
    static let foam = Color(light: 0xDCEFF8, dark: 0x8FC3DE)
    static let flame = Color(light: 0xE8621D, dark: 0xF07A30)
    static let flameCore = Color(light: 0xFFD85A, dark: 0xFFE27A)
    static let clay = Color(light: 0x3A2A24, dark: 0x191210)
    static let claySheen = Color(light: 0x7C5B4C, dark: 0x6E5146)
    static let tag = Color(light: 0xFBF6EA, dark: 0xEFE6D2)
    static let tagInk = Color(light: 0x33291B, dark: 0x2A2115)
    static let outline = Color(light: 0x2B2119, dark: 0x0E0B08)
}

extension BlastItem {
    var symbol: String {
        switch self {
        case .powder: "flame.fill"
        case .satchel: "bag.fill"
        case .sandals: "shoe.fill"
        case .kick: "arrowshape.right.fill"
        case .shell: "shield.fill"
        case .claw: "pawprint.fill"
        }
    }
}

/// As cores de tatus e potes já resolvidas. Uma cor que muda com a aparência custa caro a cada preenchimento, e um
/// quadro tem dezenas deles.
struct BlastInks {
    let outline, soft, tag, sheen, clay, spark: GraphicsContext.Shading
    let coats: [GraphicsContext.Shading]

    init(_ context: GraphicsContext) {
        outline = context.resolve(.color(BlastPalette.outline))
        soft = context.resolve(.color(BlastPalette.outline.opacity(0.55)))
        tag = context.resolve(.color(BlastPalette.tag))
        sheen = context.resolve(.color(BlastPalette.claySheen))
        clay = context.resolve(.color(BlastPalette.clay))
        spark = context.resolve(.color(BlastPalette.flameCore))
        coats = TatuStyle.all.map { context.resolve(.color($0.color)) }
    }
}

struct BlastDrawing {
    /// O lado de uma casa, em pontos.
    let unit: CGFloat

    var size: CGSize {
        CGSize(width: unit * CGFloat(BlastRules.size.columns), height: unit * CGFloat(BlastRules.size.rows))
    }

    func rect(_ cell: Int) -> CGRect {
        CGRect(x: CGFloat(cell % BlastRules.size.columns) * unit, y: CGFloat(cell / BlastRules.size.columns) * unit,
               width: unit, height: unit)
    }

    func point(x: Int, y: Int) -> CGPoint {
        CGPoint(x: CGFloat(x) / CGFloat(BlastRules.unit) * unit, y: CGFloat(y) / CGFloat(BlastRules.unit) * unit)
    }

    // MARK: Chão

    func drawGround(_ rocks: [Bool], _ context: inout GraphicsContext) {
        let ground = context.resolve(.color(BlastPalette.ground))
        let alternate = context.resolve(.color(BlastPalette.groundAlternate))
        let rock = context.resolve(.color(BlastPalette.rock))
        let light = context.resolve(.color(BlastPalette.rockLight))
        let outline = context.resolve(.color(BlastPalette.outline.opacity(0.45)))
        for cell in rocks.indices {
            let square = rect(cell)
            let checker = (cell / BlastRules.size.columns + cell % BlastRules.size.columns).isMultiple(of: 2)
            context.fill(Path(square), with: checker ? ground : alternate)
            guard rocks[cell] else { continue }
            let body = square.insetBy(dx: unit * 0.04, dy: unit * 0.04)
            let stone = Path(roundedRect: body, cornerRadius: unit * 0.24)
            context.fill(stone, with: rock)
            var facet = Path()
            facet.move(to: CGPoint(x: body.minX + unit * 0.14, y: body.minY + unit * 0.42))
            facet.addLine(to: CGPoint(x: body.minX + unit * 0.3, y: body.minY + unit * 0.14))
            facet.addLine(to: CGPoint(x: body.maxX - unit * 0.22, y: body.minY + unit * 0.18))
            facet.addLine(to: CGPoint(x: body.midX, y: body.midY))
            facet.closeSubpath()
            context.fill(facet, with: light)
            context.stroke(stone, with: outline, lineWidth: max(1, unit * 0.04))
        }
    }

    // MARK: Caixotes, reforços e água

    func drawBlocks(_ tiles: [BlastTile], _ items: [BlastItem?], _ context: inout GraphicsContext) {
        let wood = context.resolve(.color(BlastPalette.crate))
        let dark = context.resolve(.color(BlastPalette.crateDark))
        let water = context.resolve(.color(BlastPalette.water))
        let foam = context.resolve(.color(BlastPalette.foam.opacity(0.8)))
        for cell in tiles.indices {
            let square = rect(cell)
            switch tiles[cell] {
            case .crate:
                let body = square.insetBy(dx: unit * 0.07, dy: unit * 0.07)
                context.fill(Path(roundedRect: body, cornerRadius: unit * 0.08), with: wood)
                var planks = Path(body.insetBy(dx: unit * 0.1, dy: unit * 0.1))
                planks.move(to: CGPoint(x: body.minX + unit * 0.1, y: body.maxY - unit * 0.1))
                planks.addLine(to: CGPoint(x: body.maxX - unit * 0.1, y: body.minY + unit * 0.1))
                context.stroke(planks, with: dark, lineWidth: max(1, unit * 0.07))
                context.stroke(Path(roundedRect: body, cornerRadius: unit * 0.08), with: dark,
                               lineWidth: max(1, unit * 0.05))
            case .water:
                context.fill(Path(square), with: water)
                var wave = Path()
                for row in [0.34, 0.68] {
                    let y = square.minY + unit * row
                    wave.move(to: CGPoint(x: square.minX + unit * 0.18, y: y))
                    wave.addQuadCurve(to: CGPoint(x: square.midX, y: y),
                                      control: CGPoint(x: square.minX + unit * 0.34, y: y - unit * 0.14))
                    wave.addQuadCurve(to: CGPoint(x: square.maxX - unit * 0.18, y: y),
                                      control: CGPoint(x: square.maxX - unit * 0.34, y: y + unit * 0.14))
                }
                context.stroke(wave, with: foam, lineWidth: max(1, unit * 0.05))
            case .floor, .rock:
                break
            }
        }
        for (cell, item) in items.enumerated() {
            if let item { drawItem(item, in: rect(cell), &context) }
        }
    }

    func drawItem(_ item: BlastItem, in square: CGRect, _ context: inout GraphicsContext) {
        let body = square.insetBy(dx: square.width * 0.12, dy: square.width * 0.12)
        let tag = Path(roundedRect: body, cornerRadius: square.width * 0.2)
        context.fill(tag, with: .color(BlastPalette.tag))
        context.stroke(tag, with: .color(BlastPalette.tagInk), lineWidth: max(1, square.width * 0.05))
        var symbol = context.resolve(Image(systemName: item.symbol))
        symbol.shading = .color(BlastPalette.tagInk)
        let side = body.width * 0.66
        let scale = side / max(symbol.size.width, symbol.size.height)
        context.draw(symbol, in: CGRect(
            x: body.midX - symbol.size.width * scale / 2, y: body.midY - symbol.size.height * scale / 2,
            width: symbol.size.width * scale, height: symbol.size.height * scale))
    }

    // MARK: O que se move

    func drawMoving(_ state: BlastState, _ context: inout GraphicsContext) {
        drawWarnings(state, &context)
        drawFlames(state, &context)
        let inks = BlastInks(context)
        for bomb in state.bombs { drawBomb(bomb, inks, &context) }
        // Quem está mais abaixo cobre quem está acima.
        for seat in state.tatus.indices.sorted(by: { state.tatus[$0].y < state.tatus[$1].y }) {
            let tatu = state.tatus[seat]
            if tatu.isAlive {
                drawTatu(seat, tatu, isPerson: state.isPerson(seat), inks, &context)
            } else if tatu.fallen < 45 {
                var fading = context
                fading.opacity = 1 - Double(tatu.fallen) / 45
                drawTatu(seat, tatu, isPerson: false, inks, &fading)
            }
        }
    }

    /// As casas que vão alagar em seguida piscam devagar, com gotas.
    private func drawWarnings(_ state: BlastState, _ context: inout GraphicsContext) {
        guard state.phase == .playing || state.phase == .ending else { return }
        let first = state.options.seconds * 60
        guard state.clock >= first - BlastRules.warningTicks else { return }
        let wet = context.resolve(.color(BlastPalette.water.opacity(state.clock / 20 % 2 == 0 ? 0.55 : 0.3)))
        for cell in state.tiles.indices where state.tiles[cell] != .water {
            let left = BlastRules.floodTick(of: cell, options: state.options) - state.clock
            guard left > 0, left <= BlastRules.warningTicks else { continue }
            let square = rect(cell)
            context.fill(Path(square), with: wet)
            var drop = Path()
            drop.move(to: CGPoint(x: square.midX, y: square.minY + unit * 0.2))
            drop.addQuadCurve(to: CGPoint(x: square.midX, y: square.maxY - unit * 0.2),
                              control: CGPoint(x: square.midX + unit * 0.4, y: square.maxY - unit * 0.22))
            drop.addQuadCurve(to: CGPoint(x: square.midX, y: square.minY + unit * 0.2),
                              control: CGPoint(x: square.midX - unit * 0.4, y: square.maxY - unit * 0.22))
            context.stroke(drop, with: .color(BlastPalette.foam), lineWidth: max(1, unit * 0.05))
        }
    }

    private func drawFlames(_ state: BlastState, _ context: inout GraphicsContext) {
        let flame = context.resolve(.color(BlastPalette.flame))
        let core = context.resolve(.color(BlastPalette.flameCore))
        for (cell, left) in state.flames.enumerated() where left > 0 {
            let strength = 0.55 + 0.45 * Double(left) / Double(BlastRules.flameTicks)
            let square = rect(cell)
            context.fill(star(CGPoint(x: square.midX, y: square.midY), outer: unit * 0.62 * strength,
                              inner: unit * 0.44 * strength, points: 8, turn: Double(cell)), with: flame)
            context.fill(star(CGPoint(x: square.midX, y: square.midY), outer: unit * 0.34 * strength,
                              inner: unit * 0.22 * strength, points: 6, turn: Double(left) / 6), with: core)
        }
    }

    private func star(_ center: CGPoint, outer: CGFloat, inner: CGFloat, points: Int, turn: Double) -> Path {
        var path = Path()
        for index in 0..<points * 2 {
            let angle = turn + Double(index) * .pi / Double(points)
            let radius = index.isMultiple(of: 2) ? outer : inner
            let next = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            index == 0 ? path.move(to: next) : path.addLine(to: next)
        }
        path.closeSubpath()
        return path
    }

    /// Um pote de barro com pavio. O pavio encurta, e perto do fim o pote incha e desincha.
    private func drawBomb(_ bomb: BlastBomb, _ inks: BlastInks, _ context: inout GraphicsContext) {
        let center = point(x: bomb.x, y: bomb.y)
        let left = min(1, Double(bomb.timer) / Double(BlastRules.fuse))
        let swell = bomb.timer < 45 && bomb.timer / 6 % 2 == 0 ? 1.12 : 1.0
        let radius = unit * 0.3 * swell
        let pot = CGRect(x: center.x - radius, y: center.y - radius + unit * 0.08, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: pot), with: inks.clay)
        context.fill(Path(ellipseIn: CGRect(x: pot.minX + radius * 0.3, y: pot.minY + radius * 0.3,
                                            width: radius * 0.5, height: radius * 0.4)),
                     with: inks.sheen)
        let neck = CGRect(x: center.x - radius * 0.35, y: pot.minY - radius * 0.2,
                          width: radius * 0.7, height: radius * 0.35)
        context.fill(Path(roundedRect: neck, cornerRadius: radius * 0.1), with: inks.sheen)
        var fuse = Path()
        let start = CGPoint(x: center.x, y: neck.minY)
        let end = CGPoint(x: center.x + unit * 0.3 * left + unit * 0.05, y: neck.minY - unit * 0.18 * left - unit * 0.03)
        fuse.move(to: start)
        fuse.addQuadCurve(to: end, control: CGPoint(x: start.x, y: end.y - unit * 0.06))
        context.stroke(fuse, with: inks.tag, lineWidth: max(1, unit * 0.05))
        context.fill(star(end, outer: unit * 0.13, inner: unit * 0.05, points: 5, turn: Double(bomb.timer) / 7),
                     with: inks.spark)
    }

    func drawTatu(
        _ seat: Int, _ tatu: BlastTatu, isPerson: Bool, _ inks: BlastInks, _ context: inout GraphicsContext
    ) {
        let style = TatuStyle.all[seat]
        let center = point(x: tatu.x, y: tatu.y)
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        if tatu.invulnerable > 0, tatu.invulnerable / 8 % 2 == 0 { layer.opacity *= 0.45 }
        var body = layer
        // O desenho é feito olhando para baixo e girado para a direção.
        switch tatu.facing {
        case .down: break
        case .up: body.rotate(by: .degrees(180))
        case .left: body.rotate(by: .degrees(90))
        case .right: body.rotate(by: .degrees(-90))
        }
        let u = unit
        let outline = inks.outline, coat = inks.coats[seat]
        let line = max(1, u * 0.045)
        // Rabo, patas e cabeça primeiro; o casco cobre o começo deles.
        var tail = Path()
        tail.move(to: CGPoint(x: -u * 0.08, y: -u * 0.3))
        tail.addLine(to: CGPoint(x: 0, y: -u * 0.5))
        tail.addLine(to: CGPoint(x: u * 0.08, y: -u * 0.3))
        tail.closeSubpath()
        body.fill(tail, with: coat)
        body.stroke(tail, with: outline, lineWidth: line)
        for x in [-0.34, 0.2] {
            for y in [-0.24, 0.1] {
                let paw = Path(ellipseIn: CGRect(x: u * x, y: u * y, width: u * 0.14, height: u * 0.16))
                body.fill(paw, with: inks.sheen)
            }
        }
        for side in [-1.0, 1.0] {
            let ear = Path(ellipseIn: CGRect(x: u * (0.09 * side - 0.06), y: u * 0.2, width: u * 0.12, height: u * 0.18))
            var turned = body
            turned.translateBy(x: u * 0.07 * side, y: 0)
            turned.fill(ear, with: coat)
            turned.stroke(ear, with: outline, lineWidth: line)
        }
        var head = Path()
        head.move(to: CGPoint(x: -u * 0.16, y: u * 0.2))
        head.addQuadCurve(to: CGPoint(x: 0, y: u * 0.48), control: CGPoint(x: -u * 0.1, y: u * 0.42))
        head.addQuadCurve(to: CGPoint(x: u * 0.16, y: u * 0.2), control: CGPoint(x: u * 0.1, y: u * 0.42))
        head.closeSubpath()
        body.fill(head, with: inks.tag)
        body.stroke(head, with: outline, lineWidth: line)
        for x in [-0.07, 0.035] {
            body.fill(Path(ellipseIn: CGRect(x: u * x, y: u * 0.27, width: u * 0.04, height: u * 0.04)), with: outline)
        }
        let shell = Path(ellipseIn: CGRect(x: -u * 0.3, y: -u * 0.34, width: u * 0.6, height: u * 0.6))
        body.fill(shell, with: coat)
        var bands = Path()
        for y in [-0.14, 0.06] {
            bands.move(to: CGPoint(x: -u * 0.28, y: u * y))
            bands.addQuadCurve(to: CGPoint(x: u * 0.28, y: u * y), control: CGPoint(x: 0, y: u * (y + 0.07)))
        }
        body.stroke(bands, with: inks.soft, lineWidth: line)
        body.stroke(shell, with: outline, lineWidth: line)
        drawMark(style.mark, inks.tag, &layer)
        if tatu.shell {
            layer.stroke(Path(ellipseIn: CGRect(x: -u * 0.43, y: -u * 0.43, width: u * 0.86, height: u * 0.86)),
                         with: inks.tag, style: StrokeStyle(lineWidth: line, dash: [u * 0.1, u * 0.08]))
        }
        if tatu.digging > 0 {
            for index in 0..<3 {
                let angle = Double(index - 1) * 0.6 + .pi / 2
                var chip = body
                chip.translateBy(x: cos(angle) * u * 0.55, y: sin(angle) * u * 0.55)
                chip.fill(Path(CGRect(x: -u * 0.03, y: -u * 0.03, width: u * 0.06, height: u * 0.06)), with: outline)
            }
        }
        if isPerson {
            // Uma seta sobre a sua cabeça; na fileira de cima não há espaço, e ela vem por baixo.
            let side: CGFloat = center.y < u * 0.7 ? 1 : -1
            var arrow = Path()
            arrow.move(to: CGPoint(x: -u * 0.14, y: side * u * 0.68))
            arrow.addLine(to: CGPoint(x: u * 0.14, y: side * u * 0.68))
            arrow.addLine(to: CGPoint(x: 0, y: side * u * 0.5))
            arrow.closeSubpath()
            layer.fill(arrow, with: coat)
            layer.stroke(arrow, with: inks.tag, lineWidth: line)
        }
    }

    /// A marca fica sempre de pé, no meio do casco.
    private func drawMark(
        _ mark: TatuStyle.Mark, _ ink: GraphicsContext.Shading, _ context: inout GraphicsContext
    ) {
        let u = unit
        var path = Path()
        switch mark {
        case .stripe:
            context.fill(Path(roundedRect: CGRect(x: -u * 0.04, y: -u * 0.2, width: u * 0.08, height: u * 0.32),
                              cornerRadius: u * 0.04), with: ink)
        case .dots:
            for point in [CGPoint(x: -0.1, y: -0.12), CGPoint(x: 0.1, y: -0.12), CGPoint(x: 0, y: 0.04)] {
                context.fill(Path(ellipseIn: CGRect(x: u * (point.x - 0.045), y: u * (point.y - 0.045),
                                                    width: u * 0.09, height: u * 0.09)), with: ink)
            }
        case .chevron:
            path.move(to: CGPoint(x: -u * 0.14, y: u * 0.01))
            path.addLine(to: CGPoint(x: 0, y: -u * 0.14))
            path.addLine(to: CGPoint(x: u * 0.14, y: u * 0.01))
            context.stroke(path, with: ink, style: StrokeStyle(lineWidth: u * 0.07, lineCap: .round, lineJoin: .round))
        case .ring:
            context.stroke(Path(ellipseIn: CGRect(x: -u * 0.11, y: -u * 0.15, width: u * 0.22, height: u * 0.22)),
                           with: ink, lineWidth: u * 0.065)
        }
    }
}
