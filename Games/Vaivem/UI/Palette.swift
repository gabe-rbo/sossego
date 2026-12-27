import ArcadeKit
import SuiteUI
import SwiftUI
import VaivemRules

/// Uma colcha de lavouras vista de cima, com ruas claras.
enum Palette {
    static let fields = [Color(light: 0xCFD9A4, dark: 0x25322B), Color(light: 0xC4D196, dark: 0x293830), Color(light: 0xD9DBAE, dark: 0x2D3A2F)]
    static let furrow = Color(light: 0xB6C586, dark: 0x31433A)
    static let shore = Color(light: 0xEFE6C4, dark: 0x3E4A46)
    static let water = Color(light: 0x8FC3CF, dark: 0x173645)
    static let wave = Color(light: 0xB7DDE4, dark: 0x28505F)
    static let rock = Color(light: 0xB7AD9A, dark: 0x474B4E)
    static let rockLight = Color(light: 0xCFC7B6, dark: 0x5D6265)
    static let rockDark = Color(light: 0x988E7C, dark: 0x35393C)
    static let tree = Color(light: 0x7FA565, dark: 0x3C5A45)
    static let treeShade = Color(light: 0x6A9054, dark: 0x2E4838)
    static let road = Color(light: 0xF7EFDD, dark: 0x6C7178)
    static let roadEdge = Color(light: 0xAE9C7C, dark: 0x191F21)
    static let roadMark = Color(light: 0xD9C8A5, dark: 0x8B9097)
    static let bridge = Color(light: 0xC98F5B, dark: 0x7A5638)
    static let deck = Color(light: 0xE9D6B4, dark: 0x858B93)
    /// Contorno de uma casa sem rua.
    static let notice = Color(light: 0x4E4128, dark: 0xFFFFFF)
    static let wall = Color(light: 0xFFFAEE, dark: 0xE9E1D0)
    static let crate = hex(0xB9793F)
    static let crateLight = hex(0xE3B277)
    static let danger = hex(0xD0342C)

    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    private static let kinds = [0xCF4637, 0x2F74BC, 0xDB9A12, 0x8150AD, 0x0F8F93, 0xD9629B].map { hex($0) }
    static func kind(_ kind: Int) -> Color { kinds[kind % kinds.count] }
}

/// Nome e figura de cada cor.
enum Trade {
    private static let all = [
        ("Confeitaria", "birthday.cake.fill"), ("Livraria", "book.fill"), ("Feira", "carrot.fill"),
        ("Floricultura", "camera.macro"), ("Farmácia", "cross.fill"), ("Oficina", "wrench.adjustable.fill"),
    ]
    static func name(_ kind: Int) -> String { all[kind % all.count].0 }
    static func symbol(_ kind: Int) -> String { all[kind % all.count].1 }
}

/// Converte casas da grade em pontos da tela.
struct Camera: Equatable {
    var unit: CGFloat
    var viewWidth: Double

    init(fieldWidth: CGFloat, viewWidth: Double) {
        unit = fieldWidth / viewWidth
        self.viewWidth = viewWidth
    }

    private var origin: Vector { Hex.center - Vector(viewWidth, viewWidth * Hex.height / Hex.width) * 0.5 }

    func point(_ place: Vector) -> CGPoint { CGPoint(x: (place.x - origin.x) * unit, y: (place.y - origin.y) * unit) }
    func place(_ point: CGPoint) -> Vector { Vector(point.x / unit, point.y / unit) + origin }

    func circle(_ place: Vector, _ radius: Double) -> Path {
        let center = point(place)
        return Path(ellipseIn: CGRect(x: center.x - radius * unit, y: center.y - radius * unit, width: radius * 2 * unit, height: radius * 2 * unit))
    }

    func path(_ points: [Vector], closed: Bool = false) -> Path {
        var path = Path()
        path.addLines(points.map(point))
        if closed { path.closeSubpath() }
        return path
    }

    /// Os cantos de um hexágono em volta de `place`.
    static func corners(_ place: Vector, _ radius: Double) -> [Vector] {
        (0..<6).map { step in
            let angle = (Double(step) + 0.5) * .pi / 3
            return place + Vector(cos(angle), sin(angle)) * radius
        }
    }
}
