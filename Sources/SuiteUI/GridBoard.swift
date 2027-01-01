import AppKit
import SuiteCore
import SwiftUI

/// Posição de cada célula na tela.
public struct GridMetrics: Equatable, Sendable {
    public let size: GridSize
    /// Lado de uma célula, sempre em pontos inteiros para as linhas ficarem nítidas.
    public let cell: CGFloat

    /// O tabuleiro enche a janela, até em tela cheia. O limite só evita casas enormes nos tabuleiros de poucas casas.
    public static let largestCell: CGFloat = 160

    public init(size: GridSize, fitting available: CGSize, maximumCell: CGFloat = GridMetrics.largestCell) {
        self.size = size
        let side = min(available.width / CGFloat(size.columns), available.height / CGFloat(size.rows))
        cell = max(1, min(maximumCell, side).rounded(.down))
    }

    public var boardSize: CGSize {
        CGSize(width: cell * CGFloat(size.columns), height: cell * CGFloat(size.rows))
    }

    public func rect(_ p: GridPoint) -> CGRect {
        CGRect(x: CGFloat(p.column) * cell, y: CGFloat(p.row) * cell, width: cell, height: cell)
    }

    public func center(_ p: GridPoint) -> CGPoint {
        CGPoint(x: (CGFloat(p.column) + 0.5) * cell, y: (CGFloat(p.row) + 0.5) * cell)
    }

    public func point(at location: CGPoint) -> GridPoint? {
        let p = GridPoint(Int((location.y / cell).rounded(.down)), Int((location.x / cell).rounded(.down)))
        return size.contains(p) ? p : nil
    }
}

/// Um gesto do mouse ou trackpad sobre o tabuleiro.
public struct GridPointerEvent: Equatable, Sendable {
    public enum Phase: Sendable { case began, moved, ended }
    public enum Button: Sendable {
        case primary
        /// Botão direito, toque com dois dedos ou Control com clique.
        case secondary
    }

    public var phase: Phase
    public var button: Button
    /// `nil` quando o ponteiro sai do tabuleiro durante um arrasto.
    public var cell: GridPoint?
    public var location: CGPoint
    /// Arestas, vértices e outros alvos finos podem ser calculados com `location`.
    public var isShiftDown: Bool
}

/// Onde está o cursor do teclado.
struct GridCursor: Equatable {
    private(set) var cell: GridPoint
    private(set) var isVisible = false

    init(at cell: GridPoint) { self.cell = cell }

    /// O primeiro toque só mostra onde o cursor está. Depois, ele anda sem sair da grade.
    mutating func move(_ direction: GridDirection, in size: GridSize) {
        let next = cell.moved(direction)
        if isVisible, size.contains(next) { cell = next }
        isVisible = true
    }

    mutating func show() { isVisible = true }

    /// O ponteiro esconde o cursor e o leva para a célula tocada.
    mutating func touch(_ touched: GridPoint?) {
        isVisible = false
        if let touched { cell = touched }
    }

    /// Outro tabuleiro: volta ao começo, sem mudar se ele aparece ou não.
    mutating func restart(at start: GridPoint) { cell = start }
}

/// Tabuleiro retangular desenhado em uma passada só, com ponteiro, teclado e VoiceOver.
///
/// Setas movem o cursor; as outras teclas chegam em `onKey` com a célula do cursor.
public struct GridBoard<Overlay: View>: View {
    public typealias Draw = (inout GraphicsContext, GridMetrics) -> Void

    private let size: GridSize
    private let maximumCell: CGFloat
    private let cursorStart: GridPoint
    private let label: (GridPoint) -> String
    private let onPointer: (GridPointerEvent) -> Void
    private let onKey: (GridPoint, KeyPress) -> Bool
    private let draw: Draw
    private let overlay: (GridMetrics) -> Overlay
    private var cursorSize: CGFloat = 1

    @State private var cursor: GridCursor
    @FocusState private var isFocused: Bool

    /// - Parameters:
    ///   - cursorStart: onde o cursor do teclado começa, e para onde volta quando ela ou `size` muda. Escolha outra
    ///     célula se a do canto não faz parte do tabuleiro.
    ///   - label: descrição da célula para o VoiceOver, incluindo o conteúdo.
    ///   - onKey: devolva `true` se usou a tecla. Espaço é a ação principal do jogo.
    ///   - overlay: peças que precisam de animação própria, posicionadas com `GridMetrics`.
    public init(
        size: GridSize,
        maximumCell: CGFloat = GridMetrics.largestCell,
        cursorStart: GridPoint = GridPoint(0, 0),
        label: @escaping (GridPoint) -> String,
        onPointer: @escaping (GridPointerEvent) -> Void,
        onKey: @escaping (GridPoint, KeyPress) -> Bool,
        draw: @escaping Draw,
        @ViewBuilder overlay: @escaping (GridMetrics) -> Overlay
    ) {
        self.size = size
        self.maximumCell = maximumCell
        self.cursorStart = cursorStart
        _cursor = State(initialValue: GridCursor(at: cursorStart))
        self.label = label
        self.onPointer = onPointer
        self.onKey = onKey
        self.draw = draw
        self.overlay = overlay
    }

    public var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(size: size, fitting: proxy.size, maximumCell: maximumCell)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in draw(&context, metrics) }
                    .accessibilityLabel("Tabuleiro")
                    .accessibilityChildren { accessibleCells(metrics) }
                overlay(metrics)
                    .allowsHitTesting(false)
                if cursor.isVisible, isFocused {
                    let side = metrics.cell * cursorSize
                    Group {
                        if cursorSize < 1 {
                            Circle().strokeBorder(Theme.selection, lineWidth: 3)
                        } else {
                            RoundedRectangle(cornerRadius: side * 0.16).strokeBorder(Theme.selection, lineWidth: 3)
                        }
                    }
                    .frame(width: side, height: side)
                    .position(metrics.center(cursor.cell))
                    .allowsHitTesting(false)
                }
                PointerCatcher { phase, button, location, isShiftDown in
                    let cell = metrics.point(at: location)
                    if phase == .began {
                        isFocused = true
                        cursor.touch(cell)
                    }
                    onPointer(GridPointerEvent(
                        phase: phase, button: button, cell: cell, location: location, isShiftDown: isShiftDown))
                }
            }
            .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear { isFocused = true }
        .onChange(of: size) { cursor.restart(at: cursorStart) }
        .onChange(of: cursorStart) { cursor.restart(at: cursorStart) }
    }

    /// Cursor do teclado redondo e menor que a célula, para jogos em que ela é um ponto, como um canto ou uma
    /// ilha. `size` é a fração do lado da célula.
    public func roundCursor(size: CGFloat) -> GridBoard {
        var copy = self
        copy.cursorSize = size
        return copy
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
        if let direction {
            cursor.move(direction, in: size)
            return .handled
        }
        guard onKey(cursor.cell, press) else { return .ignored }
        cursor.show()
        return .handled
    }

    private func accessibleCells(_ metrics: GridMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(size.points, id: \.self) { p in
                Rectangle()
                    .frame(width: metrics.cell, height: metrics.cell)
                    .offset(x: metrics.rect(p).minX, y: metrics.rect(p).minY)
                    .accessibilityLabel(label(p))
                    .accessibilityAction { activate(p, .primary, metrics) }
                    .accessibilityAction(named: "Ação secundária") { activate(p, .secondary, metrics) }
            }
        }
    }

    private func activate(_ p: GridPoint, _ button: GridPointerEvent.Button, _ metrics: GridMetrics) {
        for phase in [GridPointerEvent.Phase.began, .ended] {
            onPointer(GridPointerEvent(
                phase: phase, button: button, cell: p, location: metrics.center(p), isShiftDown: false))
        }
    }
}

extension GridBoard where Overlay == EmptyView {
    public init(
        size: GridSize,
        maximumCell: CGFloat = GridMetrics.largestCell,
        cursorStart: GridPoint = GridPoint(0, 0),
        label: @escaping (GridPoint) -> String,
        onPointer: @escaping (GridPointerEvent) -> Void,
        onKey: @escaping (GridPoint, KeyPress) -> Bool,
        draw: @escaping Draw
    ) {
        self.init(size: size, maximumCell: maximumCell, cursorStart: cursorStart, label: label, onPointer: onPointer,
                  onKey: onKey, draw: draw, overlay: { _ in EmptyView() })
    }
}

// MARK: Ponteiro

/// O SwiftUI não entrega o botão secundário nem arrastos com ele, por isso esta camada em AppKit.
private struct PointerCatcher: NSViewRepresentable {
    typealias Handler = (GridPointerEvent.Phase, GridPointerEvent.Button, CGPoint, Bool) -> Void
    let handler: Handler

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) {
        view.handler = context.environment.isEnabled ? handler : nil
    }

    final class CatcherView: NSView {
        var handler: Handler?
        /// Botão do jogo e botão físico do gesto atual. Control com clique usa o esquerdo.
        private var gesture: (button: GridPointerEvent.Button, isRight: Bool)?

        override var isFlipped: Bool { true }

        private func send(_ phase: GridPointerEvent.Phase, _ event: NSEvent, isRight: Bool) {
            guard let gesture, gesture.isRight == isRight else { return }
            if phase == .ended { self.gesture = nil }
            handler?(phase, gesture.button, convert(event.locationInWindow, from: nil),
                     event.modifierFlags.contains(.shift))
        }

        private func press(_ button: GridPointerEvent.Button, _ event: NSEvent, isRight: Bool) {
            guard gesture == nil else { return } // Um botão por vez.
            gesture = (button, isRight)
            send(.began, event, isRight: isRight)
        }

        override func mouseDown(with event: NSEvent) {
            press(event.modifierFlags.contains(.control) ? .secondary : .primary, event, isRight: false)
        }
        override func mouseDragged(with event: NSEvent) { send(.moved, event, isRight: false) }
        override func mouseUp(with event: NSEvent) { send(.ended, event, isRight: false) }
        override func rightMouseDown(with event: NSEvent) { press(.secondary, event, isRight: true) }
        override func rightMouseDragged(with event: NSEvent) { send(.moved, event, isRight: true) }
        override func rightMouseUp(with event: NSEvent) { send(.ended, event, isRight: true) }
        override func menu(for event: NSEvent) -> NSMenu? { nil }
    }
}
