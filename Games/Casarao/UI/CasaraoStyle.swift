import CasaraoRules
import SuiteUI
import SwiftUI

enum CasaraoStyle {
    static let backdrop = Color(light: 0xE4DDD0, dark: 0x1B1C22)
    static let panel = Color(light: 0xFCF8F0, dark: 0x292A32)
    static let paper = Color(light: 0xFFFDF8, dark: 0x34353F)
    static let hall = Color(light: 0xF1E8D6, dark: 0x3A3732)
    static let grout = Color(light: 0xD8CBB2, dark: 0x2A2823)
    static let wall = Color(light: 0x6B5A48, dark: 0x8C7C69)
    static let garden = Color(light: 0xA9C79A, dark: 0x2F4A35)
    static let bush = Color(light: 0x86AD78, dark: 0x3F6246)
    static let water = Color(light: 0x8FC3DC, dark: 0x3E6E88)
    static let silver = Color(light: 0x7D8794, dark: 0xBFC8D2)

    /// O chão de cada cômodo.
    static let floors = [
        Color(light: 0xF6DDC0, dark: 0x4A3A2B), Color(light: 0xE3CBD2, dark: 0x432F38), Color(light: 0xD9DDBF, dark: 0x3A3F2B),
        Color(light: 0xCFDDEA, dark: 0x2C3B4A), Color(light: 0xF7E8B3, dark: 0x4A4228), Color(light: 0xE4D5EC, dark: 0x3D3148),
        Color(light: 0xDDE3E6, dark: 0x343B40), Color(light: 0xF1CFC6, dark: 0x4B332E), Color(light: 0xE2D3BA, dark: 0x40372A),
    ]

    static func color(_ clue: Clue) -> Color {
        switch clue.kind {
        case .suspect: [
            Color(light: 0xB8322F, dark: 0xF58A80), Color(light: 0x2F7A44, dark: 0x82CE92), Color(light: 0x2860B0, dark: 0x8DB8F6),
            Color(light: 0x6D44A8, dark: 0xC3A3F2), Color(light: 0x8A5A10, dark: 0xEBB866), Color(light: 0x1F7480, dark: 0x79CAD6),
        ][clue.index]
        case .tool: Color(light: 0x4A5563, dark: 0xBCC6D2)
        case .room: Color(light: 0x7A5230, dark: 0xD9B48C)
        }
    }
}

/// Uma carta de pista, larga e baixa para caberem várias em uma linha.
struct ClueCard: View {
    let clue: Clue
    var width: CGFloat = 92
    var key: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        HStack(spacing: 4) {
            if let key { KeyMark(key) }
            Image(systemName: clue.symbol).font(.system(size: 12)).frame(width: 17)
            Text(clue.name).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.85)
        }
        .foregroundStyle(CasaraoStyle.color(clue))
        .padding(.horizontal, 5)
        .frame(width: width, height: 28)
        .background(CasaraoStyle.paper, in: shape)
        .overlay { shape.strokeBorder(CasaraoStyle.color(clue).opacity(0.7), lineWidth: 1) }
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(clue.detail)
        .help(clue.detail)
    }
}

/// A peça de um personagem.
struct Pawn: View {
    let suspect: Int
    let size: CGFloat
    var isMine = false

    var body: some View {
        let clue = Clue.suspects[suspect]
        Image(systemName: clue.symbol)
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(CasaraoStyle.paper)
            .frame(width: size, height: size)
            .background(CasaraoStyle.color(clue), in: .circle)
            .overlay { Circle().strokeBorder(isMine ? Theme.ink : CasaraoStyle.paper, lineWidth: isMine ? max(2, size * 0.09) : 1.2) }
    }
}

/// A tecla que faz a mesma coisa.
struct KeyMark: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 4)
            .frame(minWidth: 15, minHeight: 15)
            .background(Theme.ink.opacity(0.13), in: .rect(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}

/// Dois dados.
struct Dice: View {
    let values: [Int]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(values.indices, id: \.self) { index in
                Image(systemName: "die.face.\(values[index]).fill").font(.system(size: 19)).foregroundStyle(Theme.ink)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dados: \(values.reduce(0, +))")
    }
}

/// A coruja de prata que sumiu.
struct Owl: View {
    var body: some View {
        Canvas { context, size in
            let unit = min(size.width, size.height)
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: size.width / 2 + x * unit, y: size.height / 2 + y * unit) }
            func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: at(x - r, y - r).x, y: at(x - r, y - r).y, width: 2 * r * unit, height: 2 * r * unit))
            }
            var body = Path()
            body.move(to: at(-0.3, -0.42))
            body.addQuadCurve(to: at(0.3, -0.42), control: at(0, -0.26))
            body.addQuadCurve(to: at(0.22, 0.4), control: at(0.46, 0.05))
            body.addQuadCurve(to: at(-0.22, 0.4), control: at(0, 0.5))
            body.addQuadCurve(to: at(-0.3, -0.42), control: at(-0.46, 0.05))
            context.fill(body, with: .color(CasaraoStyle.silver))
            for side in [-1.0, 1.0] as [CGFloat] {
                context.fill(circle(side * 0.13, -0.17, 0.125), with: .color(.white))
                context.fill(circle(side * 0.12, -0.16, 0.055), with: .color(Color(light: 0x23262D, dark: 0x23262D)))
                var wing = Path()
                wing.move(to: at(side * 0.33, 0))
                wing.addQuadCurve(to: at(side * 0.2, 0.34), control: at(side * 0.14, 0.14))
                context.stroke(wing, with: .color(CasaraoStyle.paper.opacity(0.8)), lineWidth: unit * 0.025)
            }
            var beak = Path()
            beak.addLines([at(-0.045, -0.09), at(0.045, -0.09), at(0, 0.02)])
            beak.closeSubpath()
            context.fill(beak, with: .color(CasaraoStyle.color(Clue.suspects[4])))
            for row in 0..<3 {
                for column in 0..<(3 - row % 2) {
                    let x = (CGFloat(column) - CGFloat(2 - row % 2) / 2) * 0.12, y = 0.12 + CGFloat(row) * 0.09
                    var feather = Path()
                    feather.addArc(center: at(x, y), radius: unit * 0.045, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                    context.stroke(feather, with: .color(CasaraoStyle.paper.opacity(0.8)), lineWidth: unit * 0.02)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CasaraoArtwork: View {
    var body: some View {
        GeometryReader { space in
            let side = space.size.height
            ZStack {
                CasaraoStyle.backdrop
                Canvas { context, size in
                    // Um corredor de ladrilhos em perspectiva simples e três portas.
                    let step = size.width / 9
                    for column in 0..<9 {
                        for row in 0..<2 {
                            let tile = CGRect(x: CGFloat(column) * step, y: size.height * 0.78 + CGFloat(row) * step * 0.6, width: step, height: step * 0.6)
                            context.fill(Path(tile), with: .color((row + column) % 2 == 0 ? CasaraoStyle.hall : CasaraoStyle.grout))
                        }
                    }
                    for index in 0..<3 {
                        let x = size.width * (0.17 + 0.33 * CGFloat(index)), wide = size.width * 0.17
                        var door = Path()
                        door.move(to: CGPoint(x: x - wide / 2, y: size.height * 0.78))
                        door.addLine(to: CGPoint(x: x - wide / 2, y: size.height * 0.3))
                        door.addQuadCurve(to: CGPoint(x: x + wide / 2, y: size.height * 0.3), control: CGPoint(x: x, y: size.height * 0.08))
                        door.addLine(to: CGPoint(x: x + wide / 2, y: size.height * 0.78))
                        door.closeSubpath()
                        context.fill(door, with: .color(CasaraoStyle.floors[[0, 3, 5][index]]))
                        context.stroke(door, with: .color(CasaraoStyle.wall), lineWidth: 3)
                    }
                }
                Owl().frame(width: side * 0.62, height: side * 0.62).offset(y: side * 0.08)
                Pawn(suspect: 3, size: side * 0.2).offset(x: -space.size.width * 0.33, y: side * 0.24)
                Pawn(suspect: 0, size: side * 0.2).offset(x: space.size.width * 0.33, y: side * 0.24)
            }
        }
        .accessibilityHidden(true)
    }
}
