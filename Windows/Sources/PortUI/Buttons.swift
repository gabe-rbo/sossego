import Foundation
import SwiftCrossUI

public enum ButtonRole: Sendable { case destructive, cancel, confirm, close }

public struct Button<Content: View>: View {
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Content
    @Environment(\.isProminent) private var isProminent
    @Environment(\.portTint) private var tint
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dimsItself) private var dimsItself

    public init(role: ButtonRole? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Content) {
        self.init(role, action, label())
    }

    fileprivate init(_ role: ButtonRole?, _ action: @escaping () -> Void, _ label: Content) {
        (self.role, self.action, self.label) = (role, action, label)
    }

    public var body: some View {
        // Indisponível para o SwiftCrossUI, o botão ficaria quase apagado no Windows. Para ele, está sempre disponível;
        // quem recusa o clique e enfraquece o texto, sem deixar de ser legível, é este.
        let parts = UncheckedBox((isEnabled ? press : {}, label.environment(\.isEnabled, isEnabled)))
        if isProminent {
            let color = tint ?? .accentColor
            finite(SwiftCrossUI.Button(action: { parts.value.0() }, label: {
                parts.value.1
                    .foregroundColor(isEnabled ? .white : .portPrimary.opacity(0.75))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background { RoundedRectangle(cornerRadius: 6).fill(isEnabled ? color : .portPrimary.opacity(0.12)) }
            }).environment(\.isEnabled, true))
        } else {
            finite(SwiftCrossUI.Button(action: { parts.value.0() }, label: { parts.value.1.opacity(isEnabled || dimsItself ? 1 : 0.6) })
                .environment(\.isEnabled, true))
        }
    }

    /// Uma pilha pergunta aos filhos quanto eles crescem com espaço infinito, e o botão do SwiftCrossUI não sabe
    /// responder. Um espaço enorme dá a mesma resposta.
    private func finite<V: View>(_ button: V) -> some View {
        Placed(button, measure: { proposal, child in
            child(ProposedViewSize(proposal.width.map { min($0, 1e5) }, proposal.height.map { min($0, 1e5) }))
        })
    }

    func press() {
        // Os botões de uma pergunta têm papel. Como no Mac, qualquer um deles a fecha.
        if role != nil { Question.close?() }
        action()
    }
}

extension Button where Content == Text {
    public init(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role, action, Text(title))
    }
}

extension Button where Content == SwiftUILabel {
    public init(_ title: String, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role, action, SwiftUILabel(title, systemImage: systemImage))
    }
}

public typealias Label = SwiftUILabel

/// Um ícone nosso com um texto. Na barra de ferramentas, só o ícone.
public struct SwiftUILabel: View {
    let title: String
    let symbol: String
    @Environment(\.labelStyle) private var style

    @MainActor public init(_ title: String, systemImage: String) { (self.title, symbol) = (title, systemImage) }

    public var body: some View { erased(style.value) }

    private func erased<S: LabelStyle>(_ style: S) -> AnyView {
        AnyView(style.makeBody(configuration: LabelStyleConfiguration(title: Text(title), icon: Image(systemName: symbol))))
    }
}

public struct LabelStyleConfiguration {
    public let title: Text
    public let icon: Image
}

@MainActor public protocol LabelStyle {
    associatedtype Body: View
    typealias Configuration = LabelStyleConfiguration
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
}

public struct IconAndTitleLabelStyle: LabelStyle {
    let showsIcon: Bool, showsTitle: Bool
    nonisolated init(showsIcon: Bool, showsTitle: Bool) { (self.showsIcon, self.showsTitle) = (showsIcon, showsTitle) }

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            if showsIcon { Text(configuration.icon) }
            if showsTitle { configuration.title }
        }
    }
}

extension LabelStyle where Self == IconAndTitleLabelStyle {
    public static var automatic: Self { Self(showsIcon: true, showsTitle: true) }
    public static var titleAndIcon: Self { Self(showsIcon: true, showsTitle: true) }
    public static var titleOnly: Self { Self(showsIcon: false, showsTitle: true) }
    public static var iconOnly: Self { Self(showsIcon: true, showsTitle: false) }
}

extension EnvironmentValues {
    @Entry var labelStyle = UncheckedBox<any LabelStyle>(IconAndTitleLabelStyle(showsIcon: true, showsTitle: true))
}

extension View {
    public func labelStyle<S: LabelStyle>(_ style: S) -> some View { environment(\.labelStyle, UncheckedBox(style)) }
}
