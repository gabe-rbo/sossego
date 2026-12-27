import Foundation

/// Uma conexão que entrega mensagens inteiras e em ordem. A de verdade é `NetworkLink`; nos testes, `MemoryLink`.
@MainActor
protocol RoomLink: AnyObject {
    var onMessage: ((Data) -> Void)? { get set }
    /// Chamado uma vez, se a conexão cair ou o outro lado a fechar. Não é chamado depois de `close`.
    var onClose: (() -> Void)? { get set }
    func send(_ message: Data)
    /// Entrega o que já foi mandado e fecha.
    func close()
}

/// Dois lados ligados na memória, na mesma ordem e com a mesma demora de uma volta do ciclo.
@MainActor
final class MemoryLink: RoomLink {
    var onMessage: ((Data) -> Void)?
    var onClose: (() -> Void)? { didSet { if !isOpen, wasDropped { wasDropped = false; onClose?() } } }
    private var wasDropped = false
    private weak var other: MemoryLink?
    private var isOpen = true

    static func pair() -> (MemoryLink, MemoryLink) {
        let (a, b) = (MemoryLink(), MemoryLink())
        (a.other, b.other) = (b, a)
        return (a, b)
    }

    func send(_ message: Data) {
        guard isOpen, let other else { return }
        Task { if other.isOpen { other.onMessage?(message) } }
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        guard let other else { return }
        Task {
            guard other.isOpen else { return }
            other.isOpen = false
            if let onClose = other.onClose { onClose() } else { other.wasDropped = true }
        }
    }
}
