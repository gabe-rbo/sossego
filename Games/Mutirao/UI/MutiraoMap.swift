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
        let fresh = state.fresh, next = Set(state.threatLayers.prefix(state.nextLayers).joined()), names = names, pawns = pawns(names)
        ZStack(alignment: .topLeading) {
            background.accessibilityHidden(true)
            ForEach(City.all, id: \.self) { city in
                let place = point(city), side = radius * 4.4
                Button { choose(city) } label: {
                    CityMark(
                        city: city, state: state, radius: radius, isOpen: open.contains(city), isSelected: selected == city,
                        isFresh: fresh.contains(city), isNext: next.contains(city))
                        .frame(width: side, height: side)
                        .contentShape(.circle.inset(by: radius * 0.75))
                }
                .buttonStyle(.plain)
                .offset(x: place.x - side / 2, y: place.y - side / 2)
                .accessibilityLabel(label(city))
                .accessibilityHint(open.contains(city) ? "Dá para ir agora" : "")
                .help(label(city))
            }
            labels(names).accessibilityHidden(true).allowsHitTesting(false)
            ForEach(state.places.indices, id: \.self) { seat in
                let spot = pawns[seat], side = radius * 1.9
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

    private var fontSize: CGFloat { max(10, radius * 0.86) }

    /// No mapa baixo os nomes compostos encurtam: "P. Alegre".
    private func shownName(_ city: City) -> String {
        let parts = city.name.split(separator: " ")
        guard size.height < size.width * 0.75, size.height < 400, parts.count == 2 else { return city.name }
        return "\(parts[0].prefix(1)). \(parts[1])"
    }

    /// Onde fica o nome de cada cidade: embaixo dela, ou em outro lado quando ali cobriria uma vizinha. Só depende do tamanho do mapa.
    private var names: [CGRect] {
        let points = City.all.map(point), height = fontSize * 1.15
        // A cidade e a fileira de casos embaixo dela.
        let marks = points.map { CGRect(x: $0.x - radius * 0.9, y: $0.y - radius * 0.9, width: radius * 1.8, height: radius * 2.4) }
        let choices = points.indices.map { index in
            let place = points[index], width = CGFloat(shownName(City.all[index]).count) * fontSize * 0.57 + 2, left = -width - radius, right = radius
            let spots: [(CGFloat, CGFloat)] = [
                (-width / 2, radius * 1.5), (-width / 2, -radius - height), (right, -height / 2), (left, -height / 2),
                (right, radius * 0.5), (left, radius * 0.5), (right, -radius - height * 0.4), (left, -radius - height * 0.4),
                (-width * 0.2, radius * 1.5), (-width * 0.8, radius * 1.5), (-width * 0.2, -radius - height), (-width * 0.8, -radius - height),
            ]
            return spots.map { CGRect(x: place.x + $0.0, y: place.y + $0.1, width: width, height: height) }
        }
        func shared(_ a: CGRect, _ b: CGRect) -> CGFloat {
            max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX)) * max(0, min(a.maxY, b.maxY) - max(a.minY, b.minY))
        }
        func distance(_ a: CGRect, _ b: CGPoint) -> CGFloat {
            hypot(max(0, a.minX - b.x, b.x - a.maxX), max(0, a.minY - b.y, b.y - a.maxY))
        }
        let area = CGRect(origin: .zero, size: size)
        // O que cada lugar cobre das cidades não muda, e pesa mais que um nome tocar outro; entre os nomes, cada um se ajeita algumas vezes.
        let fixed = choices.enumerated().map { city, spots in
            spots.enumerated().map { index, spot -> CGFloat in
                // Mais perto de outra cidade que da sua, o nome engana.
                let own = distance(spot, points[city]), isNearer = points.indices.contains { $0 != city && distance(spot, points[$0]) < own }
                return marks.reduce(index == 0 ? 0 : 3 + CGFloat(index)) { $0 + shared($1, spot) * 2 } + (spot.width * spot.height - shared(area, spot)) * 4 + (isNearer ? 80 : 0)
            }
        }
        var found = choices.map { $0[0] }
        for _ in 0..<10 {
            var isSettled = true
            for index in found.indices {
                var best = found[index], least = CGFloat.infinity
                for (spot, cost) in zip(choices[index], fixed[index]) {
                    var cost = cost
                    for other in found.indices where other != index { cost += shared(found[other], spot) }
                    if cost < least { (best, least) = (spot, cost) }
                }
                if best != found[index] { (found[index], isSettled) = (best, false) }
            }
            if isSettled { break }
        }
        return found
    }

    /// O centro da peça de cada lugar. As de uma mesma cidade ficam juntas, em cima dela ou no lado que cobre menos nomes.
    private func pawns(_ names: [CGRect]) -> [CGPoint] {
        var spots = Array(repeating: CGPoint.zero, count: state.players)
        let side = radius * 1.9, step = radius * 1.75
        for city in Set(state.places) {
            let seats = state.places.indices.filter { state.places[$0] == city }, center = point(city)
            // Três ou quatro juntas formam duas fileiras.
            let columns = min(2, seats.count), rows = (seats.count + 1) / 2
            let width = step * CGFloat(columns - 1) + side, height = step * CGFloat(rows - 1) + side, beside = width / 2 + radius * 0.6
            var best = CGRect.zero, least = CGFloat.infinity
            for (x, y) in [(0, -1.5), (beside, -1), (-beside, -1), (beside + radius * 0.5, 0), (-beside - radius * 0.5, 0), (beside, 1), (-beside, 1)] as [(CGFloat, CGFloat)] {
                var group = CGRect(x: center.x + x - width / 2, y: center.y + y * radius + (y < 0 ? side / 2 - height : y > 0 ? -side / 2 : -height / 2), width: width, height: height)
                group.origin.x = min(max(0, group.minX), size.width - width)
                group.origin.y = max(0, group.minY)
                var covered = names.reduce(0) { sum, name in
                    let shared = name.intersection(group)
                    return shared.isNull ? sum : sum + shared.width * shared.height
                }
                // Outra cidade embaixo da peça também atrapalha, e o posto fica à esquerda.
                covered += City.all.reduce(0) { $1 != city && group.contains(point($1)) ? $0 + radius * radius : $0 }
                if x < 0, state.hasPost(city) { covered += radius * radius }
                if covered < least - 1 { (best, least) = (group, covered) }
            }
            for (index, seat) in seats.enumerated() {
                spots[seat] = CGPoint(x: best.minX + side / 2 + step * CGFloat(index % columns), y: best.minY + side / 2 + step * CGFloat(index / columns))
            }
        }
        return spots
    }

    /// Os nomes ficam por cima de todas as cidades, com um contorno da cor da terra.
    private func labels(_ names: [CGRect]) -> some View {
        ForEach(City.all, id: \.self) { city in
            Text(shownName(city))
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize()
                .shadow(color: MutiraoStyle.land, radius: 0.6)
                .shadow(color: MutiraoStyle.land, radius: 0.6)
                .shadow(color: MutiraoStyle.land, radius: 1)
                .position(x: names[city.rawValue].midX, y: names[city.rawValue].midY)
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
