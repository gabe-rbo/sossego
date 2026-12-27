import SwiftUI

extension View {
    /// Para uma lista de lances ou acontecimentos que rola: vai ao mais novo quando `newest` muda ou o espaço muda,
    /// e a linha cortada no alto se desfaz aos poucos, em vez de aparecer pela metade.
    public func followsNewest(_ newest: some Hashable) -> some View { modifier(FollowsNewest(newest: AnyHashable(newest))) }

    /// Para qualquer coluna de texto que rola: a linha cortada pela borda se desfaz aos poucos, e assim se vê que há mais.
    public func fadesCutLines() -> some View { modifier(FadesCutLines()) }
}

private struct FadesCutLines: ViewModifier {
    private struct Hidden: Equatable { var above = false, below = false }
    @State private var hidden = Hidden()

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Hidden.self) {
                Hidden(above: $0.visibleRect.minY > 1, below: $0.visibleRect.maxY < $0.contentSize.height - 1)
            } action: { hidden = $1 }
            .mask {
                VStack(spacing: 0) {
                    edge(hidden.above, from: .top, to: .bottom)
                    Color.black
                    edge(hidden.below, from: .bottom, to: .top)
                }
            }
    }

    private func edge(_ hides: Bool, from start: UnitPoint, to end: UnitPoint) -> some View {
        LinearGradient(colors: [.black.opacity(hides ? 0 : 1), .black], startPoint: start, endPoint: end).frame(height: 24)
    }
}

private struct FollowsNewest: ViewModifier {
    let newest: AnyHashable
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            .task(id: [newest, AnyHashable(height)]) {
                position.scrollTo(edge: .bottom)
                // De novo depois que o aviso de fim de partida termina de empurrar a mesa.
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { position.scrollTo(edge: .bottom) }
            }
            .fadesCutLines()
    }
}
