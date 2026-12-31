import PortUI

extension View {
    /// No Windows as páginas passam com os botões, as setas, as bolinhas ou um arrasto.
    func passesPages(_ turn: @escaping (Int) -> Void) -> some View { self }
}
