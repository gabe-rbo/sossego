import SuiteUI
import SwiftUI
import TropeadaRules

private typealias G = TropeadaGeometry

/// O plano do mapa dentro da moldura.
struct TropeadaFrame: Equatable {
    let size: CGSize

    var scale: CGFloat { min(size.width / G.size.width, size.height / G.size.height) }
    var offset: CGPoint {
        CGPoint(x: (size.width - G.size.width * scale) / 2, y: (size.height - G.size.height * scale) / 2)
    }

    func screen(_ p: CGPoint) -> CGPoint { CGPoint(x: offset.x + p.x * scale, y: offset.y + p.y * scale) }
    func design(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - offset.x) / scale, y: (p.y - offset.y) / scale) }
    func apply(to context: inout GraphicsContext) {
        context.translateBy(x: offset.x, y: offset.y)
        context.scaleBy(x: scale, y: scale)
    }
}

/// O relevo, que não muda durante a partida.
struct TropeadaRelief: View, Equatable {
    let frame: TropeadaFrame

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(TropeadaArt.paper))
            frame.apply(to: &context)
            forests(&context)
            mountains(&context)
            rivers(&context)
            tufts(&context)
            compass(&context)
        }
        .accessibilityHidden(true)
    }

    /// A serra ao norte e a oeste.
    private func mountains(_ context: inout GraphicsContext) {
        let peaks: [(Double, Double, Double)] = [
            (-40, 30, 30), (-18, 62, 34), (-34, 112, 30), (-8, 150, 26), (-30, 196, 28), (-6, 236, 20),
            (-8, -2, 26), (22, 4, 20), (78, 16, 30), (110, 10, 36), (146, 20, 26), (180, 8, 34), (210, 18, 24),
            (306, 8, 22), (326, 18, 18), (52, 112, 24), (70, 100, 18), (8, 70, 22), (30, 90, 26), (-52, 260, 26),
            (516, 2, 28), (540, 20, 22), (420, -8, 20),
        ]
        for (x, y, w) in peaks.sorted(by: { $0.1 < $1.1 }) {
            let h = w * 0.72
            var hill = Path()
            hill.move(to: CGPoint(x: x - w, y: y + h / 2))
            hill.addQuadCurve(to: CGPoint(x: x, y: y - h / 2), control: CGPoint(x: x - w * 0.4, y: y + h * 0.2))
            hill.addQuadCurve(to: CGPoint(x: x + w, y: y + h / 2), control: CGPoint(x: x + w * 0.4, y: y + h * 0.2))
            context.fill(hill, with: .color(TropeadaArt.ridge))
            var shade = Path()
            shade.move(to: CGPoint(x: x, y: y - h / 2))
            shade.addQuadCurve(to: CGPoint(x: x + w, y: y + h / 2), control: CGPoint(x: x + w * 0.4, y: y + h * 0.2))
            shade.addQuadCurve(to: CGPoint(x: x, y: y - h / 2), control: CGPoint(x: x + w * 0.05, y: y + h * 0.3))
            context.fill(shade, with: .color(TropeadaArt.ridgeShade))
        }
    }

    private func rivers(_ context: inout GraphicsContext) {
        func river(_ start: (Double, Double), _ curves: [((Double, Double), (Double, Double), (Double, Double))],
                   width: CGFloat) {
            var path = Path()
            path.move(to: CGPoint(x: start.0, y: start.1))
            for (a, b, end) in curves {
                path.addCurve(to: CGPoint(x: end.0, y: end.1), control1: CGPoint(x: a.0, y: a.1),
                              control2: CGPoint(x: b.0, y: b.1))
            }
            context.stroke(path, with: .color(TropeadaArt.water),
                           style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        river((96, -60), [((140, 30), (86, 90), (158, 150)), ((214, 196), (300, 150), (318, 224)),
                          ((332, 276), (380, 300), (372, 390))], width: 8)
        river((560, 118), [((500, 130), (450, 154), (408, 184)), ((372, 214), (352, 218), (318, 224))], width: 5)
        river((-60, 214), [((10, 192), (56, 236), (74, 260)), ((96, 290), (60, 316), (66, 390))], width: 4)
    }

    private func forests(_ context: inout GraphicsContext) {
        let groves: [(Double, Double, Int)] = [
            (135, 205, 12), (205, 250, 9), (330, 130, 11), (385, 232, 8), (480, 205, 9), (190, 60, 7),
            (260, 185, 6), (40, 205, 6), (450, 60, 7), (515, 300, 14), (-30, 300, 12), (240, 335, 10),
            (120, -18, 8), (380, -20, 10), (530, 90, 8),
        ]
        var random = 7.0
        func next() -> Double {
            random = (random * 61 + 17).truncatingRemainder(dividingBy: 997)
            return random / 997
        }
        for (x, y, count) in groves {
            for _ in 0..<count {
                let p = CGPoint(x: x + next() * 44 - 22, y: y + next() * 24 - 12), r = 3.2 + next() * 2.2
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                             with: .color(TropeadaArt.leaf))
            }
        }
    }

    private func tufts(_ context: inout GraphicsContext) {
        var path = Path()
        for i in 0..<70 {
            let x = Double((i * 97 + 31) % 560) - 30, y = Double((i * 61 + 13) % 370) - 25
            path.move(to: CGPoint(x: x - 3, y: y - 3))
            path.addLine(to: CGPoint(x: x, y: y + 1))
            path.addLine(to: CGPoint(x: x + 3, y: y - 3))
        }
        context.stroke(path, with: .color(TropeadaArt.tuft), lineWidth: 0.8)
    }

    private func compass(_ context: inout GraphicsContext) {
        let c = CGPoint(x: 222, y: 303)
        var star = Path()
        star.addLines([CGPoint(x: c.x, y: c.y - 11), CGPoint(x: c.x + 2.6, y: c.y), CGPoint(x: c.x, y: c.y + 11),
                       CGPoint(x: c.x - 2.6, y: c.y)])
        star.closeSubpath()
        star.addLines([CGPoint(x: c.x - 9, y: c.y), CGPoint(x: c.x, y: c.y - 2), CGPoint(x: c.x + 9, y: c.y),
                       CGPoint(x: c.x, y: c.y + 2)])
        star.closeSubpath()
        context.fill(star, with: .color(TropeadaArt.ridgeShade))
    }
}

/// Trilhas, vilas e nomes: só mudam com a mesa.
struct TropeadaTrails: View, Equatable {
    let frame: TropeadaFrame
    let owners: [Int?]
    let players: Int
    /// As que dá para abrir agora.
    let openable: Set<Int>
    /// As que os outros acabaram de abrir.
    let recent: Set<Int>

    var body: some View {
        Canvas { context, _ in
            frame.apply(to: &context)
            for index in G.ways.indices {
                let way = G.ways[index]
                if recent.contains(index) {
                    let glow = way.line.strokedPath(StrokeStyle(lineWidth: 17, lineCap: .round))
                    context.fill(glow, with: .color(TropeadaArt.gold.opacity(0.45)))
                    context.stroke(glow, with: .color(TropeadaArt.gold), lineWidth: 1.6)
                }
                if openable.contains(index) {
                    // O filete claro separa o azul do realce do azul do anil.
                    for house in way.houses { context.fill(house.path(grow: 2.7), with: .color(Theme.selection)) }
                    for house in way.houses { context.fill(house.path(grow: 1.1), with: .color(.white)) }
                }
            }
            for index in G.ways.indices {
                if let owner = owners[index] { claimed(&context, index, owner) } else { free(&context, index) }
            }
            towns(&context)
        }
        .accessibilityHidden(true)
    }

    private func isClosed(_ index: Int) -> Bool {
        guard let twin = TropeadaMap.trails[index].twin, let owner = owners[twin] else { return false }
        return players < 4 || owner == 0
    }

    private func free(_ context: inout GraphicsContext, _ index: Int) {
        let way = G.ways[index], cargo = TropeadaMap.trails[index].cargo
        var context = context
        if isClosed(index) { context.opacity = 0.28 }
        for house in way.houses {
            let path = house.path()
            context.fill(path, with: .color(TropeadaArt.cargo[cargo ?? 7]))
            context.stroke(path, with: .color(.black.opacity(0.62)), lineWidth: 0.8)
        }
        guard let cargo else { return }
        let c = way.badge
        let disc = Path(ellipseIn: CGRect(x: c.x - 5.4, y: c.y - 5.4, width: 10.8, height: 10.8))
        context.fill(disc, with: .color(TropeadaArt.cargo[cargo]))
        context.stroke(disc, with: .color(.black.opacity(0.75)), lineWidth: 0.9)
        TropeadaArt.glyph(&context, cargo, in: CGRect(x: c.x - 3.7, y: c.y - 3.7, width: 7.4, height: 7.4),
                          color: TropeadaArt.onCargo(cargo))
    }

    /// Faixa contínua com mulas na cor do dono e o sinal dele.
    private func claimed(_ context: inout GraphicsContext, _ index: Int, _ owner: Int) {
        let way = G.ways[index], isDouble = TropeadaMap.trails[index].twin != nil
        let thickness: CGFloat = isDouble ? 7.8 : 9.6
        let band = way.line.strokedPath(StrokeStyle(lineWidth: 3, lineCap: .round))
        context.fill(band, with: .color(.black.opacity(0.8)))
        let houses = way.houses.map {
            G.House(center: $0.center, angle: $0.angle, length: $0.length + 0.6, thickness: thickness)
        }
        for house in houses { context.fill(house.path(grow: 1.9, corner: 3), with: .color(.black.opacity(0.85))) }
        for house in houses { context.fill(house.path(grow: 1.2, corner: 3), with: .color(.white)) }
        for house in houses { context.fill(house.path(corner: 2.4), with: .color(TropeadaArt.owner[owner])) }
        for house in houses {
            var copy = context
            var angle = house.angle
            // As mulas nunca ficam de cabeça para baixo.
            if angle > .pi / 2 + 0.01 { angle -= .pi } else if angle < -.pi / 2 + 0.01 { angle += .pi }
            copy.translateBy(x: house.center.x, y: house.center.y)
            copy.rotate(by: .radians(angle))
            let h = thickness - 0.6
            copy.fill(TropeadaArt.mule(in: CGRect(x: -h * 0.7, y: -h / 2, width: h * 1.4, height: h)),
                      with: .color(.white))
        }
        let c = way.badge
        let disc = Path(ellipseIn: CGRect(x: c.x - 5.6, y: c.y - 5.6, width: 11.2, height: 11.2))
        context.fill(disc, with: .color(.white))
        context.stroke(disc, with: .color(.black), lineWidth: 0.9)
        context.fill(TropeadaArt.sign(owner, in: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)),
                     with: .color(TropeadaArt.owner[owner]))
    }

    private func towns(_ context: inout GraphicsContext) {
        for (town, p) in G.towns.enumerated() {
            let dot = Path(ellipseIn: CGRect(x: p.x - 4.8, y: p.y - 4.8, width: 9.6, height: 9.6))
            context.fill(dot, with: .color(TropeadaArt.dot))
            context.stroke(dot, with: .color(TropeadaArt.paper), lineWidth: 1.4)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)),
                         with: .color(TropeadaArt.paper))
            TropeadaLabel.draw(&context, town, fill: TropeadaArt.paper.opacity(0.82), ink: TropeadaArt.ink)
        }
    }
}

enum TropeadaLabel {
    static func draw(_ context: inout GraphicsContext, _ town: Int, fill: Color, ink: Color) {
        let label = G.labels[town]
        context.fill(Path(roundedRect: label.rect, cornerRadius: 3), with: .color(fill))
        let lines = label.text.split(separator: "\n")
        for (n, line) in lines.enumerated() {
            let y = label.rect.midY + (CGFloat(n) - CGFloat(lines.count - 1) / 2) * 10.4
            context.draw(Text(String(line)).font(.system(size: G.fontSize, weight: .semibold)).foregroundStyle(ink),
                         at: CGPoint(x: label.rect.midX, y: y))
        }
    }
}

/// O que acompanha o mouse, o teclado e as encomendas apontadas.
struct TropeadaMarks: View {
    let frame: TropeadaFrame
    var hover: Int?
    var selected: Int?
    var cursor: Int?
    /// Vilas apontadas sozinhas.
    var town: Int?
    /// Encomenda em destaque: as duas vilas e uma linha entre elas.
    var order: Int?
    /// Vilas com números, na escolha de encomendas, com a marca de escolhida.
    var offers: [(order: Int, number: Int, picked: Bool)] = []

    var body: some View {
        Canvas { context, _ in
            frame.apply(to: &context)
            for (index, style) in [(hover, 0), (cursor, 1), (selected, 2)] {
                guard let index else { continue }
                let outline = G.ways[index].line.strokedPath(StrokeStyle(lineWidth: 17, lineCap: .round))
                context.stroke(outline, with: .color(TropeadaArt.paper), lineWidth: style == 2 ? 4.5 : 3.5)
                context.stroke(outline, with: .color(style == 2 ? Theme.selection : TropeadaArt.ink),
                               style: StrokeStyle(lineWidth: style == 2 ? 2.6 : 1.5, dash: style == 1 ? [4, 2.5] : []))
            }
            if let order {
                let towns = TropeadaMap.orders[order]
                let a = G.towns[towns.from], b = G.towns[towns.to]
                let line = Path { $0.move(to: a); $0.addLine(to: b) }
                context.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [8, 7]))
                context.stroke(line, with: .color(TropeadaArt.owner[0]),
                               style: StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: [8, 7]))
                for town in [towns.from, towns.to] { highlight(&context, town) }
            }
            if let town { highlight(&context, town) }
            for (slot, offer) in offers.enumerated() {
                let towns = TropeadaMap.orders[offer.order]
                for town in [towns.from, towns.to] {
                    // Os números de uma vila repetida ficam lado a lado.
                    let before = offers[..<slot].count {
                        TropeadaMap.orders[$0.order].from == town || TropeadaMap.orders[$0.order].to == town
                    }
                    let p = G.towns[town]
                    let box = CGRect(x: p.x - 7 + CGFloat(before) * 11, y: p.y - 7, width: 14, height: 14)
                    context.fill(Path(ellipseIn: box), with: .color(offer.picked ? TropeadaArt.owner[0] : TropeadaArt.panel))
                    context.stroke(Path(ellipseIn: box), with: .color(TropeadaArt.ink), lineWidth: 1.2)
                    context.draw(Text("\(offer.number)").font(.system(size: 9.5, weight: .heavy))
                        .foregroundStyle(offer.picked ? .white : TropeadaArt.ink), at: CGPoint(x: box.midX, y: box.midY))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func highlight(_ context: inout GraphicsContext, _ town: Int) {
        let p = G.towns[town]
        let ring = Path(ellipseIn: CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20))
        context.stroke(ring, with: .color(.white), lineWidth: 5)
        context.stroke(ring, with: .color(TropeadaArt.owner[0]), lineWidth: 3)
        TropeadaLabel.draw(&context, town, fill: TropeadaArt.owner[0], ink: .white)
    }
}

/// Um brilho que aparece e some uma vez na trilha que acabou de ser aberta.
struct TropeadaFlash: View {
    let frame: TropeadaFrame
    let trail: Int
    @State private var isFaded = false

    var body: some View {
        let way = G.ways[trail]
        Path { $0.move(to: frame.screen(way.start)); $0.addLine(to: frame.screen(way.end)) }
            .stroke(TropeadaArt.gold, style: StrokeStyle(lineWidth: 20 * frame.scale, lineCap: .round))
            .opacity(isFaded ? 0 : 0.75)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { withAnimation(.easeOut(duration: 0.9)) { isFaded = true } }
    }
}

/// Uma entrada de VoiceOver por trilha.
struct TropeadaVoice: View, Equatable {
    let frame: TropeadaFrame
    let labels: [String]
    let choose: (Int) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.frame == b.frame && a.labels == b.labels }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(labels.indices, id: \.self) { index in
                let p = frame.screen(G.ways[index].badge)
                Color.clear
                    .frame(width: 14 * frame.scale, height: 14 * frame.scale)
                    .accessibilityElement()
                    .accessibilityLabel(labels[index])
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { choose(index) }
                    .position(p)
            }
        }
        .allowsHitTesting(false)
    }
}
