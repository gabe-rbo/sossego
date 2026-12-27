import ArcadeKit
import BondesRules
import SuiteUI
import SwiftUI

/// Papel recortado: a terra em camadas claras, a água por baixo e os trilhos por cima.
enum Palette {
    static let land = Color(light: 0xE7E3CF, dark: 0x262B2B)
    static let hill = Color(light: 0xDDDAC0, dark: 0x2D3332)
    static let tree = Color(light: 0xBCCBA0, dark: 0x3A4A3E)
    static let treeShade = Color(light: 0xA7BA8B, dark: 0x314036)
    static let shore = Color(light: 0xF6F0DC, dark: 0x3B4242)
    static let water = Color(light: 0xA9CFD8, dark: 0x1B3A47)
    static let wave = Color(light: 0xC6E1E6, dark: 0x2A4F5D)
    static let roof = Color(light: 0xD9B49A, dark: 0x4A4240)
    static let roofLight = Color(light: 0xE6C9B2, dark: 0x5A504C)
    static let stone = Color(light: 0xC9BFA8, dark: 0x5B5F62)
    static let stoneEdge = Color(light: 0xA3987F, dark: 0x3F4447)
    /// Praças, filas e tetos dos bondes: claros também no escuro, como luz acesa.
    static let paper = Color(light: 0xFFFBEF, dark: 0xEDE6D6)
    static let paperEdge = Color(light: 0xB9AE95, dark: 0x8F8877)
    static let danger = hex(0xD0342C)

    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    private static let lines = [0xC4503A, 0x2E78B5, 0xC98F12, 0x47915A, 0x8557AE, 0xCF5C86, 0x22938E].map { hex($0) }
    static func line(_ number: Int) -> Color { lines[number % lines.count] }

    static func place(_ place: Place) -> Color {
        switch place {
        case .home: hex(0xA8432C)
        case .market: hex(0xE07F10)
        case .school: hex(0x2F62AE)
        case .park: hex(0x2F8544)
        case .clinic: hex(0xD33E6B)
        case .stadium: hex(0x33383F)
        case .theater: hex(0x7443A3)
        case .harbor: hex(0x127C8C)
        }
    }
}

/// Converte quadras em pontos da tela.
struct Camera: Equatable {
    var unit: CGFloat
    var viewWidth: Double

    init(fieldWidth: CGFloat, viewWidth: Double) {
        unit = fieldWidth / viewWidth
        self.viewWidth = viewWidth
    }

    private var origin: Vector { Town.center - Vector(viewWidth, viewWidth * Town.height / Town.width) * 0.5 }

    func point(_ place: Vector) -> CGPoint {
        CGPoint(x: (place.x - origin.x) * unit, y: (place.y - origin.y) * unit)
    }

    func place(_ point: CGPoint) -> Vector { Vector(point.x / unit, point.y / unit) + origin }

    func circle(_ place: Vector, _ radius: Double) -> Path {
        let center = point(place)
        return Path(ellipseIn: CGRect(x: center.x - radius * unit, y: center.y - radius * unit,
                                      width: radius * 2 * unit, height: radius * 2 * unit))
    }

    func path(_ points: [Vector], closed: Bool = false) -> Path {
        var path = Path()
        path.addLines(points.map(point))
        if closed { path.closeSubpath() }
        return path
    }
}
