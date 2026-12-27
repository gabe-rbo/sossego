import CorreioRules
import SuiteUI
import SwiftUI

enum CorreioStyle {
    static let backdrop = Color(light: 0xF1DFC6, dark: 0x1D1C2B)
    static let panel = Color(light: 0xFFF9EE, dark: 0x2A2839)
    static let paper = Color(light: 0xFFFDF7, dark: 0x37344A)
    static let back = Color(light: 0xC6463F, dark: 0xA83C3C)
    static let backMark = Color(light: 0xFFE9C7, dark: 0xFFE3B8)
    static let heart = Color(light: 0xC8323C, dark: 0xFF7F85)
    static let flags = [
        Color(light: 0xD33A2C, dark: 0xD9584A), Color(light: 0xF0B429, dark: 0xE0AE3C),
        Color(light: 0x2F7DB8, dark: 0x4B93CC), Color(light: 0x3E9155, dark: 0x55A56C),
    ]

    static func color(_ guest: Guest) -> Color {
        switch guest {
        case .gossip: Color(light: 0x8A4B08, dark: 0xF0B36A)
        case .neighbor: Color(light: 0x2A6F77, dark: 0x79CAD3)
        case .bully: Color(light: 0xA5352B, dark: 0xF58E82)
        case .godmother: Color(light: 0x6A4BA3, dark: 0xBFA4F2)
        case .dancer: Color(light: 0x2D7A3E, dark: 0x82CE92)
        case .courier: Color(light: 0x2A5DA8, dark: 0x8AB6F5)
        case .bride: Color(light: 0xA33A7C, dark: 0xF09BD0)
        case .crush: Color(light: 0xC8323C, dark: 0xFF7F85)
        }
    }
}

/// Uma carta. Sem personagem, o verso: um envelope fechado com um coração.
struct NoteCard: View {
    let guest: Guest?
    let width: CGFloat
    var showsPower = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.09, style: .continuous)
        ZStack {
            if let guest {
                shape.fill(CorreioStyle.paper)
                VStack(spacing: width * 0.04) {
                    Image(systemName: guest.symbol)
                        .font(.system(size: width * (showsPower ? 0.32 : 0.42)))
                        .foregroundStyle(CorreioStyle.color(guest))
                        .frame(height: width * (showsPower ? 0.4 : 0.55))
                    if showsPower {
                        Text(guest.name)
                            .font(.system(size: max(10, width * 0.115), weight: .bold, design: .rounded))
                            .foregroundStyle(CorreioStyle.color(guest))
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                        Text(guest.power)
                            .font(.system(size: max(10, width * 0.085)))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, width * 0.06)
                .offset(y: width * (showsPower ? 0.08 : 0.12))
                Text("\(guest.rawValue)")
                    .font(.system(size: width * (showsPower ? 0.18 : 0.34), weight: .heavy, design: .rounded))
                    .foregroundStyle(CorreioStyle.color(guest))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, width * 0.09)
                    .padding(.top, width * 0.03)
                shape.strokeBorder(CorreioStyle.color(guest), lineWidth: max(1, width * 0.018))
            } else {
                shape.fill(CorreioStyle.back)
                Flap().stroke(CorreioStyle.backMark.opacity(0.8), lineWidth: max(1, width * 0.025))
                Image(systemName: "heart.fill").font(.system(size: width * 0.3)).foregroundStyle(CorreioStyle.backMark)
            }
        }
        .frame(width: width, height: width * 1.4)
        .clipShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(guest.map { "\($0.rawValue), \($0.name)" } ?? "Carta fechada")
        .help(guest.map { "\($0.rawValue), \($0.name). \($0.power)" } ?? "Carta fechada")
    }
}

private struct Flap: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

/// Rodadas vencidas, em corações.
struct Hearts: View {
    let count: Int
    let goal: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<goal, id: \.self) { index in
                Image(systemName: index < count ? "heart.fill" : "heart")
                    .foregroundStyle(index < count ? CorreioStyle.heart : Theme.faintInk)
            }
        }
        .font(.system(size: goal > 5 ? 9 : 11))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "1 rodada vencida de \(goal)" : "\(count) rodadas vencidas de \(goal)")
        .help("Rodadas vencidas, de \(goal)")
    }
}

/// Um cordão de bandeirinhas de festa junina.
struct Bunting: View {
    var body: some View {
        Canvas { context, size in
            let count = max(6, Int(size.width / 30)), step = size.width / CGFloat(count)
            func height(_ x: CGFloat) -> CGFloat {
                let t = x / size.width
                return 2 + size.height * 0.45 * 4 * t * (1 - t)
            }
            var rope = Path()
            rope.move(to: CGPoint(x: 0, y: 2))
            for x in stride(from: 0, through: size.width, by: 6) { rope.addLine(to: CGPoint(x: x, y: height(x))) }
            context.stroke(rope, with: .color(Theme.faintInk), lineWidth: 1)
            for index in 0..<count {
                let x = (CGFloat(index) + 0.5) * step, y = height(x), wide = step * 0.62, tall = size.height * 0.5
                var flag = Path()
                flag.addLines([
                    CGPoint(x: x - wide / 2, y: y), CGPoint(x: x + wide / 2, y: y), CGPoint(x: x + wide / 2, y: y + tall),
                    CGPoint(x: x, y: y + tall * 0.68), CGPoint(x: x - wide / 2, y: y + tall),
                ])
                flag.closeSubpath()
                context.fill(flag, with: .color(CorreioStyle.flags[index % CorreioStyle.flags.count]))
            }
        }
        .accessibilityHidden(true)
    }
}

struct CorreioArtwork: View {
    var body: some View {
        GeometryReader { space in
            let width = space.size.height * 0.42
            ZStack {
                CorreioStyle.backdrop
                Bunting().frame(height: space.size.height * 0.26).frame(maxHeight: .infinity, alignment: .top)
                Group {
                    NoteCard(guest: .crush, width: width).rotationEffect(.degrees(9)).offset(x: width * 0.55)
                    NoteCard(guest: nil, width: width).shadow(color: .black.opacity(0.25), radius: 5, y: 3)
                        .rotationEffect(.degrees(-9)).offset(x: -width * 0.45)
                }
                .offset(y: space.size.height * 0.1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
