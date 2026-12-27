import ArcadeKit
import BondesRules
import SwiftUI

/// O que muda em um ponto além do que se anima a cada quadro.
struct StopValues: Equatable {
    var position: Vector
    var place: Place
    var hasShelter: Bool
    /// Já terminou de abrir. Antes disso, quem desenha é `TrafficDrawing`.
    var isSettled: Bool

    init(_ stop: Stop, clock: Int) {
        (position, place, hasShelter) = (stop.position, stop.place, stop.hasShelter)
        isSettled = clock - stop.openedAt > 150
    }

    func draw(in context: GraphicsContext, camera: Camera, pop: Double = 1) {
        let unit = camera.unit, radius = radius * pop
        context.fill(camera.circle(position + Vector(0.05, 0.07), radius), with: .color(.black.opacity(0.16)))
        if hasShelter {
            // Telhado do abrigo: um anel de telhas.
            context.fill(camera.circle(position, radius), with: .color(Palette.place(place)))
            context.stroke(camera.circle(position, radius * 0.93), with: .color(Palette.paper.opacity(0.75)),
                           style: StrokeStyle(lineWidth: 0.09 * unit, dash: [0.1 * unit, 0.1 * unit]))
            context.fill(camera.circle(position, radius * 0.84), with: .color(Palette.paper))
        } else {
            context.fill(camera.circle(position, radius), with: .color(Palette.paper))
            context.stroke(camera.circle(position, radius), with: .color(Palette.paperEdge), lineWidth: max(1, 0.045 * unit))
        }
        PlaceArt.draw(place, in: context, center: camera.point(position), size: 0.74 * unit * pop)
    }

    var radius: Double { hasShelter ? TrafficDrawing.plaza * 1.16 : TrafficDrawing.plaza }
}

/// As praças já abertas, por baixo dos bondes.
struct StopsView: View, Equatable {
    let stops: [StopValues]
    let camera: Camera

    var body: some View {
        Canvas { context, _ in
            for stop in stops where stop.isSettled { stop.draw(in: context, camera: camera) }
        }
        .accessibilityHidden(true)
    }
}

/// As filas, por cima dos bondes. Mudam poucas vezes por segundo.
struct QueuesView: View, Equatable {
    struct Queue: Equatable {
        var position: Vector
        var gap: Double
        var isCrowded: Bool
        var opensLeft: Bool
        var waiting: [Place]
    }

    let queues: [Queue]
    let camera: Camera

    init(_ state: BondesState, camera: Camera) {
        self.camera = camera
        queues = state.stops.indices.compactMap { index in
            let stop = state.stops[index]
            guard !stop.waiting.isEmpty else { return nil }
            return Queue(position: stop.position, gap: stop.hasShelter ? 0.8 : 0.7, isCrowded: stop.isCrowded,
                         opensLeft: Self.opensLeft(index, state), waiting: stop.waiting)
        }
    }

    /// A fila fica à direita, a não ser que cubra outro ponto e haja espaço à esquerda.
    nonisolated static func opensLeft(_ index: Int, _ state: BondesState) -> Bool {
        let here = state.stops[index].position
        func isTaken(_ side: Double) -> Bool {
            state.stops.contains { other in
                let gap = other.position - here
                return gap.x * side > 0.5 && gap.x * side < 3 && abs(gap.y) < 1
            }
        }
        return isTaken(1) && !isTaken(-1) && here.x > Town.center.x - state.viewWidth / 2 + 3
    }

    var body: some View {
        Canvas { context, _ in draw(in: context) }
            .accessibilityHidden(true)
    }

    func draw(in context: GraphicsContext) {
        let paper = context.resolve(.color(Palette.paper.opacity(0.94)))
        for queue in queues { draw(queue, paper, context) }
    }

    private func draw(_ queue: Queue, _ paper: GraphicsContext.Shading, _ context: GraphicsContext) {
        let unit = camera.unit, perRow = queue.waiting.count > 15 ? 7 : 5, step = 0.33
        let rows = (queue.waiting.count + perRow - 1) / perRow
        let width = Double(min(perRow, queue.waiting.count)) * step
        let left = queue.position.x + (queue.opensLeft ? -queue.gap - width : queue.gap)
        let top = queue.position.y - Double(rows) * step / 2
        let corner = camera.point(Vector(left - 0.03, top - 0.03))
        let plate = Path(roundedRect: CGRect(x: corner.x, y: corner.y, width: (width + 0.06) * unit,
                                             height: (Double(rows) * step + 0.06) * unit), cornerRadius: 0.12 * unit)
        context.fill(plate, with: paper)
        if queue.isCrowded { context.stroke(plate, with: .color(Palette.danger), lineWidth: max(1, 0.05 * unit)) }
        for (index, rider) in queue.waiting.enumerated() {
            let place = Vector(left + (Double(index % perRow) + 0.5) * step, top + (Double(index / perRow) + 0.5) * step)
            PlaceArt.draw(rider, in: context, center: camera.point(place), size: 0.28 * unit)
        }
    }
}

/// O que se move a cada quadro: avisos dos pontos e bondes.
struct TrafficDrawing {
    let state: BondesState
    let network: Network
    let camera: Camera
    /// Fração do próximo passo.
    let ahead: Double
    let selection: Int?
    /// Ponto escolhido pelo teclado ou sob o ponteiro.
    let cursor: Int?

    static let plaza = 0.6
    private static let car = CGSize(width: 1.12, height: 0.54)
    private static let coupling = 1.2

    /// Cores que mudam com a aparência, resolvidas uma vez por quadro: resolver a cada traço custava mais
    /// que o próprio desenho.
    private struct Paint {
        let paper: GraphicsContext.Shading
        let seat: GraphicsContext.Shading
    }

    func draw(in context: GraphicsContext) {
        let paint = Paint(paper: context.resolve(.color(Palette.paper)), seat: context.resolve(.color(Palette.paperEdge.opacity(0.45))))
        for index in state.stops.indices { drawStop(index, context) }
        for tram in state.trams { drawTram(tram, paint, context) }
    }

    // MARK: Pontos

    private func drawStop(_ index: Int, _ context: GraphicsContext) {
        let stop = state.stops[index], unit = camera.unit
        let age = Double(state.clock - stop.openedAt) / 60
        // Cresce ao abrir, com um leve exagero.
        let pop = age >= 0.5 ? 1 : max(0.05, 1 + 1.7 * pow(age * 2 - 1, 3) + 0.7 * pow(age * 2 - 1, 2))
        let values = StopValues(stop, clock: state.clock), radius = values.radius * pop
        if state.clock > 60, age < 2.4 {
            let wave = age.truncatingRemainder(dividingBy: 1.2) / 1.2
            context.stroke(camera.circle(stop.position, radius + wave * 1.1), with: .color(Palette.paper.opacity(1 - wave)),
                           lineWidth: 0.09 * unit)
        }
        let served = Double(state.clock - stop.servedAt) / 30
        if served < 1 {
            context.stroke(camera.circle(stop.position, radius + served * 0.45),
                           with: .color(Palette.place(stop.place).opacity(0.7 * (1 - served))), lineWidth: 0.07 * unit)
        }
        if !values.isSettled { values.draw(in: context, camera: camera, pop: pop) }

        if stop.crowding > 0 {
            let center = camera.point(stop.position), ring = (radius + 0.13) * unit
            context.stroke(camera.circle(stop.position, radius + 0.13), with: .color(Palette.danger.opacity(0.25)), lineWidth: 0.15 * unit)
            var arc = Path()
            arc.addArc(center: center, radius: ring, startAngle: .degrees(-90),
                       endAngle: .degrees(-90 + 360 * stop.crowding), clockwise: false)
            context.stroke(arc, with: .color(Palette.danger), style: StrokeStyle(lineWidth: 0.15 * unit, lineCap: .round))
            if stop.crowding > 0.5 {
                // O aviso balança mais depressa perto do fim.
                let bounce = abs(sin(Double(state.clock) / (stop.crowding > 0.8 ? 7 : 12))) * 0.12
                let sign = stop.position + Vector(0, -radius - 0.42 - bounce), size = max(0.24, 8 / unit)
                context.fill(camera.circle(sign, size), with: .color(Palette.danger))
                // Ponto de exclamação em traço: medir texto a cada quadro sairia caro.
                let mark = camera.path([sign - Vector(0, size * 0.55), sign + Vector(0, size * 0.1)])
                context.stroke(mark, with: .color(.white), style: StrokeStyle(lineWidth: size * 0.3 * unit, lineCap: .round))
                context.fill(camera.circle(sign + Vector(0, size * 0.55), size * 0.17), with: .color(.white))
            }
        }
        if index == cursor {
            context.stroke(camera.circle(stop.position, radius + 0.3), with: .color(.accentColor),
                           style: StrokeStyle(lineWidth: max(2, 0.08 * unit), dash: [0.22 * unit, 0.14 * unit]))
        }
    }

    // MARK: Bondes

    private func drawTram(_ tram: Tram, _ paint: Paint, _ context: GraphicsContext) {
        var context = context
        let faded = Double(tram.fading) / 20
        context.opacity = (1 - faded) * (selection == nil || selection == tram.line ? 1 : 0.55)
        if !network.isTrack(tram.from, tram.to, of: tram.line) {
            // O trilho antigo fica até o bonde sair dele.
            context.stroke(network.path(tram.from, tram.to, line: tram.line, state, camera),
                           with: .color(Palette.line(tram.line).opacity(0.35)),
                           style: StrokeStyle(lineWidth: 0.2 * camera.unit, lineCap: .round, dash: [0.3 * camera.unit, 0.3 * camera.unit]))
        }
        let length = state.track(tram.from, tram.to).length
        let head = min(length, tram.travelled + tram.speed * ahead)
        for car in stride(from: tram.trailers, through: 0, by: -1) {
            let spot = spot(of: tram, at: head - Double(car) * Self.coupling)
            let seats = tram.riders.dropFirst(car * Tram.seats).prefix(Tram.seats)
            drawCar(at: spot.place, heading: spot.heading, color: Palette.line(tram.line), riders: seats, isHead: car == 0, paint, context)
        }
    }

    /// Lugar no trecho atual ou, para os reboques, no anterior.
    private func spot(of tram: Tram, at distance: Double) -> (place: Vector, heading: Vector) {
        func shifted(_ from: Int, _ to: Int, _ distance: Double) -> (Vector, Vector) {
            let (place, heading) = state.position(from: from, to: to, at: distance)
            let shift = network.offset(from, to, line: tram.line) * (from <= to ? 1 : -1)
            return (place + Vector(-heading.y, heading.x) * shift, heading)
        }
        // Na volta de uma ponta, o reboque espera na praça em vez de cruzar com o próprio bonde.
        guard distance < 0, tram.previous != tram.to, tram.previous != tram.from else {
            return shifted(tram.from, tram.to, max(0, distance))
        }
        return shifted(tram.previous, tram.from, max(0, state.track(tram.previous, tram.from).length + distance))
    }

    private func drawCar(at place: Vector, heading: Vector, color: Color, riders: ArraySlice<Place>, isHead: Bool,
                         _ paint: Paint, _ context: GraphicsContext) {
        let unit = camera.unit, center = camera.point(place)
        var body = context
        body.translateBy(x: center.x, y: center.y)
        body.rotate(by: .radians(atan2(heading.y, heading.x)))
        let size = CGSize(width: Self.car.width * unit, height: Self.car.height * unit)
        let box = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        body.fill(Path(roundedRect: box.offsetBy(dx: 0, dy: 0.05 * unit), cornerRadius: 0.17 * unit), with: .color(.black.opacity(0.22)))
        body.fill(Path(roundedRect: box, cornerRadius: 0.17 * unit), with: .color(color))
        body.fill(Path(roundedRect: box.insetBy(dx: 0.1 * unit, dy: 0.055 * unit), cornerRadius: 0.1 * unit), with: paint.paper)
        if isHead {
            let lamp = CGRect(x: size.width / 2 - 0.09 * unit, y: -0.1 * unit, width: 0.07 * unit, height: 0.2 * unit)
            body.fill(Path(roundedRect: lamp, cornerRadius: 0.03 * unit), with: .color(Palette.hex(0xFFE08A)))
        }
        // Bancos vazios aparecem como marcas claras.
        var seats = Path()
        for index in riders.count..<Tram.seats {
            let seat = CGRect(x: (0.29 - Double(index / 2) * 0.29 - 0.05) * unit, y: ((index % 2 == 0 ? -0.115 : 0.115) - 0.05) * unit,
                              width: 0.1 * unit, height: 0.1 * unit)
            seats.addEllipse(in: seat)
        }
        body.fill(seats, with: paint.seat)
        // As figuras ficam em pé, seja qual for a direção do bonde.
        let side = Vector(-heading.y, heading.x)
        for (index, rider) in riders.enumerated() {
            let along = heading * (0.29 - Double(index / 2) * 0.29), across = side * (index % 2 == 0 ? -0.115 : 0.115)
            PlaceArt.draw(rider, in: context, center: camera.point(place + along + across), size: 0.225 * unit)
        }
    }
}
