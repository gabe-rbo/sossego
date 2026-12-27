import Foundation
import SwiftCrossUI

/// Um campo com o seu nome ao lado, como nas outras linhas de formulário.
public struct TextField: View {
    private let title: String
    private let text: Binding<String>
    private let prompt: String

    public init(_ title: String, text: Binding<String>, prompt: Text? = nil) {
        (self.title, self.text, self.prompt) = (title, text, prompt?.string ?? "")
    }

    public var body: some View {
        HStack(spacing: 12) {
            // Uma largura só para todos os nomes, que alinha os campos.
            Text(title).font(.body).fixedSize().frame(minWidth: 72, alignment: .leading)
            SwiftCrossUI.TextField(prompt, text: text).frame(minWidth: 180)
        }
    }
}

/// O campo de busca, sem nome ao lado.
public struct SearchField: View {
    private let prompt: String
    private let text: Binding<String>
    public init(_ prompt: String, text: Binding<String>) { (self.prompt, self.text) = (prompt, text) }
    public var body: some View { SwiftCrossUI.TextField(prompt, text: text) }
}

public enum TextSelectability: Sendable { case enabled, disabled }

extension View {
    /// Enter dentro de um campo.
    public func onSubmit(_ action: @escaping () -> Void) -> some View { onSubmit(perform: action) }
    /// Os textos são desenhados, e não se selecionam. Quem precisa ser copiado tem um botão ao lado.
    public func textSelection(_ selectability: TextSelectability) -> some View { self }

    public func alert<Actions: View, Message: View>(
        _ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> Actions,
        @ViewBuilder message: @escaping () -> Message
    ) -> some View { confirmationDialog(title, isPresented: isPresented, actions: actions, message: message) }
}

/// Só para copiar um texto.
@MainActor public struct NSPasteboard {
    public enum PasteboardType: Sendable { case string }
    public static let general = NSPasteboard()
    public func clearContents() {}
    public func setString(_ text: String, forType type: PasteboardType) { DrawingSystem.copy(text) }
}
