import SuiteCore
import SwiftUI

/// Dicas em dois tempos: o primeiro pedido mostra e explica, o segundo joga.
///
/// Procura fora da thread principal e larga a busca se a posição mudou enquanto isso. Uma busca longa deve olhar
/// `Task.isCancelled` de vez em quando.
@MainActor @Observable
public final class HintAssistant<R: GameRules, Hint: PuzzleHint> where Hint.Move == R.Move {
    public private(set) var hint: Hint?

    @ObservationIgnored private let session: GameSession<R>
    @ObservationIgnored private let find: @Sendable (R.State) -> Hint?
    @ObservationIgnored private var search: Task<Void, Never>?

    public init(session: GameSession<R>, find: @escaping @Sendable (R.State) -> Hint?) {
        self.session = session
        self.find = find
    }

    public func request() {
        guard session.acceptsInput, let state = session.state else { return }
        if let hint {
            session.play(hint.move)
            return
        }
        guard search == nil else { return }
        search = Task { [find] in
            let found = await offMain { find(state) }
            guard !Task.isCancelled, session.state == state else { return }
            search = nil
            hint = found
            if let found { AccessibilityNotification.Announcement(found.explanation).post() }
        }
    }

    public func clear() {
        search?.cancel()
        search = nil
        hint = nil
    }

    fileprivate var state: R.State? { session.state }
    fileprivate var isAvailable: Bool { session.acceptsInput }
}

extension View {
    /// Explicação da dica embaixo do tabuleiro. Use no tabuleiro, com `hintButton` na moldura.
    ///
    /// Destacar as casas da dica é com o jogo, a partir de `assistant.hint`.
    public func hints<R: GameRules, Hint: PuzzleHint>(_ assistant: HintAssistant<R, Hint>) -> some View {
        modifier(HintsModifier(assistant: assistant))
    }

    /// Botão Dica na barra de ferramentas. Use por fora de `GameScaffold`, para ficar com os botões do jogo.
    public func hintButton<R: GameRules, Hint: PuzzleHint>(_ assistant: HintAssistant<R, Hint>) -> some View {
        toolbar {
            ToolbarItem {
                Button("Dica", systemImage: "lightbulb", action: assistant.request)
                    .help("Dica (H)")
                    .disabled(!assistant.isAvailable)
            }
        }
    }
}

private struct HintsModifier<R: GameRules, Hint: PuzzleHint>: ViewModifier where Hint.Move == R.Move {
    let assistant: HintAssistant<R, Hint>

    func body(content: Content) -> some View {
        VStack(spacing: 8) {
            content
            // Espaço fixo: a dica não cobre casas nem muda o tamanho do tabuleiro.
            ZStack {
                if let hint = assistant.hint {
                    Text(hint.explanation)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                }
            }
            .frame(height: 56)
        }
        .onChange(of: assistant.state) { assistant.clear() }
        .onDisappear { assistant.clear() }
    }
}
