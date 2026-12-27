import MutiraoRules
import SuiteUI
import SwiftUI

enum MutiraoStyle {
    static let sea = Color(light: 0xCFE2EC, dark: 0x15222B)
    static let land = Color(light: 0xF4EFE1, dark: 0x2A302F)
    static let shore = Color(light: 0xD3C9AE, dark: 0x47504D)
    static let road = Color(light: 0xB3A88C, dark: 0x5E6965)
    static let panel = Color(light: 0xFBFAF5, dark: 0x233039)
    static let paper = Color(light: 0xFFFFFF, dark: 0x30404A)
    static let danger = Color(light: 0xD0342C, dark: 0xFF7A6B)
    static let post = Color(light: 0x2A3037, dark: 0xF1F3F4)
    static let aid = Color(light: 0x5B5F66, dark: 0xCDD2D7)

    static func color(_ disease: Disease) -> Color {
        switch disease {
        case .green: Color(light: 0x2C8148, dark: 0x73CC8D)
        case .yellow: Color(light: 0xB07A00, dark: 0xF1C24B)
        case .purple: Color(light: 0x7A44A6, dark: 0xC79BEE)
        case .blue: Color(light: 0x2465B5, dark: 0x82B6F7)
        }
    }

    static func color(_ card: Card) -> Color { card.disease.map(color) ?? aid }
}

/// Cada doença tem uma forma além da cor: círculo, triângulo, quadrado e losango.
struct Mark: Shape {
    let disease: Disease

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height), box = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        var path = Path()
        switch disease {
        case .green: path.addEllipse(in: box)
        case .yellow:
            path.addLines([CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY - side * 0.08), CGPoint(x: box.minX, y: box.maxY - side * 0.08)])
            path.closeSubpath()
        case .purple: path.addRect(box.insetBy(dx: side * 0.07, dy: side * 0.07))
        case .blue:
            path.addLines([CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: box.midY), CGPoint(x: box.midX, y: box.maxY), CGPoint(x: box.minX, y: box.midY)])
            path.closeSubpath()
        }
        return path
    }
}

struct CardChip: View {
    let card: Card
    var isBig = false
    var isOn = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isBig ? 7 : 5, style: .continuous), size: CGFloat = isBig ? 12 : 10.5
        HStack(spacing: 3) {
            if let disease = card.disease {
                Mark(disease: disease).fill(MutiraoStyle.color(disease)).frame(width: size - 2, height: size - 2)
            } else if let aid = card.aid {
                Image(systemName: aid.symbol).font(.system(size: size - 1)).foregroundStyle(MutiraoStyle.aid)
            }
            Text(card.name).font(.system(size: size, weight: isBig ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, isBig ? 6 : 4)
        .frame(height: isBig ? 26 : 18)
        .background(MutiraoStyle.paper, in: shape)
        .overlay { shape.strokeBorder(isOn ? Theme.selection : MutiraoStyle.color(card).opacity(0.65), lineWidth: isOn ? 2.5 : 1) }
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.disease.map { "\(card.name), \($0.name)" } ?? card.name)
        .help(card.aid.map { "\($0.name). \($0.power)" } ?? "\(card.name), \(card.disease?.name ?? "")")
    }
}

struct RoleBadge: View {
    let role: Role
    let size: CGFloat
    var isMine = false

    var body: some View {
        Image(systemName: role.symbol)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(isMine ? MutiraoStyle.panel : Theme.ink)
            .frame(width: size, height: size)
            .background(isMine ? Theme.ink : MutiraoStyle.panel, in: .circle)
            .overlay { Circle().strokeBorder(isMine ? MutiraoStyle.panel : Theme.ink, lineWidth: max(1, size * 0.07)) }
    }
}

struct KeyMark: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key).font(.caption).opacity(0.65).accessibilityHidden(true)
    }
}

/// Itens lado a lado que passam para a linha de baixo quando não cabem.
struct Wrap: Layout {
    var spacing: CGFloat = 4
    var isCentered = false

    private func rows(_ width: CGFloat, _ sizes: [CGSize]) -> [Range<Int>] {
        var rows: [Range<Int>] = [], start = 0, used: CGFloat = 0
        for index in sizes.indices {
            let next = used == 0 ? sizes[index].width : used + spacing + sizes[index].width
            if next > width + 0.5, index > start {
                rows.append(start..<index)
                (start, used) = (index, sizes[index].width)
            } else { used = next }
        }
        if start < sizes.count { rows.append(start..<sizes.count) }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }, width = proposal.width ?? .infinity
        let rows = rows(width, sizes)
        let height = rows.reduce(0) { $0 + sizes[$1].map(\.height).max()! } + CGFloat(max(0, rows.count - 1)) * spacing
        let widest = rows.map { row in sizes[row].reduce(0) { $0 + $1.width } + CGFloat(row.count - 1) * spacing }.max() ?? 0
        return CGSize(width: isCentered && width.isFinite ? width : min(widest, width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY
        for row in rows(bounds.width, sizes) {
            let total = sizes[row].reduce(0) { $0 + $1.width } + CGFloat(row.count - 1) * spacing, height = sizes[row].map(\.height).max()!
            var x = isCentered ? bounds.midX - total / 2 : bounds.minX
            for index in row {
                let size = CGSize(width: min(sizes[index].width, bounds.width), height: sizes[index].height)
                subviews[index].place(at: CGPoint(x: x, y: y + (height - size.height) / 2), proposal: ProposedViewSize(size))
                x += sizes[index].width + spacing
            }
            y += height + spacing
        }
    }
}

struct MutiraoArtwork: View {
    var body: some View {
        GeometryReader { space in
            let size = space.size
            ZStack {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MutiraoStyle.sea))
                    let land = CGRect(x: size.width * 0.08, y: size.height * 0.02, width: size.width * 0.86, height: size.height * 1.25)
                    context.fill(MutiraoLand(inset: 0).path(in: land), with: .color(MutiraoStyle.land))
                    let points = [(0.2, 0.3), (0.42, 0.17), (0.7, 0.2), (0.86, 0.42), (0.36, 0.82), (0.66, 0.84)]
                        .map { CGPoint(x: size.width * $0.0, y: size.height * $0.1) }
                    var roads = Path()
                    for (a, b) in [(0, 1), (1, 2), (2, 3), (0, 4), (4, 5), (3, 5), (1, 4), (2, 5)] {
                        roads.move(to: points[a])
                        roads.addLine(to: points[b])
                    }
                    context.stroke(roads, with: .color(MutiraoStyle.road), lineWidth: 3)
                    for (index, point) in points.enumerated() {
                        let disease = [Disease.green, .green, .yellow, .yellow, .purple, .blue][index], side = size.height * 0.17
                        let box = CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
                        context.fill(Mark(disease: disease).path(in: box), with: .color(MutiraoStyle.color(disease)))
                        context.stroke(Mark(disease: disease).path(in: box), with: .color(MutiraoStyle.panel), lineWidth: 2)
                    }
                }
                HStack(spacing: size.height * 0.03) {
                    ForEach([Role.nurse, .driver, .researcher], id: \.self) { RoleBadge(role: $0, size: size.height * 0.24, isMine: $0 == .driver) }
                }
                .offset(x: size.width * 0.02, y: size.height * 0.02)
            }
        }
        .accessibilityHidden(true)
    }
}
