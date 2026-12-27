import CoroaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Um pedaço do mapa. Só é redesenhado quando algo nele muda, não a cada passo.
struct MapChunk: View, Equatable {
    static let side = 12

    let place: Place
    let origin: GridPoint
    let unit: CGFloat
    /// Muda quando um baú abre, um chefe cai ou alguém entra no grupo.
    let progress: Int
    let state: CoroaState
    /// Com quem o grupo fala e para onde essa pessoa se vira.
    let listener: GridPoint?

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.place == b.place && a.origin == b.origin && a.unit == b.unit && a.progress == b.progress && a.listener == b.listener
            && (a.listener == nil || a.state.facing == b.state.facing)
    }

    var body: some View {
        // Sobra uma casa em volta para copas e chapéus que passam da borda.
        Canvas { context, _ in
            var pen = Pen(context: context, unit: unit)
            pen.context.translateBy(x: unit, y: unit)
            let art = MapArt(chart: state.chart)
            var cells: [GridPoint] = []
            for row in origin.row..<origin.row + Self.side {
                for column in origin.column..<origin.column + Self.side where state.chart.size.contains(GridPoint(row, column)) {
                    cells.append(GridPoint(row, column))
                }
            }
            func at(_ point: GridPoint) -> Pen {
                pen.moved(Double(point.column - origin.column) + 0.5, Double(point.row - origin.row) + 0.5)
            }
            for point in cells { art.ground(point, at(point)) }
            for point in cells { art.feature(point, at(point)) }
            for point in cells {
                guard let thing = state.thing(at: point) else { continue }
                art.thing(thing, isSolved: state.isSolved(point), facing: listener == point ? state.facing.opposite : .down, at(point))
            }
        }
        .frame(width: CGFloat(Self.side + 2) * unit, height: CGFloat(Self.side + 2) * unit)
        .allowsHitTesting(false)
    }
}

/// Desenha as casas de um mapa.
struct MapArt {
    let chart: Chart

    private static let grass = Color(light: 0xB9D88A, dark: 0x4E6E3C)
    private static let tuft = Color(light: 0x9CC26D, dark: 0x5E8147)
    private static let sand = Color(light: 0xEFDDAE, dark: 0x85754F)
    private static let snow = Color(light: 0xF1F6F9, dark: 0x8796A3)
    private static let snowShade = Color(light: 0xD5E2EA, dark: 0x75848F)
    private static let water = Color(light: 0x8CC3E3, dark: 0x23506E)
    private static let wave = Color(light: 0xB9DDF0, dark: 0x3A6C8C)
    private static let path = Color(light: 0xE3CFA4, dark: 0x7D6A4C)
    private static let pathShade = Color(light: 0xD1BA8B, dark: 0x6C5B40)

    private struct Dungeon {
        let floor: Color, joint: Color, top: Color, face: Color, brick: Color
    }

    private static let dungeons: [Place.Look: Dungeon] = [
        .ruins: Dungeon(floor: Color(light: 0xD8D2BE, dark: 0x4C4A40), joint: Color(light: 0xC5BEA7, dark: 0x3F3D35),
                        top: Color(light: 0x6E7A5E, dark: 0x272C22), face: Color(light: 0x97A084, dark: 0x3D4536),
                        brick: Color(light: 0x7F8A6D, dark: 0x30372A)),
        .cave: Dungeon(floor: Color(light: 0xCBBFAE, dark: 0x4A423A), joint: Color(light: 0xB7A995, dark: 0x3C352F),
                       top: Color(light: 0x5F5348, dark: 0x221D19), face: Color(light: 0x8A7A6A, dark: 0x3A322B),
                       brick: Color(light: 0x75675A, dark: 0x2D2621)),
        .tower: Dungeon(floor: Color(light: 0xD3DEE6, dark: 0x414C57), joint: Color(light: 0xBCCAD5, dark: 0x35404A),
                        top: Color(light: 0x566B80, dark: 0x1C252E), face: Color(light: 0x8199AD, dark: 0x334251),
                        brick: Color(light: 0x6B8297, dark: 0x273440)),
        .castle: Dungeon(floor: Color(light: 0xCFC6D9, dark: 0x4A4256), joint: Color(light: 0xB9AEC6, dark: 0x342D3D),
                         top: Color(light: 0x4C3F5E, dark: 0x19141F), face: Color(light: 0x75648B, dark: 0x352B42),
                         brick: Color(light: 0x615176, dark: 0x282033)),
    ]

    private func tile(_ point: GridPoint) -> Tile? { chart.tile(point) }

    /// Um número fixo por casa, para variar os detalhes sem sorteio.
    private func grain(_ point: GridPoint) -> Int { (point.row * 73 + point.column * 151 + point.row * point.column * 31) % 97 }

    private func fill(_ color: Color, _ pen: Pen) { pen.box(0, 0, 1.03, 1.03, color) }

    /// O chão de uma casa; sob a neve do norte ele muda de cor.
    private func base(_ point: GridPoint) -> Color {
        if let dungeon = Self.dungeons[chart.place.look] { return dungeon.floor }
        if chart.place == .mountain { return Self.snow }
        // Montanhas, matas e passagens herdam a neve ou a areia dos vizinhos.
        for direction in [GridDirection.left, .right, .up, .down] {
            switch tile(point.moved(direction)) {
            case .snow: return Self.snow
            case .floor: return Self.grass
            default: continue
            }
        }
        return chart.place == .world && point.row < 9 ? Self.snow : Self.grass
    }

    func ground(_ point: GridPoint, _ pen: Pen) {
        let grain = grain(point)
        switch tile(point) {
        case .water:
            fill(Self.water, pen)
            if grain % 3 == 0 {
                let x = Double(grain % 5) * 0.08 - 0.16
                pen.curve((x - 0.18, 0.05), (x - 0.09, -0.07), (x, 0.05), 0.04, Self.wave)
                pen.curve((x, 0.05), (x + 0.09, 0.15), (x + 0.18, 0.05), 0.04, Self.wave)
            }
            shore(point, pen)
        case .sand:
            fill(Self.sand, pen)
            if grain % 4 == 0 { pen.oval(0.2, -0.1, 0.07, 0.05, Self.path) }
        case .snow:
            fill(Self.snow, pen)
            if grain % 3 == 0 { pen.curve((-0.2, 0.12), (0, 0), (0.2, 0.12), 0.05, Self.snowShade) }
        case .path:
            fill(Self.path, pen)
            if grain % 2 == 0 { pen.oval(-0.2, 0.2, 0.12, 0.08, Self.pathShade) }
            if grain % 3 == 0 { pen.oval(0.2, -0.18, 0.1, 0.07, Self.pathShade) }
        case .wall: wall(point, pen)
        case .floor where Self.dungeons[chart.place.look] != nil: slab(point, pen)
        case nil: break
        default:
            let color = base(point)
            fill(color, pen)
            if tile(point) == .floor, grain % 3 == 0, chart.place != .mountain {
                pen.line([(-0.14, 0.14), (-0.18, 0.02)], 0.035, Self.tuft)
                pen.line([(-0.1, 0.14), (-0.08, 0)], 0.035, Self.tuft)
            } else if chart.place == .mountain, grain % 4 == 0 {
                pen.curve((-0.2, 0.12), (0, 0), (0.2, 0.12), 0.05, Self.snowShade)
            }
        }
    }

    private func shore(_ point: GridPoint, _ pen: Pen) {
        for direction in GridDirection.allCases {
            guard let other = tile(point.moved(direction)), other != .water, other != .bridge else { continue }
            let (x, y) = (Double(direction.columnDelta), Double(direction.rowDelta))
            pen.box(x * 0.46, y * 0.46, x == 0 ? 1.03 : 0.09, y == 0 ? 1.03 : 0.09, Self.wave)
        }
    }

    private func slab(_ point: GridPoint, _ pen: Pen) {
        let look = Self.dungeons[chart.place.look]!
        fill(look.floor, pen)
        if chart.place.look == .cave {
            if grain(point) % 3 == 0 { pen.oval(-0.15, 0.15, 0.16, 0.1, look.joint) }
            if grain(point) % 4 == 0 { pen.oval(0.22, -0.1, 0.1, 0.07, look.joint) }
        } else {
            pen.box(0.49, 0, 0.03, 1, look.joint)
            pen.box(0, 0.49, 1, 0.03, look.joint)
        }
        // Sombra da parede de cima.
        if tile(point.moved(.up)) == .wall { pen.box(0, -0.42, 1.03, 0.18, .black.opacity(0.16)) }
    }

    private func wall(_ point: GridPoint, _ pen: Pen) {
        let look = Self.dungeons[chart.place.look]!
        fill(look.top, pen)
        guard let below = tile(point.moved(.down)), below != .wall else { return }
        pen.box(0, 0.12, 1.03, 0.8, look.face)
        if chart.place.look == .cave {
            pen.shape([(-0.4, 0.52), (-0.2, -0.05), (0, 0.52)], look.brick)
            pen.shape([(0.05, 0.52), (0.26, 0.06), (0.46, 0.52)], look.brick)
        } else {
            for y in [0.0, 0.26] { pen.box(0, y, 1.03, 0.03, look.brick) }
            for (x, y) in [(-0.2, -0.13), (0.3, -0.13), (0.05, 0.13), (-0.2, 0.39), (0.3, 0.39)] { pen.box(x, y, 0.03, 0.25, look.brick) }
        }
    }

    // MARK: O que fica em pé

    func feature(_ point: GridPoint, _ pen: Pen) {
        switch tile(point) {
        case .forest:
            let isCold = base(point) == Self.snow
            pine(-0.22, 0.06, 0.8, isCold, pen)
            pine(0.24, 0, 0.85, isCold, pen)
            pine(0.02, 0.22, 0.95, isCold, pen)
        case .tree:
            pen.oval(0, 0.36, 0.6, 0.18, .black.opacity(0.16))
            pen.box(0, 0.28, 0.14, 0.3, Ink.darkWood)
            if chart.place == .mountain { pine(0, 0.14, 1.5, true, pen) } else {
                pen.oval(0, -0.06, 0.82, 0.76, Ink.darkGreen)
                pen.oval(-0.05, -0.12, 0.66, 0.58, Ink.green)
                pen.oval(-0.14, -0.2, 0.24, 0.18, Ink.hex(0x86C26B))
            }
        case .peak:
            let isCold = base(point) == Self.snow
            pen.shape([(-0.54, 0.46), (-0.08, -0.5), (0.54, 0.46)], Color(light: 0x9C9488, dark: 0x5C574F))
            pen.shape([(-0.08, -0.5), (0.54, 0.46), (0.02, 0.46), (0.08, 0)], Color(light: 0x7E766B, dark: 0x47433D))
            pen.shape([(-0.24, -0.16), (-0.08, -0.5), (0.13, -0.16), (0.02, -0.24), (-0.08, -0.12), (-0.16, -0.22)],
                      isCold ? Ink.white : Color(light: 0xBDB5A8, dark: 0x787167))
        case .flowers:
            for (x, y, color) in [(-0.24, -0.12, Ink.red), (0.18, -0.2, Ink.gold), (0.02, 0.16, Ink.white), (0.3, 0.22, Ink.pink)] {
                pen.line([(x, y + 0.03), (x, y + 0.14)], 0.03, Ink.darkGreen)
                pen.oval(x, y, 0.13, 0.13, color)
                pen.oval(x, y, 0.05, 0.05, Ink.darkGold)
            }
        case .bridge:
            fill(Ink.wood, pen)
            for x in [-0.33, 0.0, 0.33] { pen.box(x, 0, 0.03, 1, Ink.darkWood) }
            for y in [-0.45, 0.45] { pen.box(0, y, 1.03, 0.1, Ink.darkWood) }
        case .roof: roof(point, pen)
        case .house, .door: facade(point, pen)
        case .well:
            pen.oval(0, 0.2, 0.76, 0.5, Ink.darkStone)
            pen.oval(0, 0.1, 0.76, 0.46, Ink.stone)
            pen.oval(0, 0.1, 0.54, 0.3, Ink.hex(0x5AA2DE))
        default: break
        }
    }

    private func pine(_ x: Double, _ y: Double, _ scale: Double, _ isCold: Bool, _ base: Pen) {
        let pen = base.moved(x, y, scale: scale)
        pen.box(0, 0.24, 0.07, 0.12, Ink.darkWood)
        pen.shape([(0, -0.34), (0.2, 0.2), (-0.2, 0.2)], Ink.darkGreen)
        pen.shape([(0, -0.34), (0.03, 0.2), (-0.2, 0.2)], Ink.hex(0x4D8A4E))
        if isCold { pen.shape([(0, -0.34), (0.09, -0.08), (0, -0.13), (-0.09, -0.08)], Ink.white) }
    }

    /// Cada casa tem a sua cor de telhado, pela posição do canto dela.
    private func roof(_ point: GridPoint, _ pen: Pen) {
        var corner = point
        while tile(corner.moved(.left)) == .roof { corner = corner.moved(.left) }
        while tile(corner.moved(.up)) == .roof { corner = corner.moved(.up) }
        let choice = (corner.row * 5 + corner.column * 3) % 4
        let (color, shade) = [(Ink.hex(0xC45B43), Ink.hex(0x9C4231)), (Ink.hex(0x4F7FA8), Ink.hex(0x39607F)),
                              (Ink.hex(0x8A6FA8), Ink.hex(0x675080)), (Ink.hex(0x5E9170), Ink.hex(0x446C53))][choice]
        fill(color, pen)
        for y in [-0.34, -0.02, 0.3] {
            for x in [-0.34, 0.0, 0.34] { pen.curve((x - 0.16, y), (x, y + 0.16), (x + 0.16, y), 0.035, shade) }
        }
        if tile(point.moved(.up)) != .roof { pen.box(0, -0.44, 1.03, 0.14, shade) }
        if tile(point.moved(.down)) != .roof { pen.box(0, 0.46, 1.1, 0.1, shade) }
        if chart.place == .mountain, tile(point.moved(.up)) != .roof { pen.box(0, -0.36, 1.03, 0.28, Ink.white, round: 0.08) }
    }

    private func facade(_ point: GridPoint, _ pen: Pen) {
        fill(Ink.hex(0xF0E3C8), pen)
        pen.box(0, 0.44, 1.03, 0.14, Ink.stone)
        if tile(point) == .door {
            pen.box(0, 0.12, 0.5, 0.78, Ink.darkWood, round: 0.06)
            pen.box(0, 0.14, 0.4, 0.72, Ink.wood, round: 0.04)
            pen.oval(0.12, 0.16, 0.07, 0.07, Ink.gold)
        } else {
            pen.box(0, 0, 0.42, 0.42, Ink.darkWood, round: 0.03)
            pen.box(0, 0, 0.32, 0.32, Ink.hex(0xFFE59A), round: 0.02)
            pen.box(0, 0, 0.04, 0.34, Ink.darkWood)
            pen.box(0, 0, 0.34, 0.04, Ink.darkWood)
        }
    }

    // MARK: Coisas

    func thing(_ thing: Thing, isSolved: Bool, facing: GridDirection, _ pen: Pen) {
        switch thing {
        case .person(let person): PeopleArt.draw(person.look, facing: facing, with: pen)
        case .boss(let boss): MonsterArt.draw(boss, with: pen.moved(0, -0.12, scale: 1.25))
        case .chest: chest(isOpen: isSolved, pen)
        case .lever:
            pen.box(0, 0.28, 0.44, 0.2, Ink.darkStone, round: 0.06)
            pen.line([(0, 0.22), (isSolved ? 0.24 : -0.24, -0.16)], 0.08, Ink.darkWood)
            pen.oval(isSolved ? 0.24 : -0.24, -0.18, 0.18, 0.18, isSolved ? Ink.green : Ink.red)
        case .gate:
            for x in [-0.36, -0.12, 0.12, 0.36] { pen.line([(x, -0.44), (x, 0.44)], 0.08, Ink.darkSteel) }
            for y in [-0.26, 0.2] { pen.line([(-0.46, y), (0.46, y)], 0.08, Ink.steel) }
        case .spring:
            pen.glow(0, 0, 0.6, Ink.ice.opacity(0.8))
            pen.oval(0, 0.18, 0.8, 0.46, Ink.stone)
            pen.oval(0, 0.14, 0.62, 0.32, Ink.hex(0x5AB6E8))
            pen.curve((0, 0.12), (-0.02, -0.4), (-0.18, 0.08), 0.06, Ink.ice)
            pen.curve((0, 0.12), (0.02, -0.4), (0.18, 0.08), 0.06, Ink.ice)
        case .passage(let place, let letter): passage(to: place, letter, pen)
        case .barrier(let needs, _): barrier(isSeal: needs.count > 1, isBridge: needs == [Mark.ruby], pen)
        }
    }

    private func chest(isOpen: Bool, _ pen: Pen) {
        pen.oval(0, 0.36, 0.72, 0.14, .black.opacity(0.2))
        pen.box(0, 0.18, 0.62, 0.34, Ink.wood, round: 0.04)
        if isOpen {
            pen.box(0, -0.02, 0.62, 0.1, Ink.dark, round: 0.03)
            pen.box(0, -0.18, 0.62, 0.24, Ink.darkWood, round: 0.08)
        } else {
            pen.box(0, -0.08, 0.66, 0.26, Ink.darkWood, round: 0.1)
            pen.line([(-0.32, 0.05), (0.32, 0.05)], 0.05, Ink.gold)
            pen.box(0, 0.08, 0.13, 0.17, Ink.gold, round: 0.03)
        }
        for x in [-0.24, 0.24] { pen.box(x, 0.18, 0.06, 0.34, Ink.darkGold) }
    }

    private func passage(to place: Place, _ letter: Character, _ pen: Pen) {
        guard chart.place == .world else {
            // Saída para o reino, ou escada para outro andar.
            if place == .world {
                if chart.place.isTown {
                    pen.shape([(-0.2, 0.05), (0.2, 0.05), (0, 0.34)], Ink.darkWood.opacity(0.6))
                } else {
                    pen.box(0, 0, 0.9, 0.96, Ink.hex(0xFFF3C4).opacity(0.85), round: 0.1)
                    pen.shape([(-0.2, 0.05), (0.2, 0.05), (0, 0.34)], Ink.darkGold)
                }
                return
            }
            let isUp = letter == "D"
            pen.box(0, 0, 0.86, 0.86, Ink.dark, round: 0.05)
            for step in 0..<4 {
                let shade = isUp ? 1 - Double(step) * 0.2 : 0.4 + Double(step) * 0.2
                pen.box(0, -0.29 + Double(step) * 0.2, 0.74 - Double(isUp ? step : 3 - step) * 0.07, 0.15, Ink.steel.opacity(shade))
            }
            return
        }
        switch place {
        case .village, .harbor, .mountain:
            for (x, y, color) in [(-0.22, -0.08, Ink.hex(0xC45B43)), (0.24, -0.02, Ink.hex(0x4F7FA8)), (0, 0.2, Ink.hex(0xC45B43))] {
                pen.box(x, y + 0.1, 0.34, 0.24, Ink.hex(0xF0E3C8))
                pen.shape([(x - 0.23, y), (x, y - 0.24), (x + 0.23, y)], color)
                pen.box(x, y + 0.15, 0.09, 0.14, Ink.darkWood)
            }
        case .ruins1:
            for (x, height) in [(-0.32, 0.5), (-0.06, 0.72), (0.3, 0.36)] { pen.box(x, 0.4 - height / 2, 0.18, height, Ink.stone) }
            pen.box(-0.19, -0.34, 0.5, 0.12, Ink.darkStone)
            pen.oval(0.1, 0.36, 0.3, 0.12, Ink.green)
        case .cave1, .lair:
            pen.shape([(-0.48, 0.42), (-0.34, -0.2), (0.04, -0.42), (0.38, -0.16), (0.48, 0.42)], place == .lair ? Ink.hex(0x7A3A36) : Ink.darkStone)
            pen.shape([(-0.22, 0.42), (-0.18, 0.06), (0, -0.08), (0.18, 0.06), (0.22, 0.42)], Ink.dark)
        case .tower1:
            pen.box(0, 0.02, 0.36, 0.84, Ink.hex(0x8FA5B8))
            pen.box(0, -0.42, 0.52, 0.14, Ink.hex(0x566B80))
            for x in [-0.2, 0.0, 0.2] { pen.box(x, -0.52, 0.1, 0.1, Ink.hex(0x566B80)) }
            for y in [-0.2, 0.06] { pen.box(0, y, 0.1, 0.14, Ink.dark, round: 0.05) }
            pen.box(0, 0.34, 0.16, 0.22, Ink.dark, round: 0.06)
        default:
            let wall = Ink.hex(0x4C3F5E), top = Ink.hex(0x2F263C)
            pen.box(0, 0.14, 0.84, 0.6, wall)
            for x in [-0.38, 0.38] {
                pen.box(x, 0, 0.24, 0.86, wall)
                pen.shape([(x - 0.17, -0.4), (x, -0.72), (x + 0.17, -0.4)], top)
            }
            pen.box(0, -0.12, 0.3, 0.5, wall)
            pen.shape([(-0.22, -0.34), (0, -0.78), (0.22, -0.34)], top)
            pen.box(0, 0.3, 0.2, 0.28, Ink.dark, round: 0.08)
            for x in [-0.38, 0.0, 0.38] { pen.box(x, -0.12, 0.07, 0.12, Ink.red, round: 0.03) }
        }
    }

    private func barrier(isSeal: Bool, isBridge: Bool, _ pen: Pen) {
        if isSeal {
            pen.glow(0, 0, 0.62, Ink.purple)
            pen.oval(0, 0, 0.8, 0.8, Ink.darkPurple)
            pen.oval(0, 0, 0.64, 0.64, Ink.purple)
            for (x, y) in [(0.0, -0.17), (-0.16, 0.1), (0.16, 0.1)] { pen.oval(x, y, 0.17, 0.17, Ink.dark) }
        } else if isBridge {
            pen.box(0, 0, 1.03, 1.03, Ink.wood)
            PeopleArt.draw(.guardian, facing: .left, with: pen)
        } else {
            for (x, y, size) in [(-0.2, 0.16, 0.56), (0.22, 0.18, 0.5), (0.02, -0.16, 0.56)] {
                pen.oval(x, y, size, size * 0.86, Ink.darkStone)
                pen.oval(x - 0.03, y - 0.04, size * 0.8, size * 0.62, Ink.stone)
            }
        }
    }
}
