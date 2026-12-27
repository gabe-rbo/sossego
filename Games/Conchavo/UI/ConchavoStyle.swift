import ConchavoRules
import SuiteUI
import SwiftUI

enum ConchavoStyle {
    static let backdrop = Color(light: 0xE9DFD2, dark: 0x211B1E)
    static let panel = Color(light: 0xFBF7F0, dark: 0x2D2629)
    static let paper = Color(light: 0xFFFCF5, dark: 0x3A3135)
    static let back = Color(light: 0x7A2E3E, dark: 0x8A3A4B)
    static let backMark = Color(light: 0xE8C27A, dark: 0xE8C27A)
    static let coin = Color(light: 0xB87A14, dark: 0xF0BF55)

    static func color(_ role: Role) -> Color {
        switch role {
        case .treasurer: Color(light: 0x2F7D4F, dark: 0x78C796)
        case .reporter: Color(light: 0xB23A2E, dark: 0xF08A7C)
        case .lawyer: Color(light: 0x2B5EA8, dark: 0x86B4F2)
        case .trickster: Color(light: 0x8A5A00, dark: 0xE8B453)
        case .seer: Color(light: 0x73419E, dark: 0xC39BEA)
        }
    }
}

/// Um aliado. Sem papel, o verso.
struct AllyCard: View {
    let role: Role?
    let width: CGFloat
    /// Já caiu: fica à vista, apagado.
    var isFallen = false
    var showsPower = false
    var showsName = true

    private var height: CGFloat { width * 1.38 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
        ZStack {
            if let role {
                shape.fill(ConchavoStyle.paper)
                VStack(spacing: width * 0.05) {
                    Image(systemName: role.symbol)
                        .font(.system(size: width * (showsPower ? 0.3 : 0.44)))
                        .foregroundStyle(ConchavoStyle.color(role))
                        .frame(height: width * (showsPower ? 0.36 : 0.5))
                    if width > 72, showsName {
                        Text(role.name)
                            .font(.system(size: max(10, width * 0.13), weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                            .foregroundStyle(ConchavoStyle.color(role))
                        if showsPower {
                            Text(role.power)
                                .font(.system(size: max(10, width * 0.095)))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(width * 0.07)
                shape.strokeBorder(ConchavoStyle.color(role), lineWidth: max(1, width * 0.02))
                if isFallen { Slash().stroke(ConchavoStyle.color(role), lineWidth: max(1.5, width * 0.04)) }
            } else {
                shape.fill(ConchavoStyle.back)
                shape.inset(by: width * 0.08).stroke(ConchavoStyle.backMark.opacity(0.7), lineWidth: max(1, width * 0.02))
                Image(systemName: "person.fill.questionmark")
                    .font(.system(size: width * 0.36))
                    .foregroundStyle(ConchavoStyle.backMark)
            }
        }
        .frame(width: width, height: height)
        .opacity(isFallen ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(role.map { isFallen ? "\($0.name), perdido" : $0.name } ?? "Aliado escondido")
        .help(role.map { "\($0.name). \($0.power)" } ?? "Aliado escondido")
    }
}

private struct Slash: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY - rect.height * 0.1))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: rect.minY + rect.height * 0.1))
        return path
    }
}

struct CoinCount: View {
    let count: Int
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "circle.circle.fill").font(.system(size: size * 0.9)).foregroundStyle(ConchavoStyle.coin)
            Text("\(count)").font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(coins(count))
    }
}

struct ConchavoArtwork: View {
    var body: some View {
        GeometryReader { space in
            let width = space.size.height * 0.46
            ZStack {
                ConchavoStyle.backdrop
                AllyCard(role: .trickster, width: width, showsName: false).rotationEffect(.degrees(-14)).offset(x: -width * 0.85, y: width * 0.08)
                AllyCard(role: .seer, width: width, showsName: false).rotationEffect(.degrees(14)).offset(x: width * 0.85, y: width * 0.08)
                AllyCard(role: nil, width: width).shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
