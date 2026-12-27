import ContendaRules
import SuiteUI
import SwiftUI

/// Do papel para a tela.
struct MapFrame {
    let world: World
    let unit: CGFloat
    let origin: CGPoint

    init(_ world: World, in size: CGSize) {
        self.world = world
        unit = max(0.1, min(size.width / world.shape.width, size.height / world.shape.height))
        origin = CGPoint(x: (size.width - unit * world.shape.width) / 2, y: (size.height - unit * world.shape.height) / 2)
    }

    func point(_ point: MapPoint) -> CGPoint { CGPoint(x: origin.x + point.x * unit, y: origin.y + point.y * unit) }
    func center(_ place: Int) -> CGPoint { point(world.shape.centers[place]) }
    func place(at location: CGPoint) -> Int? { world.shape.territory(at: MapPoint((location.x - origin.x) / unit, (location.y - origin.y) / unit)) }

    func path(_ loops: [[MapPoint]]) -> Path {
        var path = Path()
        for loop in loops {
            path.addLines(loop.map(point))
            path.closeSubpath()
        }
        return path
    }

    func radius(_ place: Int) -> CGFloat { min(unit * world.shape.clearance[place] * 0.82, min(17, unit * 2.45)) }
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
        if unit >= 7 {
            for place in table.owner.indices where place != pointed {
                let center = frame.center(place)
                context.draw(Text(world.names[place]).font(.system(size: min(11, unit * 1.25), weight: .medium)).foregroundStyle(ContendaStyle.ink.opacity(0.8)),
                             at: CGPoint(x: center.x, y: center.y + frame.radius(place) * 1.25 + 6))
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
            let paper = CGRect(x: frame.origin.x, y: frame.origin.y, width: unit * world.shape.width, height: unit * world.shape.height)
            for (index, region) in world.regions.enumerated() {
                let size = max(9.5, min(14, unit * 1.75))
                var label = Text("\(region.name)  +\(region.bonus)")
                if wanted.contains(index) { label = Text("\(Image(systemName: "scope")) \(label)") }
                let text = context.resolve(label.font(.system(size: size, weight: .semibold, design: .serif)).foregroundStyle(holders[index] == nil ? ContendaStyle.ink : .white))
                let box = text.measure(in: CGSize(width: 300, height: 40)), center = frame.point(region.label)
                let left = min(max(center.x - box.width / 2, paper.minX + 6), paper.maxX - box.width - 6)
                let plate = CGRect(x: left - 5, y: center.y - box.height / 2 - 1, width: box.width + 10, height: box.height + 2)
                // A placa separa o nome da costa que passa por trás.
                let fill = holders[index].map(ContendaStyle.piece) ?? ContendaStyle.sea.opacity(0.85)
                context.fill(Path(roundedRect: plate, cornerRadius: 5), with: .color(fill))
                context.draw(text, at: CGPoint(x: plate.midX, y: plate.midY))
            }
        }
        .accessibilityHidden(true)
    }
}
