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
    /// Texto e traços sobre `cell` ou `backdrop`: todos passam de 4,5 para 1, o contraste mínimo de um texto.
    public static let ink = Color(light: 0x2A3037, dark: 0xE4E6E9)
    public static let faintInk = Color(light: 0x656C73, dark: 0x98A1AB)
    /// Texto de apoio nas telas, no lugar de `.secondary`: também passa de 4,5 para 1 sobre `felt`. O cinza do sistema
    /// não chega a 4 para 1 no modo claro.
    public static let quietInk = Color(light: 0x4A525A, dark: 0xB4BCC4)
    /// Significados, iguais em todos os jogos.
    public static let selection = Color(light: 0x326EA7, dark: 0x6FB1EC)
    public static let error = Color(light: 0xBC4137, dark: 0xF07F74)
    public static let done = Color(light: 0x347853, dark: 0x79C79B)
    /// `error` e `done` mais fechados, para texto sobre o feltro.
    public static let errorInk = Color(light: 0x96302A, dark: 0xF07F74)
    public static let doneInk = Color(light: 0x245A3C, dark: 0x79C79B)
    public static let glow = Color(light: 0xFFE59A, dark: 0x8A7232)

    /// Movimento padrão das peças e cartas.
    public static let motion = Animation.snappy(duration: 0.26)
}
