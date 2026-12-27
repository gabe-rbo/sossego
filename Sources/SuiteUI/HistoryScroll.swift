import SwiftUI

extension View {
    /// Para uma lista de lances ou acontecimentos que rola: vai ao mais novo quando `newest` muda ou o espaço muda,
    /// e a linha cortada no alto se desfaz aos poucos, em vez de aparecer pela metade.
    public func followsNewest(_ newest: some Hashable) -> some View { modifier(FollowsNewest(newest: AnyHashable(newest))) }
}

private struct FollowsNewest: ViewModifier {
    let newest: AnyHashable
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var height: CGFloat = 0
    @State private var hidesOlder = false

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
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { hidesOlder = $1 }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(hidesOlder ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: 24)
                    Color.black
                }
            }
    }
}
