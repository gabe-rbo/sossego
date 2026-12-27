import CoroaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O mapa em volta do grupo.
struct MapView: View {
    let state: CoroaState
    let walker: Walker
    let onTap: (GridPoint) -> Void

    var body: some View {
        GeometryReader { proxy in
            let unit = min(54, max(32, floor(min(proxy.size.width / 13, proxy.size.height / 9))))
            // O relógio só anda durante um passo.
            TimelineView(.animation(paused: !walker.isWalking)) { timeline in
                let progress = walker.startedAt.map { min(1, max(0, timeline.date.timeIntervalSince($0) / Walker.pace)) } ?? 1
                let points = positions(progress)
                let camera = camera(on: points[0], unit: unit, in: proxy.size)
                ZStack(alignment: .topLeading) {
                    ForEach(chunks(camera, unit: unit, in: proxy.size), id: \.self) { origin in
                        MapChunk(place: state.spot.place, origin: origin, unit: unit, progress: state.marks.count + state.party.count,
                                 state: state, listener: listener)
                            .equatable()
                            .offset(x: (CGFloat(origin.column) - 1 - camera.x) * unit, y: (CGFloat(origin.row) - 1 - camera.y) * unit)
                    }
                    // De trás para a frente, com o líder por cima.
                    // Quem ainda está na mesma casa que ele não aparece.
                    ForEach(state.party.indices.reversed().filter { $0 == 0 || points[$0] != points[0] }, id: \.self) { index in
                        Walking(look: .hero(state.party[index].kind), facing: facing(index),
                                step: walker.isWalking ? (progress < 0.5 ? 1 + (walker.stride + index) % 2 : 0) : 0, unit: unit)
                            .equatable()
                            .offset(x: (points[index].x - camera.x - 0.5) * unit, y: (points[index].y - camera.y - 0.5) * unit)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
            .background(outside)
            .contentShape(.rect)
            .onTapGesture { location in
                let camera = camera(on: positions(1)[0], unit: unit, in: proxy.size)
                onTap(GridPoint(Int(floor(location.y / unit + camera.y)), Int(floor(location.x / unit + camera.x))))
            }
        }
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.allowsDirectInteraction)
    }

    private var outside: Color {
        switch state.spot.place.look {
        case .field: Color(light: 0x8CC3E3, dark: 0x23506E)
        case .town: Color(light: 0x9CC26D, dark: 0x3C5430)
        case .ruins: Color(light: 0x6E7A5E, dark: 0x272C22)
        case .cave: Color(light: 0x5F5348, dark: 0x221D19)
        case .tower: Color(light: 0x566B80, dark: 0x1C252E)
        case .castle: Color(light: 0x4C3F5E, dark: 0x19141F)
        }
    }

    private var listener: GridPoint? {
        let front = state.spot.point.moved(state.facing)
        guard state.scene != .field, case .person = state.thing(at: front) else { return nil }
        return front
    }

    private var label: String {
        let front = state.spot.point.moved(state.facing)
        let ahead = switch state.thing(at: front) {
        case .person(let person): "À frente, \(person.name)."
        case .chest: state.isSolved(front) ? "À frente, um baú aberto." : "À frente, um baú."
        case .lever: "À frente, uma alavanca."
        case .gate: "À frente, uma grade."
        case .spring: "À frente, uma fonte."
        case .boss(let boss): "À frente, \(boss.name)."
        case .barrier: "O caminho à frente está fechado."
        case .passage(let place, _): "À frente, a passagem para \(place.name)."
        case nil: state.isBlocked(front) ? "À frente, parede." : "Caminho livre à frente."
        }
        return "\(state.spot.place.name), linha \(state.spot.point.row + 1), coluna \(state.spot.point.column + 1). \(ahead)"
    }

    /// O centro de cada um do grupo, em casas.
    private func positions(_ progress: Double) -> [CGPoint] {
        state.party.indices.map { index in
            // Antes do primeiro passo num mapa, o rastro é de outro lugar.
            guard walker.trail.first == state.spot.point, walker.trail.indices.contains(index) else {
                return CGPoint(x: Double(state.spot.point.column) + 0.5, y: Double(state.spot.point.row) + 0.5)
            }
            let (a, b) = (walker.from[index], walker.trail[index])
            return CGPoint(x: Double(a.column) + Double(b.column - a.column) * progress + 0.5,
                           y: Double(a.row) + Double(b.row - a.row) * progress + 0.5)
        }
    }

    private func facing(_ index: Int) -> GridDirection {
        guard index > 0, walker.trail.first == state.spot.point, walker.trail.indices.contains(index) else { return state.facing }
        let (here, ahead) = (walker.trail[index], walker.trail[index - 1])
        return GridDirection.allCases.first { here.moved($0) == ahead } ?? state.facing
    }

    /// O canto do que se vê, em casas. Não passa da beira do mapa; um mapa pequeno fica no meio.
    private func camera(on hero: CGPoint, unit: CGFloat, in size: CGSize) -> CGPoint {
        func corner(_ center: CGFloat, _ view: CGFloat, _ total: Int) -> CGFloat {
            let total = CGFloat(total)
            return total <= view ? (total - view) / 2 : min(max(0, center - view / 2), total - view)
        }
        let chart = state.chart.size
        return CGPoint(x: corner(hero.x, size.width / unit, chart.columns), y: corner(hero.y, size.height / unit, chart.rows))
    }

    private func chunks(_ camera: CGPoint, unit: CGFloat, in size: CGSize) -> [GridPoint] {
        let side = MapChunk.side, chart = state.chart.size
        func range(_ start: CGFloat, _ view: CGFloat, _ total: Int) -> [Int] {
            let first = max(0, Int(floor(start - 1)) / side), last = min((total - 1) / side, Int(start + view + 1) / side)
            return first <= last ? (first...last).map { $0 * side } : []
        }
        let columns = range(camera.x, size.width / unit, chart.columns)
        return range(camera.y, size.height / unit, chart.rows).flatMap { row in columns.map { GridPoint(row, $0) } }
    }
}

/// Um do grupo andando. Só muda de desenho quando troca o pé.
private struct Walking: View, Equatable {
    let look: Person.Look
    let facing: GridDirection
    let step: Int
    let unit: CGFloat

    var body: some View {
        // Sobra em cima e dos lados para chapéus.
        Canvas { context, _ in
            var pen = Pen(context: context, unit: unit)
            pen.context.translateBy(x: unit, y: unit)
            PeopleArt.draw(look, facing: facing, step: step, with: pen)
        }
        .frame(width: unit * 2, height: unit * 2)
        .offset(x: -unit / 2, y: -unit / 2 - unit * 0.08)
        .allowsHitTesting(false)
    }

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.facing == b.facing && a.step == b.step && a.unit == b.unit && a.look == b.look
    }
}
