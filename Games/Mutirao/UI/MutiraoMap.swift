import MutiraoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O contorno da terra, no mesmo esquema das cidades.
struct MutiraoLand: Shape {
    let inset: CGFloat

    private static let outline: [(Double, Double)] = [
        (22, -3), (31, -2), (38, 7), (50, -1), (61, 1), (72, 6), (84, 7), (95, 9), (103, 21), (104, 38), (104, 53), (97, 63), (93, 71),
        (90, 82), (89, 92), (79, 99), (74, 106), (71, 111), (69, 118), (55, 125), (44, 123), (31, 119), (29, 108), (31, 95), (30, 87),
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
    @State private var layout = LayoutCache.last

    var body: some View {
        let step = LayoutCache.step(size)
        ZStack {
            MutiraoStyle.sea
            if let layout {
                // Enquanto a janela muda de tamanho, o mapa anterior acompanha; o novo entra assim que a conta acaba.
                let fit = layout.width == step.width && layout.height == step.height
                    ? 1 : min(size.width / layout.width, size.height / layout.height)
                map(layout).scaleEffect(fit)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
        .task(id: step) {
            guard layout.map({ $0.width != step.width || $0.height != step.height }) ?? true else { return }
            let widths = LayoutCache.widths
            let next = await offMain { MutiraoLayout(width: step.width, height: step.height) { widths[$0] ?? 60 } }
            guard !Task.isCancelled else { return }
            LayoutCache.last = next
            layout = next
        }
    }

    private func map(_ layout: MutiraoLayout) -> some View {
        let fresh = state.fresh, next = Set(state.threatLayers.prefix(state.nextLayers).joined())
        let pawns = layout.pawns(state.places), radius = layout.radius
        return ZStack(alignment: .topLeading) {
            background(layout, pawns).accessibilityHidden(true)
            ForEach(City.all, id: \.self) { city in
                let place = layout.points[city.rawValue], side = radius * 4.4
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
            names(layout).accessibilityHidden(true).allowsHitTesting(false)
            ForEach(state.places.indices, id: \.self) { seat in
                let side = pawns[seat].side
                RoleBadge(role: state.roles[seat], size: side, isMine: seat == state.hero)
                    .offset(x: pawns[seat].x - side / 2, y: pawns[seat].y - side / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: state.places)
        }
        .frame(width: layout.width, height: layout.height)
    }

    /// Os nomes ficam por cima das ligações, com um contorno da cor da terra.
    private func names(_ layout: MutiraoLayout) -> some View {
        ForEach(City.all, id: \.self) { city in
            let box = layout.boxes[city.rawValue]
            Text(layout.names[city.rawValue])
                .font(.system(size: layout.fontSize, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize()
                .shadow(color: MutiraoStyle.land, radius: 0.6)
                .shadow(color: MutiraoStyle.land, radius: 0.6)
                .shadow(color: MutiraoStyle.land, radius: 1)
                .position(x: box.midX, y: box.midY)
        }
    }

    private func background(_ layout: MutiraoLayout, _ pawns: [MutiraoLayout.Pawn]) -> some View {
        let points = layout.points.map { CGPoint(x: $0.x, y: $0.y) }, radius = layout.radius, margin = layout.margin
        // A peça que ficou longe da cidade ganha um traço até ela.
        let far = layout.leads(state.places, pawns).map { (CGPoint(x: $0.from.x, y: $0.from.y), CGPoint(x: $0.pawn.x, y: $0.pawn.y)) }
        return Canvas { context, size in
            let area = CGRect(x: margin.x, y: margin.y, width: size.width - 2 * margin.x, height: size.height - 2 * margin.y - radius)
            let land = MutiraoLand(inset: 0).path(in: area)
            context.fill(land, with: .color(MutiraoStyle.land))
            context.stroke(land, with: .color(MutiraoStyle.shore), lineWidth: 1.5)
            var roads = Path(), leads = Path()
            for link in Atlas.links {
                roads.move(to: points[link.0.rawValue])
                roads.addLine(to: points[link.1.rawValue])
            }
            context.stroke(roads, with: .color(MutiraoStyle.road), lineWidth: 1.5)
            for (home, pawn) in far {
                leads.move(to: home)
                leads.addLine(to: pawn)
            }
            context.stroke(leads, with: .color(Theme.ink), lineWidth: 1.5)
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

/// O último mapa medido. O tamanho anda em passos, para a janela não medir tudo de novo a cada ponto que muda.
@MainActor private enum LayoutCache {
    static var last: MutiraoLayout?
    /// A largura de cada nome na letra do mapa.
    static let widths = Dictionary(
        uniqueKeysWithValues: Set(City.all.flatMap { [$0.name, $0.shortName] }).map { ($0, Double(textSize($0, size: 10, weight: .semibold).width)) })

    static func step(_ size: CGSize) -> CGSize {
        CGSize(width: max(240, (size.width / 6).rounded(.down) * 6), height: max(150, (size.height / 6).rounded(.down) * 6))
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
                Image(systemName: "house.fill").font(.system(size: radius * (city.disease == .purple || city.disease == .green ? 0.95 : 0.75), weight: .bold))
                    .foregroundStyle(MutiraoStyle.panel)
                    .offset(y: city.disease == .yellow ? radius * 0.2 : 0)
            }
            cases.offset(y: radius * 1.16)
        }
    }

    /// Cabem sempre na largura da cidade: quando são muitos, ficam uns sobre os outros.
    private var cases: some View {
        let all = Disease.allCases.flatMap { Array(repeating: $0, count: state.cases($0, in: city)) }
        let side = radius * 0.72, step = min(radius * 0.74, (radius * 2.2 - side) / CGFloat(max(1, all.count - 1)))
        return HStack(spacing: step - side) {
            ForEach(Array(all.enumerated()), id: \.offset) { _, disease in
                Mark(disease: disease).fill(MutiraoStyle.color(disease))
                    .overlay { Mark(disease: disease).stroke(MutiraoStyle.panel, lineWidth: 0.8) }
                    .frame(width: side, height: side)
            }
        }
        .frame(height: side)
    }
}
