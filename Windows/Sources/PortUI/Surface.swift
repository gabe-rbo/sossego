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
    var pointer: (@MainActor (SurfacePointer) -> Void)?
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

    public var body: some View {
        Surface(content: SurfaceContent(draw: { [draw] size, environment in
            var context = GraphicsContext(environment: environment)
            draw(&context, size)
            return context.commands
        }))
    }
}
