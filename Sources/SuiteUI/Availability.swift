import SwiftUI

extension View {
    /// O que não se pode usar agora: mais claro e sem cor, mas ainda legível. Metade da opacidade, o costume, deixa o
    /// texto abaixo do contraste mínimo.
    public func available(_ isAvailable: Bool) -> some View {
        opacity(isAvailable ? 1 : Availability.opacity).saturation(isAvailable ? 1 : Availability.saturation)
    }
}

enum Availability {
    static let opacity = 0.7
    static let saturation = 0.25
}

/// Um botão com desenho próprio. Ao contrário de `.plain`, desativado continua legível: não se soma a ele outra opacidade.
public struct DrawnButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .available(isEnabled)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == DrawnButtonStyle {
    public static var drawn: DrawnButtonStyle { DrawnButtonStyle() }
}
