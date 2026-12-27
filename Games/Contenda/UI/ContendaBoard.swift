import ContendaRules
import SuiteUI
import SwiftUI

/// Do papel para a tela.
@MainActor struct MapFrame {
    let world: World
    let unit: CGFloat
    let origin: CGPoint
    let labels: MapLabels

    init(_ world: World, in size: CGSize) {
        self.world = world
        unit = max(0.1, min(size.width / world.shape.width, size.height / world.shape.height))
        origin = CGPoint(x: (size.width - unit * world.shape.width) / 2, y: (size.height - unit * world.shape.height) / 2)
        labels = Self.labels(world, unit, margin: origin.x)
    }

    /// Achar lugar para os nomes custa mais que desenhar: guarda o do último tamanho de cada mapa.
    private static var known: [Int: (unit: CGFloat, margin: CGFloat, labels: MapLabels)] = [:]

    private static func labels(_ world: World, _ size: CGFloat, margin: CGFloat) -> MapLabels {
        // De quarto em quarto de ponto, para que arrastar a borda da janela não refaça tudo a cada quadro.
        let unit = max(0.1, (size * 4).rounded(.down) / 4)
        // Além de cem pontos, o nome já estaria longe da região. A folga é para o mapa crescer até o próximo cálculo.
        let margin = min(100, (max(0, margin - 6) / 10).rounded(.down) * 10)
        if let last = known[world.count], last.unit == unit, last.margin == margin { return last.labels.enlarged(by: size / unit) }
        let labels = MapLabels(world, unit: unit, margin: margin) { text, size in
            let box = textSize(text, size: size, weight: .medium)
            return (box.width, box.height)
        } region: { text, size in
            let box = textSize(text, size: size, weight: .semibold, design: .serif)
            // Espaço para o sinal que marca as regiões do objetivo.
            return (box.width + size * 1.5, box.height)
        }
        known[world.count] = (unit, margin, labels)
        return labels.enlarged(by: size / unit)
    }

    func point(_ point: MapPoint) -> CGPoint { CGPoint(x: origin.x + point.x * unit, y: origin.y + point.y * unit) }
    func center(_ place: Int) -> CGPoint { spot(labels.tokens[place]) }
    /// De uma posição medida em pontos para a tela.
    func spot(_ point: MapPoint) -> CGPoint { CGPoint(x: origin.x + point.x, y: origin.y + point.y) }
    func place(at location: CGPoint) -> Int? { world.shape.territory(at: MapPoint((location.x - origin.x) / unit, (location.y - origin.y) / unit)) }

    func path(_ loops: [[MapPoint]]) -> Path {
        var path = Path()
        for loop in loops {
            path.addLines(loop.map(point))
            path.closeSubpath()
        }
        return path
    }

    func radius(_ place: Int) -> CGFloat { labels.radii[place] }
}

/// O que a mesa destaca agora.
struct Highlights: Equatable {
    /// Lugares onde um clique faz algo.
    var live: Set<Int> = []
    /// De onde sai o ataque ou a mudança.
    var origin: Int?
    /// Onde daria para chegar a partir dela.
    var targets: Set<Int> = []
    /// Regiões do próprio objetivo.
    var wanted: Set<Int> = []
}

/// O mapa, as tropas e os dados.
struct ContendaBoard: View {
    let table: ContendaTable
    let highlights: Highlights
    let cursor: Int?
    @Binding var hovered: Int?
    /// O que escrever ao lado da terra apontada, como a chance de conquistar.
    let note: (Int) -> String?
    let act: (Int) -> Void

    private var world: World { table.world }

    var body: some View {
        GeometryReader { space in
            let frame = MapFrame(world, in: space.size)
            ZStack {
                Sea(map: table.options.map).equatable()
                Lands(map: table.options.map, owner: table.owner, wanted: highlights.wanted, holders: holders).equatable()
                Canvas { context, _ in draw(context, frame) }
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                let next = if case .active(let location) = phase { frame.place(at: location) } else { nil as Int? }
                if next != hovered { hovered = next }
            }
            .gesture(SpatialTapGesture().onEnded { tap in if let place = frame.place(at: tap.location) { act(place) } })
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mapa")
        .accessibilityChildren {
            ForEach(world.names.indices, id: \.self) { place in
                Button(describe(place)) { act(place) }
            }
        }
    }

    /// Quem tem cada região inteira.
    private var holders: [Int?] { world.regions.indices.map { region in table.seats.first { table.holds($0, region: region) } } }

    private func describe(_ place: Int) -> String {
        let owner = Int(table.owner[place]), region = world.regions[world.region[place]].name
        let whose = owner < 0 ? "sem dono" : owner == 0 ? "sua" : "de \(ContendaText.name(owner))"
        return "\(world.names[place]), \(region), \(whose), \(ContendaText.troops(Int(table.troops[place])))" + (note(place).map { ", \($0)" } ?? "")
    }

    private func draw(_ context: GraphicsContext, _ frame: MapFrame) {
        let shape = world.shape, unit = frame.unit, pointed = hovered ?? cursor
        // Escurece o que está fora de alcance.
        if highlights.origin != nil {
            for place in table.owner.indices where place != highlights.origin && !highlights.targets.contains(place) {
                context.fill(frame.path(shape.outlines[place]), with: .color(ContendaStyle.backdrop.opacity(0.42)))
            }
        }
        for place in highlights.targets {
            context.stroke(frame.path(shape.outlines[place]), with: .color(.white.opacity(0.9)), lineWidth: max(1.5, unit * 0.28))
        }
        if let origin = highlights.origin {
            context.stroke(frame.path(shape.outlines[origin]), with: .color(.white), lineWidth: max(3, unit * 0.6))
            context.stroke(frame.path(shape.outlines[origin]), with: .color(Theme.selection), lineWidth: max(2, unit * 0.35))
        }
        if let battle = table.battle { drawArrow(context, frame, battle) }
        for place in table.owner.indices {
            ContendaStyle.drawToken(context, owner: Int(table.owner[place]), troops: Int(table.troops[place]), center: frame.center(place), radius: frame.radius(place))
        }
        for (place, name) in frame.labels.names.enumerated() where place != pointed {
            let line = name.box.height / Double(name.lines.count)
            for (index, text) in name.lines.enumerated() {
                let center = MapPoint(name.box.center.x, name.box.y + line * (Double(index) + 0.5))
                context.draw(Text(text).font(.system(size: frame.labels.nameSize, weight: .medium)).foregroundStyle(ContendaStyle.ink), at: frame.spot(center))
            }
        }
        if let pointed { drawPointed(context, frame, pointed) }
        if let battle = table.battle { drawDice(context, frame, battle) }
    }

    private func drawPointed(_ context: GraphicsContext, _ frame: MapFrame, _ place: Int) {
        let isLive = highlights.live.contains(place)
        let outline = frame.path(world.shape.outlines[place])
        if isLive { context.fill(outline, with: .color(.white.opacity(0.22))) }
        context.stroke(outline, with: .color(isLive || hovered == nil ? Theme.selection : ContendaStyle.ink.opacity(0.5)), lineWidth: isLive || hovered == nil ? 2.5 : 1.5)
        ContendaStyle.drawToken(context, owner: Int(table.owner[place]), troops: Int(table.troops[place]), center: frame.center(place), radius: frame.radius(place))
        // O nome vai em uma placa, que se lê sobre qualquer cor.
        var label = Text(world.names[place]).fontWeight(.semibold)
        if let note = note(place) { label = Text("\(label)  \(Text(note).foregroundStyle(Theme.selection).fontWeight(.bold))") }
        let text = context.resolve(label.font(.system(size: 12)).foregroundStyle(ContendaStyle.ink)), size = text.measure(in: CGSize(width: 260, height: 40))
        let center = frame.center(place), radius = frame.radius(place), width = frame.unit * world.shape.width
        let left = min(max(center.x - size.width / 2 - 7, frame.origin.x + 2), frame.origin.x + width - size.width - 16)
        let above = center.y - radius * 1.3 - size.height - 8
        let plate = CGRect(x: left, y: above < 2 ? center.y + radius * 1.3 + 4 : above, width: size.width + 14, height: size.height + 5)
        context.fill(Path(roundedRect: plate, cornerRadius: 6), with: .color(ContendaStyle.panel))
        context.stroke(Path(roundedRect: plate, cornerRadius: 6), with: .color(ContendaStyle.ink.opacity(0.35)), lineWidth: 1)
        context.draw(text, at: CGPoint(x: plate.midX, y: plate.midY))
    }

    private func drawArrow(_ context: GraphicsContext, _ frame: MapFrame, _ battle: Battle) {
        let a = frame.center(battle.from), b = frame.center(battle.to), length = hypot(b.x - a.x, b.y - a.y)
        guard length > 1 else { return }
        let (dx, dy) = ((b.x - a.x) / length, (b.y - a.y) / length), stop = frame.radius(battle.to) * 1.25, width = max(4, frame.unit * 0.8)
        let tip = CGPoint(x: b.x - dx * stop, y: b.y - dy * stop), neck = CGPoint(x: tip.x - dx * width * 1.7, y: tip.y - dy * width * 1.7)
        var path = Path()
        path.addLines([
            CGPoint(x: a.x - dy * width * 0.35, y: a.y + dx * width * 0.35), CGPoint(x: neck.x - dy * width * 0.5, y: neck.y + dx * width * 0.5),
            CGPoint(x: neck.x - dy * width * 1.2, y: neck.y + dx * width * 1.2), tip, CGPoint(x: neck.x + dy * width * 1.2, y: neck.y - dx * width * 1.2),
            CGPoint(x: neck.x + dy * width * 0.5, y: neck.y - dx * width * 0.5), CGPoint(x: a.x + dy * width * 0.35, y: a.y - dx * width * 0.35),
        ])
        path.closeSubpath()
        context.fill(path, with: .color(ContendaStyle.piece(battle.attacker)))
        context.stroke(path, with: .color(.white.opacity(0.9)), lineWidth: 1.2)
    }

    /// Os dados da última rolagem, quem ataca à esquerda. O dado que perdeu o par fica apagado.
    private func drawDice(_ context: GraphicsContext, _ frame: MapFrame, _ battle: Battle) {
        let spot = frame.point(world.diceSpot), side = min(22, max(14, frame.unit * 3)), gap = side * 0.14
        let rows = CGFloat(max(battle.attackDice.count, battle.defenseDice.count)), height = rows * side + (rows - 1) * gap
        for (column, dice) in [battle.attackDice, battle.defenseDice].enumerated() {
            for (row, value) in dice.enumerated() {
                let rect = CGRect(x: spot.x + (column == 0 ? -side - gap : gap), y: spot.y - height / 2 + CGFloat(row) * (side + gap), width: side, height: side)
                let isPaired = row < battle.attackDice.count && row < battle.defenseDice.count
                let attackWins = isPaired && battle.attackDice[row] > battle.defenseDice[row]
                ContendaStyle.drawDie(context, value, in: rect, color: ContendaStyle.piece(column == 0 ? battle.attacker : battle.defender),
                                      isLost: !isPaired || attackWins == (column == 1))
            }
        }
    }
}

/// Mar e rotas de barco.
struct Sea: View, Equatable {
    let map: ContendaOptions.Map

    var body: some View {
        Canvas { context, size in
            let world = map.world, frame = MapFrame(world, in: size), unit = frame.unit
            context.clip(to: Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 14))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ContendaStyle.sea))
            // Ondas curtas, sempre nos mesmos lugares.
            var row = 0
            for y in stride(from: CGFloat(3), to: size.height / unit, by: 4.6) {
                for x in stride(from: CGFloat(row % 2 == 0 ? 2 : 6), to: size.width / unit, by: 8.4) {
                    var wave = Path()
                    let start = CGPoint(x: (x + CGFloat((row * 7) % 5) * 0.5) * unit, y: y * unit)
                    wave.move(to: start)
                    wave.addQuadCurve(to: CGPoint(x: start.x + 1.3 * unit, y: start.y), control: CGPoint(x: start.x + 0.65 * unit, y: start.y - 0.8 * unit))
                    wave.addQuadCurve(to: CGPoint(x: start.x + 2.6 * unit, y: start.y), control: CGPoint(x: start.x + 1.95 * unit, y: start.y - 0.8 * unit))
                    context.stroke(wave, with: .color(ContendaStyle.wave), style: StrokeStyle(lineWidth: max(1, unit * 0.16), lineCap: .round))
                }
                row += 1
            }
            let coast = frame.path(world.shape.regionOutlines.flatMap { $0 })
            context.stroke(coast, with: .color(ContendaStyle.shore), style: StrokeStyle(lineWidth: unit * 1.7, lineJoin: .round))
            for route in world.routes {
                var path = Path()
                path.move(to: frame.center(route[0]))
                path.addLine(to: frame.center(route[1]))
                context.stroke(path, with: .color(ContendaStyle.route), style: StrokeStyle(lineWidth: max(1.2, unit * 0.22), lineCap: .round, dash: [unit * 0.7, unit * 0.7]))
            }
        }
        .accessibilityHidden(true)
    }
}

/// As terras na cor do dono, com a divisa das regiões mais grossa, e os nomes das regiões.
struct Lands: View, Equatable {
    let map: ContendaOptions.Map
    let owner: [Int8]
    let wanted: Set<Int>
    let holders: [Int?]

    var body: some View {
        Canvas { context, size in
            let world = map.world, frame = MapFrame(world, in: size), unit = frame.unit
            for place in owner.indices {
                let path = frame.path(world.shape.outlines[place])
                context.fill(path, with: .color(ContendaStyle.land(owner[place])))
                context.stroke(path, with: .color(ContendaStyle.border.opacity(0.45)), style: StrokeStyle(lineWidth: max(0.8, unit * 0.13), lineJoin: .round))
            }
            for region in world.shape.regionOutlines {
                context.stroke(frame.path(region), with: .color(ContendaStyle.border.opacity(0.85)), style: StrokeStyle(lineWidth: max(1.6, unit * 0.32), lineJoin: .round))
            }
            for index in world.regions.indices {
                let title = frame.labels.regions[index], line = title.box.height / Double(title.lines.count)
                // A cor de quem tem a região inteira.
                if holders[index] != nil || title.needsPlate {
                    let corner = frame.spot(MapPoint(title.box.x, title.box.y))
                    let plate = CGRect(x: corner.x, y: corner.y, width: title.box.width, height: title.box.height)
                    context.fill(Path(roundedRect: plate, cornerRadius: 5), with: .color(holders[index].map(ContendaStyle.piece) ?? ContendaStyle.sea.opacity(0.92)))
                }
                for (row, text) in title.lines.enumerated() {
                    var label = Text(text)
                    if row == 0, wanted.contains(index) { label = Text("\(Image(systemName: "scope")) \(label)") }
                    context.draw(label.font(.system(size: frame.labels.regionSize, weight: .semibold, design: .serif))
                        .foregroundStyle(holders[index] == nil ? ContendaStyle.ink : .white),
                        at: frame.spot(MapPoint(title.box.center.x, title.box.y + line * (Double(row) + 0.5))))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
