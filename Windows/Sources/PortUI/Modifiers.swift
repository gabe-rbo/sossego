import Foundation
import PortDraw
@_spi(Backends) import SwiftCrossUI

// O que as telas usam do SwiftUI com outro nome ou outra forma no SwiftCrossUI.

extension State {
    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }
}

// MARK: ViewModifier

@MainActor public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = ModifierContent
    @ViewBuilder func body(content: Content) -> Body
}

/// O que um `ViewModifier` recebe como conteúdo.
public struct ModifierContent: View {
    let view: AnyView
    public var body: some View { view }
}

extension View {
    public func modifier<M: ViewModifier>(_ modifier: M) -> some View {
        ModifiedView(base: self, modifier: ModifierBox(modifier))
    }
}

private struct ModifiedView<Base: View, M: ViewModifier>: View {
    let base: Base
    let modifier: ModifierBox<M>

    var body: some View { modifier.value.body(content: ModifierContent(view: AnyView(base))) }
}

/// Faz o `@State` e o `@Environment` de um modificador valerem como os de uma view.
private struct ModifierBox<M: ViewModifier>: ObservableProperty {
    let value: M
    private let links = Links()

    private final class Links {
        let changes = Publisher()
        var kept: [Cancellable] = []
        var isLinked = false
    }

    init(_ value: M) { self.value = value }

    private var fields: [any DynamicProperty] { Mirror(reflecting: value).children.compactMap { $0.value as? any DynamicProperty } }

    /// Só a primeira cópia é observada; as seguintes herdam dela o que está guardado.
    var didChange: Publisher {
        if !links.isLinked {
            links.isLinked = true
            links.kept = fields.compactMap { ($0 as? any ObservableProperty).map { links.changes.link(toUpstream: $0.didChange) } }
        }
        return links.changes
    }

    func update(with environment: EnvironmentValues, previousValue: Self?) {
        let old = previousValue?.fields
        for (index, field) in fields.enumerated() { update(field, environment, old?[index]) }
    }

    private func update<P: DynamicProperty>(_ property: P, _ environment: EnvironmentValues, _ old: (any DynamicProperty)?) {
        property.update(with: environment, previousValue: old as? P)
    }
}

// MARK: Medidas em CGFloat

extension View {
    @_disfavoredOverload
    public func padding(_ amount: CGFloat) -> some View { padding(whole(amount)) }
    @_disfavoredOverload
    public func padding(_ edges: Edge.Set, _ amount: CGFloat) -> some View { padding(edges, whole(amount)) }
}

// MARK: Mudanças

extension View {
    /// O `onChange` dos jogos; o `preparar.py` troca o nome. O do SwiftCrossUI guarda o valor em um `@State`, e cada
    /// mudança refaz mais uma vez tudo o que está dentro dele: com vários em volta de um jogo, a tela não parava.
    public func whenChanged<Value: Equatable>(
        of value: Value, initial: Bool = false, _ action: @escaping (Value, Value) -> Void
    ) -> some View { ChangeView(body: TupleView1(self), value: value, isInitial: initial, action: action) }

    public func whenChanged<Value: Equatable>(
        of value: Value, initial: Bool = false, _ action: @escaping () -> Void
    ) -> some View { ChangeView(body: TupleView1(self), value: value, isInitial: initial) { _, _ in action() } }
}

private struct ChangeView<Base: View, Value: Equatable>: View {
    let body: TupleView1<Base>
    let value: Value
    let isInitial: Bool
    let action: (Value, Value) -> Void
    @State private var last = Last()

    /// Guarda sem avisar ninguém.
    final class Last: SwiftCrossUI.ObservableObject { var value: Value? }

    func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        let old = last.value
        last.value = value
        if let old { if old != value { action(old, value) } } else if isInitial { action(value, value) }
        return defaultComputeLayout(
            widget, children: children, proposedSize: proposedSize, environment: environment, backend: backend)
    }
}

// MARK: Cores e fontes

extension View {
    public func foregroundStyle(_ color: Color) -> some View { foregroundColor(color) }
    /// Um ícone de duas cores sai com a do fundo dele, e a figura fica vazada.
    public func foregroundStyle(_ figure: Color, _ ground: Color) -> some View { foregroundColor(ground) }
    public func background(_ color: Color) -> some View { background { color } }
    // As teclas chegam aos jogos sem passar pelo foco da janela (`KeyCenter`); no Windows, a versão do SwiftCrossUI fecha o app.
    public func focusable() -> some View { self }
    public func focusable(_ isFocusable: Bool) -> some View { self }
    @_disfavoredOverload
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        frame(width: width.map { whole($0) }, height: height.map { whole($0) }, alignment: alignment)
    }
    @_disfavoredOverload
    public func font(_ font: Font?) -> some View { ifLet(font) { view, font in view.font(font) } }
    /// Os algarismos já têm a mesma largura nas fontes usadas.
    public func monospacedDigit() -> some View { self }
    /// O clarão de quem é atingido na Coroa Partida; o empurrão continua.
    public func brightness(_ amount: Double) -> some View { self }
    /// Quem encolhe é o texto, no remendo do SwiftCrossUI, e só quando há um limite de linhas.
    public func minimumScaleFactor(_ factor: CGFloat) -> some View { environment(\.minimumTextScale, Double(factor)) }
    public func controlSize(_ size: ControlSize) -> some View { self }
    public func fontDesign(_ design: Font.ExtraDesign) -> some View { self }
}

public enum ControlSize: Sendable { case mini, small, regular, large, extraLarge }

extension Color {
    /// Texto comum, que acompanha o modo claro ou escuro.
    public static let primary = Color.portPrimary
    public static let secondary = Color.portPrimary.opacity(0.6)
    public static let tertiary = Color.portPrimary.opacity(0.35)
    public static let quaternary = Color.portPrimary.opacity(0.18)
    public static let accentColor = Color.blue
    public static let tint = Color.blue
    /// O fundo de uma barra presa à borda da janela.
    public static let bar = Color.adaptive(light: Color(white: 0.96), dark: Color(white: 0.17))

    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        // Cada componente cai, sobe e volta a cair a um terço de volta dos outros.
        func part(_ shift: Double) -> Double {
            let place = (shift + hue * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(place, 4 - place, 1)))
        }
        self.init(red: part(5), green: part(3), blue: part(1), opacity: opacity)
    }

    public enum ShadowStyle: Sendable {
        case shadow
        public static func drop(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> Self { .shadow }
    }
    /// Sem sombra, como nas outras views.
    public func shadow(_ style: ShadowStyle) -> Color { self }

    public enum RGBColorSpace: Sendable { case sRGB }
    public init(_ space: RGBColorSpace, red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.init(red: red, green: green, blue: blue, opacity: opacity)
    }

    /// Entre esta cor e outra, em cada um dos modos, claro e escuro.
    public func mix(with other: Color, by fraction: Double) -> Color {
        // As telas só misturam cores ao desenhar, na thread principal, quando já existe uma superfície.
        MainActor.assumeIsolated { mixed(with: other, by: fraction) }
    }

    @MainActor private func mixed(with other: Color, by fraction: Double) -> Color {
        guard let environment = Canvas.lastEnvironment else { return self }
        func mixed(_ scheme: ColorScheme) -> Color {
            let environment = environment.with(\.colorScheme, scheme)
            let (a, b) = (resolve(in: environment), other.resolve(in: environment))
            func between(_ a: Float, _ b: Float) -> Double { Double(a) + (Double(b) - Double(a)) * fraction }
            return Color(red: between(a.red, b.red), green: between(a.green, b.green), blue: between(a.blue, b.blue),
                         opacity: between(a.opacity, b.opacity))
        }
        return .adaptive(light: mixed(.light), dark: mixed(.dark))
    }
}

/// Aqui todo estilo é uma cor.
public func AnyShapeStyle(_ color: Color) -> Color { color }

// MARK: Movimento

/// O SwiftCrossUI não anima mudanças de layout: tudo aparece já no lugar. O movimento desenhado em `Canvas` continua.
public struct Animation: Equatable, Sendable {
    public static let `default` = Animation()
    public static let linear = Animation()
    public static let easeIn = Animation()
    public static let easeOut = Animation()
    public static let easeInOut = Animation()
    public static let smooth = Animation()
    public static let snappy = Animation()
    public static let bouncy = Animation()
    public static let spring = Animation()
    public static func timingCurve(_ a: Double, _ b: Double, _ c: Double, _ d: Double, duration: Double = 0.35) -> Animation { Animation() }
    public static func linear(duration: Double) -> Animation { Animation() }
    public static func easeIn(duration: Double) -> Animation { Animation() }
    public static func easeOut(duration: Double) -> Animation { Animation() }
    public static func easeInOut(duration: Double) -> Animation { Animation() }
    public static func smooth(duration: Double) -> Animation { Animation() }
    public static func snappy(duration: Double, extraBounce: Double = 0) -> Animation { Animation() }
    public static func bouncy(duration: Double, extraBounce: Double = 0) -> Animation { Animation() }
    public static func spring(duration: Double = 0.5, bounce: Double = 0) -> Animation { Animation() }
    public static func spring(response: Double, dampingFraction: Double) -> Animation { Animation() }
    public func delay(_ delay: Double) -> Animation { self }
    public func repeatForever(autoreverses: Bool = true) -> Animation { self }
    public func speed(_ speed: Double) -> Animation { self }
}

@discardableResult
public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result { try body() }

extension View {
    public func animation<V: Equatable>(_ animation: Animation?, value: V) -> some View { self }
}

extension EnvironmentValues {
    @Entry public var accessibilityReduceMotion = false
    @Entry public var accessibilityDifferentiateWithoutColor = false
    /// Se a janela está na frente.
    @Entry public var appearsActive = true
    public var displayScale: CGFloat { windowScaleFactor }
}

// MARK: Leitor de telas

// O Narrador lê botões, textos e campos. O conteúdo dos tabuleiros ainda não chega a ele.
public struct AccessibilityTraits: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let isHeader = Self(rawValue: 1)
    public static let isSelected = Self(rawValue: 2)
    public static let isButton = Self(rawValue: 4)
    public static let updatesFrequently = Self(rawValue: 8)
    public static let isImage = Self(rawValue: 16)
    public static let isStaticText = Self(rawValue: 32)
    public static let isModal = Self(rawValue: 64)
    public static let allowsDirectInteraction = Self(rawValue: 128)
}

public enum AccessibilityChildBehavior: Sendable { case combine, contain, ignore }

public enum AccessibilityNotification {
    public struct Announcement {
        public init(_ text: String) {}
        public func post() {}
    }
}

extension View {
    public func accessibilityLabel(_ text: String) -> some View { self }
    public func accessibilityLabel(_ text: Text) -> some View { self }
    public func accessibilityValue(_ text: String) -> some View { self }
    public func accessibilityHint(_ text: String) -> some View { self }
    public func accessibilityHidden(_ isHidden: Bool) -> some View { self }
    public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
    public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> some View { self }
    public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> some View { self }
    public func accessibilityAction(_ action: @escaping () -> Void) -> some View { self }
    public func accessibilityAction(named name: String, _ action: @escaping () -> Void) -> some View { self }
    public func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View { self }
    public func accessibilityActions<V: View>(@ViewBuilder _ content: () -> V) -> some View { self }
}

/// Nenhuma view. Serve a parâmetros que recebem uma função.
@MainActor public func nothing<T>(_: T) -> EmptyView { EmptyView() }

// MARK: Entradas e saídas

/// O SwiftCrossUI não anima a chegada nem a saída de uma view: elas acontecem na hora.
public struct AnyTransition: Sendable {
    public static let opacity = Self(), identity = Self(), slide = Self(), scale = Self()
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> Self { Self() }
    public static func move(edge: Edge) -> Self { Self() }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> Self { Self() }
    public static func offset(_ size: CGSize) -> Self { Self() }
    public static func asymmetric(insertion: Self, removal: Self) -> Self { Self() }
    public func combined(with other: Self) -> Self { self }
}

public struct ContentTransition: Sendable {
    public static let opacity = Self(), identity = Self(), interpolate = Self()
    public static func numericText(value: Double = 0) -> Self { Self() }
    public static func numericText(countsDown: Bool) -> Self { Self() }
}

extension View {
    public func transition(_ transition: AnyTransition) -> some View { self }
    /// Aqui um texto que não cabe perde sempre o fim.
    public func truncationMode(_ mode: TextTruncation) -> some View { self }
    public func contentTransition(_ transition: ContentTransition) -> some View { self }
}

extension View where Self: Equatable {
    /// Só se refaz quando o valor muda. As barras de um jogo em tempo real dependem disto para não custar a cada quadro.
    public func equatable() -> some View { EquatableView(body: TupleView1(self)) }
}

public enum TextTruncation: Sendable { case head, middle, tail }

private struct EquatableView<Base: View & Equatable>: View {
    let body: TupleView1<Base>
    @State private var kept = Kept()

    /// O que o conteúdo recebe de fora e pode mudar sem o valor mudar.
    struct Surroundings: Equatable {
        let scheme: ColorScheme, font: Font, color: Color?, scale: Double, isEnabled: Bool
        init(_ environment: EnvironmentValues) {
            scheme = environment.colorScheme
            font = environment.font
            color = environment.foregroundColor
            scale = environment.windowScaleFactor
            isEnabled = environment.isEnabled
        }
    }

    /// Guarda sem avisar ninguém.
    final class Kept: SwiftCrossUI.ObservableObject {
        var value: Base?
        var surroundings: Surroundings?
        var results: [ProposedViewSize: ViewLayoutResult] = [:]
        /// A medida com que o conteúdo está arrumado agora.
        var current: ProposedViewSize?
        var isCommitted = false
    }

    func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        let surroundings = Surroundings(environment)
        if kept.value != body.view0 || kept.surroundings != surroundings { kept.results = [:] }
        // Uma medida de sondagem não mexe no conteúdo; a definitiva só pode ser poupada se ele já estiver nela.
        if let result = kept.results[proposedSize], environment.allowLayoutCaching || kept.current == proposedSize { return result }
        (kept.value, kept.surroundings) = (body.view0, surroundings)
        // Uma parte que muda de tamanho sozinha pede outra conta.
        let resize = environment.onResize
        let result = defaultComputeLayout(
            widget, children: children, proposedSize: proposedSize,
            environment: environment.with(\.onResize) { [kept] size in
                kept.results = [:]
                resize(size)
            }, backend: backend)
        kept.results[proposedSize] = result
        kept.current = environment.allowLayoutCaching ? nil : proposedSize
        kept.isCommitted = false
        return result
    }

    func commit<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: B
    ) {
        guard !kept.isCommitted else { return }
        kept.isCommitted = true
        defaultCommit(widget, children: children, layout: layout, environment: environment, backend: backend)
    }
}
