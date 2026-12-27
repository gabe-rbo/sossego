import Foundation
import SwiftCrossUI

/// Só com texto, uma chave de liga e desliga, como nas opções. Com ícone, um botão que fica pintado enquanto está ligado.
public struct Toggle<Label: View>: View {
    private let title: String
    private let label: Label?
    private let isOn: Binding<Bool>
    private var isPainted = true

    public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) { (title, self.label, self.isOn) = ("", label(), isOn) }

    public var body: some View {
        if let label {
            Button { isOn.wrappedValue.toggle() } label: { label }
                .modifier(Pressed(isOn: isPainted && isOn.wrappedValue))
        } else {
            FormRow(title: title) { SwiftCrossUI.Toggle("", isOn: isOn).toggleStyle(.switch) }
        }
    }
}

extension Toggle where Label == SwiftUILabel {
    public init(_ title: String, isOn: Binding<Bool>) { (self.title, label, self.isOn) = (title, nil, isOn) }
    /// O som e a música: o ícone já muda com o estado, e a barra de cima não fica com botões pintados o tempo todo.
    public init(_ title: String, systemImage: String, isOn: Binding<Bool>) {
        (self.title, label, self.isOn) = (title, SwiftUILabel(title, systemImage: systemImage), isOn)
        isPainted = false
    }
}

/// Ligado, o botão é pintado como o principal; desligado, segue o estilo de quem o contém.
private struct Pressed: ViewModifier {
    let isOn: Bool
    func body(content: ModifierContent) -> some View {
        if isOn { content.buttonStyle(.glassProminent) } else { content }
    }
}
