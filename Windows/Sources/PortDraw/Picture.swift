import Foundation

/// Um desenho guardado, para aparecer muitas vezes. Cada sistema o transforma em imagem uma vez só.
public final class Picture: Equatable, @unchecked Sendable {
    public let commands: [DrawCommand]
    /// Em pontos.
    public let size: CGSize
    /// Pixels por ponto da imagem guardada.
    public let scale: CGFloat
    /// A imagem do sistema. Só a thread principal, que é quem desenha, mexe nela.
    public var cache: AnyObject?

    public init(commands: [DrawCommand], size: CGSize, scale: CGFloat) {
        (self.commands, self.size, self.scale) = (commands, size, scale)
    }

    public static func == (a: Picture, b: Picture) -> Bool { a === b }

    /// Os mesmos comandos, já no lugar, e mais claros.
    public func commands(in rect: CGRect, brightness: CGFloat = 0) -> [DrawCommand] {
        let place = CGAffineTransform(
            a: rect.width / max(size.width, 1e-6), b: 0, c: 0, d: rect.height / max(size.height, 1e-6), tx: rect.minX, ty: rect.minY)
        return commands.map { $0.placed(place, brightness) }
    }
}

extension DrawCommand {
    fileprivate func placed(_ place: CGAffineTransform, _ brightness: CGFloat) -> DrawCommand {
        var copy = self
        copy.state.brightness += brightness
        for index in copy.state.clips.indices { copy.state.clips[index].transform = state.clips[index].transform.concatenating(place) }
        // O que está em uma camada já traz a própria posição.
        if case .layer(let inside) = kind {
            copy.kind = .layer(inside.map { $0.placed(place, brightness) })
        } else {
            copy.state.transform = state.transform.concatenating(place)
        }
        return copy
    }
}
