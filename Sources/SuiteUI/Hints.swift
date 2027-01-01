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
    /// Explicação da dica embaixo do tabuleiro, ou ao lado em janela larga. Use no tabuleiro, com `hintButton` na
    /// moldura. Passe `goesBeside: false` quando o jogo usa a largura toda, como uma mesa de cartas.
    ///
    /// Destacar as casas da dica é com o jogo, a partir de `assistant.hint`.
    public func hints<R: GameRules, Hint: PuzzleHint>(
        _ assistant: HintAssistant<R, Hint>, goesBeside: Bool = true
    ) -> some View {
        modifier(HintsModifier(assistant: assistant, goesBeside: goesBeside))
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
    let goesBeside: Bool

    private let column: CGFloat = 196
    private let strip: CGFloat = 56

    /// Espaço fixo: a dica não cobre casas nem muda o tamanho do tabuleiro. Ela fica embaixo, e em janela larga vai
    /// para o lado, onde não toma altura do tabuleiro. A mesma folga do outro lado deixa o tabuleiro no meio.
    func body(content: Content) -> some View {
        GeometryReader { space in
            let isBeside = goesBeside && space.size.width - 2 * (column + 12) >= space.size.height * 1.2
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, isBeside ? column + 12 : 0)
                .padding(.bottom, isBeside ? 0 : strip + 8)
                .overlay(alignment: isBeside ? .trailing : .bottom) {
                    if let hint = assistant.hint {
                        explanation(hint, isBeside: isBeside)
                            .frame(width: isBeside ? column : nil, height: isBeside ? nil : strip)
                    }
                }
        }
        .onChange(of: assistant.state) { assistant.clear() }
        .onDisappear { assistant.clear() }
    }

    private func explanation(_ hint: Hint, isBeside: Bool) -> some View {
        Text(hint.explanation)
            .font(.callout)
            .multilineTextAlignment(.center)
            .lineLimit(isBeside ? 14 : 3)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, isBeside ? 12 : 18)
            .padding(.vertical, isBeside ? 12 : 8)
            .glassEffect(.regular, in: .rect(cornerRadius: isBeside ? 16 : 28))
    }
}
