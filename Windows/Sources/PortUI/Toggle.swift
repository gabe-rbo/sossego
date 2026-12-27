import Foundation
import SwiftCrossUI

/// Uma chave de ligar e desligar. Com ícone, um botão que muda de estado.
public struct Toggle: View {
    private let title: String
    private let symbol: String?
    private let isOn: Binding<Bool>

    public init(_ title: String, isOn: Binding<Bool>) { (self.title, symbol, self.isOn) = (title, nil, isOn) }
    public init(_ title: String, systemImage: String, isOn: Binding<Bool>) {
        (self.title, symbol, self.isOn) = (title, systemImage, isOn)
    }

    public init(isOn: Binding<Bool>, label: () -> SwiftUILabel) {
        let label = label()
        self.init(label.title, systemImage: label.symbol, isOn: isOn)
    }

    public var body: some View {
        if let symbol {
            Button(title, systemImage: symbol) { isOn.wrappedValue.toggle() }
        } else {
            FormRow(title: title) { SwiftCrossUI.Toggle("", isOn: isOn).toggleStyle(.switch) }
        }
    }
}
