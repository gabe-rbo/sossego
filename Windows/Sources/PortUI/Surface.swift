import Foundation
import PortDraw
import SwiftCrossUI

/// Um gesto cru do mouse, toque ou caneta, em pontos a partir do canto de cima da superfície.
public struct SurfacePointer: Equatable, Sendable {
    public enum Phase: Sendable { case began, moved, ended, hovered, left, scrolled }
    public enum Button: Sendable { case primary, secondary }

    public var phase: Phase
    public var button: Button
    public var location: CGPoint
    public var modifiers: EventModifiers
    /// Quanto a roda girou, em pontos.
    public var scroll: CGSize = .zero
    /// 2 no segundo clique de um clique duplo.
    public var clicks = 1
}

/// O que uma superfície faz. As duas implementações, Mac e Windows, recebem o mesmo.
struct SurfaceContent {
    var draw: (@MainActor (CGSize, EnvironmentValues) -> [DrawCommand])?
    /// Devolve se usou o gesto; se não, ele segue para quem está em volta.
    var pointer: (@MainActor (SurfacePointer) -> Bool)?
    /// Vê o mouse sem o tirar do que está atrás, e só fica com o que usar.
    var isPassThrough = false
    var link: CanvasLink?
    /// Um `Canvas` não desenha fora do seu tamanho; uma forma pode passar um pouco, com a borda.
    var isClipped = false
}

/// A view nativa. O SwiftCrossUI nunca troca o valor que a criou, só o ambiente; por isso o conteúdo vai por ele.
struct Surface: View {
    let content: SurfaceContent

    var body: some View { NativeSurface().environment(\.surfaceContent, UncheckedBox(content)) }
}

private struct SurfaceContentKey: EnvironmentKey {
    static let defaultValue = UncheckedBox(SurfaceContent())
}

extension EnvironmentValues {
    var surfaceContent: UncheckedBox<SurfaceContent> {
        get { self[SurfaceContentKey.self] }
        set { self[SurfaceContentKey.self] = newValue }
    }
}

/// Área desenhada em uma passada só.
public struct Canvas: View {
    private let draw: (inout GraphicsContext, CGSize) -> Void

    public init(
        opaque: Bool = false, rendersAsynchronously: Bool = false,
        renderer: @escaping (inout GraphicsContext, CGSize) -> Void
    ) {
        draw = renderer
    }

    private var link: CanvasLink?
    private var pointer: (@MainActor (SurfacePointer) -> Void)?

    /// Um desenho que se refaz sozinho, a pedido de `link`, sem passar pelo resto da tela, e que recebe o mouse.
    public init(
        link: CanvasLink?, pointer: (@MainActor (SurfacePointer) -> Void)?,
        renderer: @escaping (inout GraphicsContext, CGSize) -> Void
    ) {
        (draw, self.link, self.pointer) = (renderer, link, pointer)
    }

    public var body: some View { Surface(content: content) }

    static var lastEnvironment: EnvironmentValues?

    func commands(size: CGSize, _ environment: EnvironmentValues) -> [DrawCommand] {
        var context = GraphicsContext(environment: environment)
        draw(&context, size)
        return context.commands
    }

    private var content: SurfaceContent {
        var content = SurfaceContent(link: link, isClipped: true)
        content.draw = { size, environment in
            Self.lastEnvironment = environment
            return commands(size: size, environment)
        }
        if let pointer {
            content.pointer = { pointer($0); return true }
        }
        return content
    }
}

/// Manda um `Canvas` se redesenhar, uma vez ou a cada quadro.
@MainActor public final class CanvasLink {
    var redrawView: (() -> Void)?
    private let ticker = Ticker()

    public init() { ticker.onFrame = { [weak self] _ in self?.redraw() } }

    public func redraw() { redrawView?() }

    /// Enquanto ligado, desenha a cada quadro da tela.
    public var isAnimating: Bool {
        get { ticker.isRunning }
        set { ticker.isRunning = newValue }
    }
}
