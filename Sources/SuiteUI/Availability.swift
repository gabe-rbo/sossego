import SwiftUI

extension View {
    /// O que não se pode usar agora: mais claro e sem cor, mas ainda legível. Metade da opacidade, o costume, deixa o
    /// texto abaixo do contraste mínimo.
    public func available(_ isAvailable: Bool) -> some View {
        opacity(isAvailable ? 1 : Availability.opacity).saturation(isAvailable ? 1 : Availability.saturation)
    }
}

enum Availability {
    static let opacity = 0.8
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

/// Os botões do sistema, com uma diferença: indisponíveis, o fundo se apaga mas o texto continua legível.
/// O sistema apagaria os dois, e o texto ficaria bem abaixo do contraste mínimo.
public struct LegibleButtonStyle<Base: PrimitiveButtonStyle, Idle: PrimitiveButtonStyle>: PrimitiveButtonStyle {
    let base: Base
    /// O desenho de quando está indisponível: sem o azul, que não deixaria ler o texto.
    let idle: Idle

    public func makeBody(configuration: Configuration) -> some View {
        LegibleButton(configuration: configuration, base: base, idle: idle)
    }
}

private struct LegibleButton<Base: PrimitiveButtonStyle, Idle: PrimitiveButtonStyle>: View {
    let configuration: PrimitiveButtonStyleConfiguration
    let base: Base
    let idle: Idle
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if isEnabled {
            Button(configuration).buttonStyle(base)
        } else {
            Button(role: configuration.role, action: configuration.trigger) {
                configuration.label.foregroundStyle(Theme.quietInk)
            }
            .buttonStyle(idle)
        }
    }
}

extension PrimitiveButtonStyle where Self == LegibleButtonStyle<DefaultButtonStyle, DefaultButtonStyle> {
    /// O botão comum. Já vale no conteúdo e nos formulários de todo jogo.
    public static var legible: Self { Self(base: .automatic, idle: .automatic) }
}

extension PrimitiveButtonStyle where Self == LegibleButtonStyle<GlassButtonStyle, GlassButtonStyle> {
    /// `.glass`, para botões que às vezes ficam indisponíveis.
    public static var action: Self { Self(base: .glass, idle: .glass) }
}

extension PrimitiveButtonStyle where Self == LegibleButtonStyle<GlassProminentButtonStyle, GlassButtonStyle> {
    /// `.glassProminent`, para botões que às vezes ficam indisponíveis.
    public static var mainAction: Self { Self(base: .glassProminent, idle: .glass) }
}

extension PrimitiveButtonStyle where Self == LegibleButtonStyle<BorderedProminentButtonStyle, BorderedButtonStyle> {
    /// `.borderedProminent`, para botões que às vezes ficam indisponíveis.
    public static var borderedAction: Self { Self(base: .borderedProminent, idle: .bordered) }
}
