import Foundation
import SwiftCrossUI

// O SwiftCrossUI não tem barra de ferramentas. Os botões descem pelo ambiente até a moldura, que os desenha.

public protocol ToolbarContent: View {}

public struct ToolbarItem<Content: View>: ToolbarContent {
    public let body: Content
    public init(@ViewBuilder content: () -> Content) { body = content() }
}

public struct ToolbarItemGroup<Content: View>: ToolbarContent {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { HStack(spacing: 8) { content } }
}

extension View {
    public func toolbar<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ToolbarView(base: self, items: AnyView(HStack(spacing: 8) { content() }))
    }
}

private struct ToolbarView<Base: View>: View {
    let base: Base
    let items: AnyView
    @Environment(\.toolbarItems) private var outer

    // Como no Mac, os botões de quem está mais por fora vêm depois.
    var body: some View { base.environment(\.toolbarItems, [items] + outer) }
}

extension EnvironmentValues {
    @Entry private var toolbarStore = UncheckedBox<[AnyView]>([])
    public var toolbarItems: [AnyView] {
        get { toolbarStore.value }
        set { toolbarStore = UncheckedBox(newValue) }
    }

    @Entry private var leaveStore = UncheckedBox<(() -> Void)?>(nil)
    /// Volta à lista de jogos. `nil` se o jogo foi aberto sozinho.
    public var leaveGame: (() -> Void)? {
        get { leaveStore.value }
        set { leaveStore = UncheckedBox(newValue) }
    }
}

// MARK: Fim do app

/// O que fazer antes de o app fechar, como gravar a partida.
@MainActor public enum Quitting {
    fileprivate static var actions: [ObjectIdentifier: () -> Void] = [:]
    /// Chamado uma vez, quando a janela fecha.
    public static func run() {
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        for action in actions.values { action() }
        actions = [:]
    }
}

extension View {
    public func onQuit(_ action: @escaping () -> Void) -> some View { QuitView(base: self, action: action) }
}

private struct QuitView<Base: View>: View {
    let base: Base
    let action: () -> Void
    @State private var token = Token()

    final class Token: SwiftCrossUI.ObservableObject {}

    var body: some View {
        base
            .onAppear { Quitting.actions[ObjectIdentifier(token)] = action }
            .onDisappear { Quitting.actions[ObjectIdentifier(token)] = nil }
    }
}

// MARK: Perguntas

/// A pergunta que está na tela.
@MainActor enum Question { static var close: (() -> Void)? }

extension View {
    public func confirmationDialog<Actions: View>(
        _ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> Actions
    ) -> some View {
        confirmationDialog(title, isPresented: isPresented, presenting: true, actions: { _ in actions() }, message: { _ in EmptyView() })
    }

    public func confirmationDialog<Actions: View, Message: View>(
        _ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> Actions,
        @ViewBuilder message: @escaping () -> Message
    ) -> some View {
        confirmationDialog(title, isPresented: isPresented, presenting: true, actions: { _ in actions() }, message: { _ in message() })
    }

    /// Uma pergunta com botões, no meio da janela.
    public func confirmationDialog<T, Actions: View, Message: View>(
        _ title: String, isPresented: Binding<Bool>, presenting data: T?,
        @ViewBuilder actions: @escaping (T) -> Actions, @ViewBuilder message: @escaping (T) -> Message
    ) -> some View {
        sheet(isPresented: isPresented) {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(.headline)
                if let data {
                    message(data)
                    HStack(spacing: 8) { actions(data) }
                }
            }
            .padding(20)
            .frame(width: 380)
            .takesKeys()
            .onAppear { Question.close = { isPresented.wrappedValue = false } }
            .onDisappear { Question.close = nil }
        }
    }
}
