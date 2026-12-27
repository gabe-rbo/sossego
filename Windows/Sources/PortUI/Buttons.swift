import Foundation
import SwiftCrossUI

public enum ButtonRole: Sendable { case destructive, cancel, confirm, close }

public struct Button<Content: View>: View {
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Content

    public init(role: ButtonRole? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Content) {
        self.init(role, action, label())
    }

    fileprivate init(_ role: ButtonRole?, _ action: @escaping () -> Void, _ label: Content) {
        (self.role, self.action, self.label) = (role, action, label)
    }

    public var body: some View {
        let parts = UncheckedBox((press, label))
        SwiftCrossUI.Button(action: { parts.value.0() }, label: { parts.value.1 })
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

    public var body: some View {
        HStack(spacing: 6) {
            if style != .titleOnly { Text(Image(systemName: symbol)) }
            if style != .iconOnly { Text(title) }
        }
    }
}
