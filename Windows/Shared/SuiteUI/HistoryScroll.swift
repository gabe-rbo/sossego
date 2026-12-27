import Foundation
import PortUI

// Como no Mac, menos o alto que se desfaz: aqui não há máscara com degradê.

extension View {
    /// Para uma lista de lances ou acontecimentos que rola: vai ao mais novo quando `newest` muda ou o espaço muda.
    public func followsNewest(_ newest: some Hashable) -> some View { modifier(FollowsNewest(newest: AnyHashable(newest))) }

    /// No Mac, a linha cortada pela borda se desfaz. Aqui a barra de rolagem é que mostra que há mais.
    public func fadesCutLines() -> some View { self }
}

private struct FollowsNewest: ViewModifier {
    let newest: AnyHashable
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var height: CGFloat = 0

    func body(content: ModifierContent) -> some View {
        content
            .scrollPosition($position)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            .task(id: [newest, AnyHashable(height)]) {
                position.scrollTo(edge: .bottom)
                // De novo depois que o aviso de fim de partida termina de empurrar a mesa.
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { position.scrollTo(edge: .bottom) }
            }
    }
}
