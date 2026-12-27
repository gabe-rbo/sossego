#if os(Windows)
import Foundation
import UWP
import WinAppSDK
import WinSDK
import WinUI
import WindowsFoundation

/// Lê o mouse, o toque e a caneta em cima de um elemento do WinUI.
@MainActor final class PointerReader {
    /// Sem fundo, o Windows não entrega o mouse; o transparente basta.
    static let clear = SolidColorBrush(UWP.Color(a: 0, r: 0, g: 0, b: 0))

    var handler: (@MainActor (SurfacePointer) -> Bool)?
    private weak var element: FrameworkElement?
    private var gesture: SurfacePointer.Button?
    private var lastPress: (time: UInt64, place: CGPoint, count: Int)?

    /// Com `isPassThrough`, ouve no primeiro painel em volta que também contém o que está atrás do elemento.
    init(_ element: FrameworkElement, isPassThrough: Bool = false) {
        self.element = element
        guard isPassThrough else {
            listen(on: element)
            return
        }
        element.loaded.addHandler { [weak self, weak element] _, _ in
            guard let self, let element, self.isWaiting else { return }
            var around = element.parent as? Panel
            while let panel = around, panel.children.size < 2 { around = panel.parent as? Panel }
            guard let around else { return }
            self.isWaiting = false
            if around.background == nil { around.background = Self.clear }
            self.listen(on: around)
        }
    }
    private var isWaiting = true

    private func send(_ phase: SurfacePointer.Phase, _ event: PointerRoutedEventArgs, scroll: CGSize = .zero, clicks: Int = 1) -> Bool {
        guard let element, let point = try? event.getCurrentPoint(element) else { return false }
        let place = CGPoint(x: CGFloat(point.position.x), y: CGFloat(point.position.y))
        // De um painel em volta podem vir gestos de fora do elemento.
        if gesture == nil || phase == .began, phase != .left,
            !CGRect(x: 0, y: 0, width: element.actualWidth, height: element.actualHeight).contains(place) { return false }
        return handler?(SurfacePointer(
            phase: phase, button: gesture ?? .primary, location: place, modifiers: .pressed, scroll: scroll, clicks: clicks)) ?? false
    }

    private func listen(on target: FrameworkElement) {
        target.pointerPressed.addHandler { [weak self, weak target] _, event in
            guard let self, let target, let event, self.gesture == nil, let point = try? event.getCurrentPoint(target) else { return }
            self.gesture = point.properties.isRightButtonPressed ? .secondary : .primary
            let place = CGPoint(x: CGFloat(point.position.x), y: CGFloat(point.position.y))
            var count = 1
            if let last = self.lastPress, point.timestamp - last.time < UInt64(GetDoubleClickTime()) * 1000,
                hypot(place.x - last.place.x, place.y - last.place.y) < 5 { count = last.count + 1 }
            self.lastPress = (point.timestamp, place, count)
            guard self.send(.began, event, clicks: count) else { return self.gesture = nil }
            _ = try? target.capturePointer(event.pointer)
            event.handled = true
        }
        target.pointerMoved.addHandler { [weak self] _, event in
            guard let self, let event else { return }
            _ = self.send(self.gesture == nil ? .hovered : .moved, event)
        }
        target.pointerReleased.addHandler { [weak self, weak target] _, event in
            guard let self, let event, self.gesture != nil else { return }
            _ = self.send(.ended, event)
            self.gesture = nil
            try? target?.releasePointerCapture(event.pointer)
            event.handled = true
        }
        // O Windows pode tirar o mouse no meio do gesto; sem isto o jogo ficaria com ele preso.
        target.pointerCaptureLost.addHandler { [weak self] _, event in
            guard let self, let event, self.gesture != nil else { return }
            _ = self.send(.ended, event)
            self.gesture = nil
        }
        target.pointerExited.addHandler { [weak self] _, event in
            guard let self, let event, self.gesture == nil else { return }
            _ = self.send(.left, event)
        }
        target.pointerWheelChanged.addHandler { [weak self, weak target] _, event in
            guard let self, let target, let event, let point = try? event.getCurrentPoint(target) else { return }
            // Um clique da roda vale 120; o Mac manda perto de 40 pontos.
            let turn = CGFloat(point.properties.mouseWheelDelta) / 3
            if self.send(.scrolled, event, scroll: point.properties.isHorizontalMouseWheel
                ? CGSize(width: -turn, height: 0) : CGSize(width: 0, height: turn)) { event.handled = true }
        }
    }
}
#endif
