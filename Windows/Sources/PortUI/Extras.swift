import Foundation
import PortDraw
import SwiftCrossUI

// Mais do que as telas usam do SwiftUI e o SwiftCrossUI não tem.

// MARK: Pilhas que viram

public struct HStackLayout: Sendable {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) { (self.alignment, self.spacing) = (alignment, spacing) }
}

public struct VStackLayout: Sendable {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) { (self.alignment, self.spacing) = (alignment, spacing) }
}

/// Uma pilha deitada ou em pé, conforme o espaço.
@MainActor public struct AnyLayout {
    private enum Kind { case across(HStackLayout), down(VStackLayout) }
    private let kind: Kind
    public init(_ layout: HStackLayout) { kind = .across(layout) }
    public init(_ layout: VStackLayout) { kind = .down(layout) }

    @ViewBuilder public func callAsFunction<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        switch kind {
        case .across(let layout): HStack(alignment: layout.alignment, spacing: layout.spacing) { content() }
        case .down(let layout): VStack(alignment: layout.alignment, spacing: layout.spacing) { content() }
        }
    }
}

// MARK: Medidas

extension GeometryProxy {
    /// Só o tamanho é conhecido.
    public func frame(in space: CoordinateSpace) -> CGRect { CGRect(origin: .zero, size: size) }
}

extension View {
    public func onGeometryChange<T: Equatable>(
        for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void
    ) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.whenChanged(of: transform(proxy), initial: true) { _, value in action(value) }
            }
        }
    }

    public func safeAreaInset<V: View>(
        edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = 0, @ViewBuilder content: () -> V
    ) -> some View {
        let inset = content()
        return VStack(alignment: alignment, spacing: spacing) {
            if edge == .top { inset }
            self
            if edge == .bottom { inset }
        }
    }

    public func ignoresSafeArea() -> some View { self }
}

public enum VerticalEdge: Sendable { case top, bottom }

// MARK: Rolagem

public enum ScrollIndicatorVisibility: Sendable { case automatic, visible, hidden, never }

extension View {
    public func scrollIndicators(_ visibility: ScrollIndicatorVisibility) -> some View { self }
    public func scrollBounceBehavior(_ behavior: ScrollBounceBehavior, axes: Axis.Set = .vertical) -> some View { self }
    public func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View { AnchoredScroll(base: self, isAtEnd: anchor == .bottom) }
}

public enum ScrollBounceBehavior: Sendable { case automatic, always, basedOnSize }

private struct AnchoredScroll<Base: View>: View {
    let base: Base
    let isAtEnd: Bool
    @State private var proxy = ScrollViewProxy()

    var body: some View { base.findsScroller(for: proxy).onAppear { if isAtEnd { proxy.scrollToEnd?() } } }
}

/// Onde uma lista está rolada. Os jogos só pedem o fim dela.
@MainActor public struct ScrollPosition {
    let proxy = ScrollViewProxy()
    public init(edge: Edge) {}
    public func scrollTo(edge: Edge) { proxy.scrollToEnd?() }
}

extension View {
    public func scrollPosition(_ position: Binding<ScrollPosition>) -> some View { findsScroller(for: position.wrappedValue.proxy) }
}

// MARK: Linhas de formulário

public struct LabeledContent<Content: View>: View {
    private let title: String
    private let content: Content
    public init(_ title: String, @ViewBuilder content: () -> Content) { (self.title, self.content) = (title, content()) }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 6) { content }
        }
    }
}

extension LabeledContent where Content == Text {
    // Direto nos campos: o construtor de views embrulharia o texto em outro tipo.
    public init(_ title: String, value: String) { (self.title, content) = (title, Text(value)) }
}

// MARK: Barra de progresso

public struct ProgressView: View {
    /// `nil` enquanto não se sabe quanto falta.
    private let fraction: Double?
    @Environment(\.portTint) private var tint
    public init() { fraction = nil }
    public init(value: Double, total: Double = 1) { fraction = total > 0 ? min(1, max(0, value / total)) : 0 }

    public var body: some View {
        if let fraction { bar(fraction) } else { SwiftCrossUI.ProgressView() }
    }

    private func bar(_ fraction: Double) -> some View {
        Canvas { [tint] context, size in
            let track = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: track, cornerRadius: size.height / 2), with: .color(Color.primary.opacity(0.12)))
            guard fraction > 0 else { return }
            let done = CGRect(x: 0, y: 0, width: max(size.height, size.width * fraction), height: size.height)
            context.fill(Path(roundedRect: done, cornerRadius: size.height / 2), with: .color(tint ?? .accentColor))
        }
        .frame(height: 6)
    }
}

extension EnvironmentValues {
    @Entry var portTint: Color? = nil
}

extension View {
    /// A cor do que se destaca: botões principais e barras.
    public func tint(_ color: Color?) -> some View { environment(\.portTint, color) }
}

// MARK: Tempo

public struct AnimationTimelineSchedule: Sendable {
    let isPaused: Bool
    public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> Self { Self(isPaused: paused) }
    public static var animation: Self { Self(isPaused: false) }
}

public struct TimelineContext { public let date: Date }

/// Refaz o conteúdo a cada quadro, enquanto não está em pausa.
public struct TimelineView<Content: View>: View {
    private let schedule: AnimationTimelineSchedule
    private let content: (TimelineContext) -> Content
    @State private var date = Date()

    public init(_ schedule: AnimationTimelineSchedule, @ViewBuilder content: @escaping (TimelineContext) -> Content) {
        (self.schedule, self.content) = (schedule, content)
    }

    public var body: some View {
        content(TimelineContext(date: date))
            .background { FrameClock(isRunning: !schedule.isPaused) { _ in date = Date() } }
    }
}

// MARK: Janelinhas

extension View {
    /// Abre no meio da janela, com um botão para fechar: o SwiftCrossUI não tem balões presos a um botão.
    public func popover<V: View>(
        isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect, arrowEdge: Edge? = nil,
        @ViewBuilder content: @escaping () -> V
    ) -> some View {
        sheet(isPresented: isPresented) {
            VStack(alignment: .trailing, spacing: 0) {
                content()
                Button("Fechar") { isPresented.wrappedValue = false }.padding(12)
            }
            .takesKeys()
        }
    }

    public func menuStyle(_ style: MenuStyle) -> some View { self }
    public func menuIndicator(_ visibility: MenuIndicatorVisibility) -> some View { self }
}

public enum PopoverAttachmentAnchor: Sendable { case rect }
public enum MenuStyle: Sendable { case automatic, button, borderlessButton }
public enum MenuIndicatorVisibility: Sendable { case automatic, visible, hidden }

/// Um botão que abre uma lista de escolhas.
public struct Menu<Label: View, Content: View>: View {
    private let label: Label
    private let content: () -> Content
    @State private var isOpen = false

    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        (self.content, self.label) = (content, label())
    }

    public var body: some View {
        Button { isOpen = true } label: { label }
            .popover(isPresented: $isOpen) {
                VStack(alignment: .leading, spacing: 8) { content() }
                    .buttonStyle(.borderless).padding(16).frame(minWidth: 220)
            }
    }
}

extension Menu where Label == SwiftUILabel {
    public init(_ title: String, systemImage: String, @ViewBuilder content: @escaping () -> Content) {
        (self.content, label) = (content, SwiftUILabel(title, systemImage: systemImage))
    }
}

// MARK: Botões em destaque

public enum GlassButtonStyle: Sendable {
    case glass, glassProminent, borderedProminent
    /// Os que continuam legíveis quando indisponíveis. Aqui todo botão já é assim, e são os mesmos de cima.
    case action, mainAction, borderedAction

    var isProminent: Bool { self != .glass && self != .action }
}

/// O botão comum, que aqui já é legível.
public enum LegibleButton: Sendable { case legible }

extension EnvironmentValues {
    @Entry var isProminent = false
    /// O botão já se enfraquece sozinho quando está indisponível.
    @Entry var dimsItself = false
}

extension Button {
    /// Continua sendo um botão, para ainda poder ganhar um atalho.
    public func buttonStyle(_ style: GlassButtonStyle) -> StyledButton<Content> { StyledButton(button: self, style: style) }
}

public struct StyledButton<Content: View>: View {
    let button: Button<Content>
    let style: GlassButtonStyle
    public var body: some View { AnyView(button).buttonStyle(style) }

    public func controlSize(_ size: ControlSize) -> Self { self }
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View {
        keyboardShortcut(KeyboardShortcut(key: key, modifiers: modifiers))
    }
    public func keyboardShortcut(_ shortcut: KeyboardShortcut) -> some View {
        self.shortcut(shortcut.key, shortcut.modifiers, action: button.press)
    }
}

/// Um botão com desenho próprio, que continua legível quando desativado.
public enum DrawnButton: Sendable { case drawn }

extension View {
    /// O que não se pode usar agora: mais claro, mas ainda legível. Aqui a cor não se apaga, como no Mac.
    public func available(_ isAvailable: Bool) -> some View { opacity(isAvailable ? 1 : 0.8) }
    public func buttonStyle(_ style: DrawnButton) -> some View { DimmedButton(button: self) }
    public func buttonStyle(_ style: LegibleButton) -> some View { self }
}

private struct DimmedButton<Base: View>: View {
    let button: Base
    @Environment(\.isEnabled) private var isEnabled
    var body: some View { button.available(isEnabled).buttonStyle(.plain).environment(\.dimsItself, true) }
}

/// Agrupa vidros vizinhos no Mac; aqui não muda nada.
public struct GlassEffectContainer<Content: View>: View {
    private let content: Content
    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { content }
}

extension View {
    /// O vidro do Mac vira o botão comum do Windows; o principal fica pintado.
    public func buttonStyle(_ style: GlassButtonStyle) -> some View {
        environment(\.isProminent, style.isProminent).buttonStyle(style.isProminent ? .plain : .bordered)
    }
}

// MARK: Recorte

extension View {
    /// O que cai fora de `rect` some. As máscaras dos jogos são todas assim, e o `preparar.py` as escreve deste jeito.
    public func clipped(to rect: CGRect) -> some View {
        offset(x: -rect.minX, y: -rect.minY)
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .clipped()
            .offset(x: rect.minX, y: rect.minY)
    }

    /// Só os primeiros `width` pontos aparecem; o espaço ocupado continua o mesmo.
    public func clipped(toWidth width: CGFloat) -> some View {
        GeometryReader { place in
            self.frame(width: place.size.width, height: place.size.height)
                .clipped(to: CGRect(x: 0, y: 0, width: width, height: place.size.height))
        }
    }
    public func compositingGroup() -> some View { self }
    public func drawingGroup() -> some View { self }
}

// MARK: Efeitos de posição

/// Sem animação, quem se anima vai direto ao valor final.
public protocol Animatable {
    associatedtype AnimatableData
    var animatableData: AnimatableData { get set }
}

public struct ProjectionTransform: Sendable {
    let transform: CGAffineTransform
    public init(_ transform: CGAffineTransform) { self.transform = transform }
}

/// Aqui só desloca, que é o que os jogos fazem com ele.
@MainActor public protocol GeometryEffect: ViewModifier, Animatable {
    func effectValue(size: CGSize) -> ProjectionTransform
}

extension GeometryEffect {
    @ViewBuilder public func body(content: Content) -> some View {
        let move = effectValue(size: .zero).transform
        content.offset(x: move.tx, y: move.ty)
    }
}

// MARK: Imagens guardadas

/// Um `Canvas` com tamanho, que também sabe virar imagem.
public struct SizedCanvas: View {
    let canvas: Canvas
    let size: CGSize
    public var body: some View { canvas.frame(width: whole(size.width), height: whole(size.height)) }
}

extension Canvas {
    public func frame(width: CGFloat, height: CGFloat) -> SizedCanvas {
        SizedCanvas(canvas: self, size: CGSize(width: width, height: height))
    }
}

/// Guarda um desenho para ser copiado muitas vezes.
@MainActor public final class ImageRenderer {
    private let content: SizedCanvas
    public var scale: CGFloat = 1
    public init(content: SizedCanvas) { self.content = content }

    /// `nil` antes de a primeira superfície aparecer, quando ainda não se sabe com que cores desenhar.
    public var cgImage: Picture? {
        guard let environment = Canvas.lastEnvironment else { return nil }
        // Como no Mac, uma imagem guardada sai sempre com as cores do modo claro.
        return Picture(
            commands: content.canvas.commands(size: content.size, environment.with(\.colorScheme, .light)), size: content.size,
            scale: scale)
    }
}
