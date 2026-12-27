import AppKit
import SwiftUI

extension Color {
    /// Cor com uma versão para o modo claro e outra para o escuro, em sRGB (0xRRGGBB).
    public init(light: UInt32, dark: UInt32) {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let (lightColor, darkColor) = (color(light), color(dark))
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? darkColor : lightColor
        })
    }
}

/// Paleta comum. O conteúdo do jogo é opaco; Liquid Glass fica só nos controles.
public enum Theme {
    /// Fundo atrás de um tabuleiro.
    public static let backdrop = Color(light: 0xECEEF0, dark: 0x1B1D20)
    /// Pano da mesa de cartas.
    public static let felt = Color(light: 0xBFD3C8, dark: 0x1E2F2A)
    /// Casa vazia e linhas de um tabuleiro.
    public static let cell = Color(light: 0xFCFCFA, dark: 0x2B2E33)
    public static let line = Color(light: 0xC9CDD1, dark: 0x454A51)
    /// Blocos sólidos, paredes e peças escuras.
    public static let block = Color(light: 0x3E4650, dark: 0x0E1013)
    public static let onBlock = Color(light: 0xF7F7F5, dark: 0xD9DCE0)
    /// Texto e traços sobre `cell`.
    public static let ink = Color(light: 0x2A3037, dark: 0xE4E6E9)
    public static let faintInk = Color(light: 0x87909A, dark: 0x7F8892)
    /// Significados, iguais em todos os jogos.
    public static let selection = Color(light: 0x3B82C4, dark: 0x6FB1EC)
    public static let error = Color(light: 0xC8453B, dark: 0xF07F74)
    public static let done = Color(light: 0x3E8E62, dark: 0x79C79B)
    public static let glow = Color(light: 0xFFE59A, dark: 0x8A7232)

    /// Movimento padrão das peças e cartas.
    public static let motion = Animation.snappy(duration: 0.26)
}
