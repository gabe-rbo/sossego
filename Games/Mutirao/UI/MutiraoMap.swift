import MutiraoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O contorno da terra, no mesmo esquema das cidades.
struct MutiraoLand: Shape {
    let inset: CGFloat

    private static let outline: [(Double, Double)] = [
        (22, -3), (31, -2), (38, 7), (50, -1), (61, 1), (72, 6), (84, 7), (95, 9), (103, 21), (104, 38), (102, 51), (95, 62), (91, 70),
        (90, 82), (89, 92), (79, 99), (74, 106), (67, 111), (66, 118), (55, 125), (44, 123), (31, 119), (29, 108), (31, 95), (30, 87),
        (23, 76), (19, 66), (17, 55), (3, 50), (-3, 38), (-3, 22), (9, 13),
    ]

    func path(in rect: CGRect) -> Path {
        let area = rect.insetBy(dx: inset, dy: inset)
        let points = Self.outline.map { CGPoint(x: area.minX + area.width * $0.0 / 100, y: area.minY + area.height * $0.1 / 122) }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var path = Path()
        path.move(to: middle(points.last!, points[0]))
        for index in points.indices { path.addQuadCurve(to: middle(points[index], points[(index + 1) % points.count]), control: points[index]) }
        path.closeSubpath()
        return path
    }
}

struct MutiraoMap: View {
    let state: MutiraoRules.State
    let size: CGSize
    /// Cidades a que dá para ir agora com uma ação e sem gastar carta, ou que servem para a ajuda escolhida.
    let open: Set<City>
    let selected: City?
    let choose: (City) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Metade do tamanho de uma cidade.
    private var radius: CGFloat { min(12, max(7.5, min(size.width / 54, size.height / 44))) }
    private var margin: CGSize { CGSize(width: radius * 2.6, height: radius * 1.9) }

    private func point(_ city: City) -> CGPoint {
        CGPoint(x: margin.width + (size.width - 2 * margin.width) * city.position.x,
                y: margin.height + (size.height - 2 * margin.height - radius) * city.position.y)
    }

    var body: some View {
        let fresh = state.fresh, top = Set(state.isCalm ? [] : state.threatLayers.first ?? [])
        ZStack(alignment: .topLeading) {
            background.accessibilityHidden(true)
            ForEach(City.all, id: \.self) { city in
                let place = point(city), side = radius * 4.4
                Button { choose(city) } label: {
                    CityMark(
                        city: city, state: state, radius: radius, isOpen: open.contains(city), isSelected: selected == city,
                        isFresh: fresh.contains(city), isNext: top.contains(city))
                        .frame(width: side, height: side)
                        .contentShape(.circle.inset(by: radius * 0.75))
                }
                .buttonStyle(.plain)
                .offset(x: place.x - side / 2, y: place.y - side / 2)
                .accessibilityLabel(label(city))
                .accessibilityHint(open.contains(city) ? "Dá para ir agora" : "")
                .help(label(city))
            }
            names.accessibilityHidden(true).allowsHitTesting(false)
            ForEach(state.places.indices, id: \.self) { seat in
                let spot = pawn(seat), side = radius * 1.9
                RoleBadge(role: state.roles[seat], size: side, isMine: seat == state.hero)
                    .offset(x: spot.x - side / 2, y: spot.y - side / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(seat == state.hero ? 1 : 0)
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: state.places)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
    }

    /// As peças ficam em cima da cidade, lado a lado.
    private func pawn(_ seat: Int) -> CGPoint {
        let city = state.places[seat], center = point(city)
        let together = state.places.indices.filter { state.places[$0] == city }, index = together.firstIndex(of: seat)!
        return CGPoint(x: center.x + (CGFloat(index) - CGFloat(together.count - 1) / 2) * radius * 1.75, y: max(radius, center.y - radius * 1.5))
    }

    /// Os nomes ficam por cima de todas as cidades, com um contorno da cor da terra. Sem casos, o nome sobe para o lugar deles.
    private var names: some View {
        ForEach(City.all, id: \.self) { city in
            let isWell = Disease.allCases.allSatisfy { state.cases($0, in: city) == 0 }, place = point(city)
            Text(city.name)
                .font(.system(size: max(7.5, radius * 0.86), weight: .semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize()
                .shadow(color: MutiraoStyle.land, radius: 0.6)
                .shadow(color: MutiraoStyle.land, radius: 0.6)
                .shadow(color: MutiraoStyle.land, radius: 1)
                .position(x: place.x, y: place.y + radius * (isWell ? 1.55 : 2.05))
        }
    }

    private var background: some View {
        let points = City.all.map(point), radius = radius, margin = margin
        return Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MutiraoStyle.sea))
            var area = CGRect(origin: .zero, size: size).insetBy(dx: margin.width, dy: margin.height)
            area.size.height -= radius
            let land = MutiraoLand(inset: 0).path(in: area)
            context.fill(land, with: .color(MutiraoStyle.land))
            context.stroke(land, with: .color(MutiraoStyle.shore), lineWidth: 1.5)
            var roads = Path()
            for link in Atlas.links {
                roads.move(to: points[link.0.rawValue])
                roads.addLine(to: points[link.1.rawValue])
            }
            context.stroke(roads, with: .color(MutiraoStyle.road), lineWidth: 1.5)
        }
    }

    private func label(_ city: City) -> String {
        var parts = [city.name]
        for disease in Disease.allCases where state.cases(disease, in: city) > 0 {
            parts.append("\(quantity(state.cases(disease, in: city), "caso", "casos")) de \(disease.name)")
        }
        if state.hasPost(city) { parts.append("posto") }
        let here = state.places.indices.filter { state.places[$0] == city }.map(state.name)
        return (parts + here).joined(separator: ", ")
    }
}

/// Uma cidade: a forma da doença dela e os casos embaixo.
private struct CityMark: View {
    let city: City
    let state: MutiraoRules.State
    let radius: CGFloat
    let isOpen: Bool
    let isSelected: Bool
    let isFresh: Bool
    /// Pode sair no próximo contágio.
    let isNext: Bool

    var body: some View {
        let isFull = state.cases(city.disease, in: city) == 3 && !state.isProtected(city, from: city.disease)
        ZStack {
            if isFull {
                Circle().stroke(MutiraoStyle.danger, style: StrokeStyle(lineWidth: isNext ? 3 : 1.5, dash: isNext ? [] : [3, 3])).frame(width: radius * 2.9, height: radius * 2.9)
            }
            if isFresh { Circle().fill(MutiraoStyle.danger.opacity(0.28)).frame(width: radius * 2.9, height: radius * 2.9) }
            if isOpen { Circle().fill(Theme.selection.opacity(0.35)).frame(width: radius * 2.6, height: radius * 2.6) }
            Mark(disease: city.disease).fill(MutiraoStyle.color(city.disease)).frame(width: radius * 1.6, height: radius * 1.6)
            if isSelected { Circle().stroke(Theme.selection, lineWidth: 3).frame(width: radius * 3.2, height: radius * 3.2) }
            if state.hasPost(city) {
                Image(systemName: "house.fill").font(.system(size: radius * 0.9)).foregroundStyle(MutiraoStyle.post)
                    .padding(1)
                    .background(MutiraoStyle.panel, in: .rect(cornerRadius: 3))
                    .offset(x: -radius * 1.4, y: -radius * 0.5)
            }
            cases.offset(y: radius * 1.16)
        }
    }

    private var cases: some View {
        HStack(spacing: 1) {
            ForEach(Disease.allCases, id: \.self) { disease in
                ForEach(0..<state.cases(disease, in: city), id: \.self) { _ in
                    Mark(disease: disease).fill(MutiraoStyle.color(disease))
                        .overlay { Mark(disease: disease).stroke(MutiraoStyle.panel, lineWidth: 0.8) }
                        .frame(width: radius * 0.72, height: radius * 0.72)
                }
            }
        }
        .frame(height: radius * 0.72)
    }
}
