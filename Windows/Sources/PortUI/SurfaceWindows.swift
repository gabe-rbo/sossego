#if os(Windows)
import CWinRT
import PortDraw
import SwiftCrossUI
import UWP
import WinAppSDK
import WinDraw
import WinSDK
@_spi(WinRTInternal) import WinUI
import WinUIBackend
import WindowsFoundation

struct Surface: WinUIElementRepresentable {
    let content: SurfaceContent

    func makeWinUIElement(context: Context) -> SurfaceElement {
        DrawingSystem.measurer = DirectWriteMeasurer()
        return SurfaceElement()
    }

    func updateWinUIElement(_ element: SurfaceElement, context: Context) {
        element.update(content, context.environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, winUIElement: SurfaceElement, context: Context) -> ViewSize {
        ViewSize(proposal.width ?? 10, proposal.height ?? 10)
    }
}

/// Um painel com uma imagem do tamanho dele, em que o Direct2D desenha.
final class SurfaceElement: WinUI.Canvas {
    private var content = SurfaceContent()
    private var environment: EnvironmentValues?
    private let picture = WinUI.Image()
    private var target: OpaquePointer?
    /// Em pixels.
    private var targetSize: (Int32, Int32) = (0, 0)
    private var gesture: SurfacePointer.Button?
    private var lastPress: (time: UInt64, place: CGPoint, count: Int)?
    private var heldKeys: Set<Int32> = []
    private var isQueued = false

    override init() {
        super.init()
        children.append(picture)
        sizeChanged.addHandler { [weak self] _, _ in self?.setNeedsDisplay() }
        loaded.addHandler { [weak self] _, _ in self?.setNeedsDisplay() }
        listen()
    }

    deinit { if let target { wd_surface_destroy(target) } }

    func update(_ content: SurfaceContent, _ environment: EnvironmentValues) {
        let wantsFocus = content.focusRequest != self.content.focusRequest
        self.content = content
        self.environment = environment
        isHitTestVisible = content.pointer != nil || content.key != nil
        // Sem fundo, o Windows não entrega o mouse; o transparente basta.
        background = isHitTestVisible ? SolidColorBrush(UWP.Color(a: 0, r: 0, g: 0, b: 0)) : nil
        isTabStop = content.key != nil
        useSystemFocusVisuals = false
        setNeedsDisplay()
        if wantsFocus { later { [weak self] in _ = try? self?.focus(.programmatic) } }
    }

    private func later(_ action: @escaping () -> Void) { _ = try? dispatcherQueue.tryEnqueue(action) }

    /// Várias mudanças seguidas viram um desenho só.
    func setNeedsDisplay() {
        guard !isQueued else { return }
        isQueued = true
        later { [weak self] in
            self?.isQueued = false
            self?.redraw()
        }
    }

    // MARK: Desenho

    private func redraw(retrying: Bool = true) {
        guard let draw = content.draw, let environment, actualWidth >= 1, actualHeight >= 1 else { return }
        let scale = xamlRoot?.rasterizationScale ?? 1
        let size = (Int32((actualWidth * scale).rounded(.up)), Int32((actualHeight * scale).rounded(.up)))
        if target == nil || size != targetSize {
            if let target { wd_surface_destroy(target) }
            target = nil
            let source = SurfaceImageSource(size.0, size.1, false)
            guard let pointer: UnsafeMutablePointer<__x_ABI_CMicrosoft_CUI_CXaml_CMedia_CImaging_CISurfaceImageSource> = source._getABI() else { return }
            target = wd_surface_create(UnsafeMutableRawPointer(pointer), size.0, size.1)
            targetSize = size
            picture.source = source
            picture.width = Double(size.0) / scale
            picture.height = Double(size.1) / scale
        }
        guard let target else { return }
        let commands = draw(CGSize(width: actualWidth, height: actualHeight), environment)
        var result = wd_begin(target, Float(scale))
        if result == 0 {
            Direct2DRenderer(surface: target).draw(commands)
            result = wd_end(target)
        }
        if result != 0, retrying {
            // A placa de vídeo pode ter sumido por um instante: abre tudo outra vez.
            wd_surface_destroy(target)
            self.target = nil
            redraw(retrying: false)
        }
    }

    // MARK: Mouse, toque e caneta

    private func send(_ phase: SurfacePointer.Phase, _ point: WinAppSDK.PointerPoint, scroll: CGSize = .zero, clicks: Int = 1) {
        content.pointer?(SurfacePointer(
            phase: phase, button: gesture ?? .primary,
            location: CGPoint(x: CGFloat(point.position.x), y: CGFloat(point.position.y)),
            modifiers: .pressed, scroll: scroll, clicks: clicks))
    }

    private func listen() {
        pointerPressed.addHandler { [weak self] _, event in
            guard let self, let event, self.gesture == nil, let point = try? event.getCurrentPoint(self) else { return }
            if self.content.key != nil { _ = try? self.focus(.pointer) }
            self.gesture = point.properties.isRightButtonPressed ? .secondary : .primary
            _ = try? self.capturePointer(event.pointer)
            let place = CGPoint(x: CGFloat(point.position.x), y: CGFloat(point.position.y))
            var count = 1
            if let last = self.lastPress, point.timestamp - last.time < UInt64(GetDoubleClickTime()) * 1000,
               hypot(place.x - last.place.x, place.y - last.place.y) < 5 { count = last.count + 1 }
            self.lastPress = (point.timestamp, place, count)
            self.send(.began, point, clicks: count)
            event.handled = true
        }
        pointerMoved.addHandler { [weak self] _, event in
            guard let self, let event, let point = try? event.getCurrentPoint(self) else { return }
            self.send(self.gesture == nil ? .hovered : .moved, point)
        }
        pointerReleased.addHandler { [weak self] _, event in
            guard let self, let event, self.gesture != nil, let point = try? event.getCurrentPoint(self) else { return }
            self.send(.ended, point)
            self.gesture = nil
            try? self.releasePointerCapture(event.pointer)
            event.handled = true
        }
        // O Windows pode tirar o mouse no meio do gesto; sem isto o jogo ficaria com ele preso.
        pointerCaptureLost.addHandler { [weak self] _, event in
            guard let self, let event, self.gesture != nil, let point = try? event.getCurrentPoint(self) else { return }
            self.send(.ended, point)
            self.gesture = nil
        }
        pointerExited.addHandler { [weak self] _, event in
            guard let self, let event, self.gesture == nil, let point = try? event.getCurrentPoint(self) else { return }
            self.send(.left, point)
        }
        pointerWheelChanged.addHandler { [weak self] _, event in
            guard let self, let event, let point = try? event.getCurrentPoint(self) else { return }
            // Um clique da roda vale 120; o Mac manda perto de 40 pontos.
            let turn = CGFloat(point.properties.mouseWheelDelta) / 3
            self.send(.scrolled, point, scroll: point.properties.isHorizontalMouseWheel
                ? CGSize(width: -turn, height: 0) : CGSize(width: 0, height: turn))
        }
        keyDown.addHandler { [weak self] _, event in
            guard let self, let event else { return }
            let isRepeat = !self.heldKeys.insert(event.key.rawValue).inserted
            if self.key(event, isRepeat ? .repeat : .down) { event.handled = true }
        }
        keyUp.addHandler { [weak self] _, event in
            guard let self, let event else { return }
            self.heldKeys.remove(event.key.rawValue)
            if self.key(event, .up) { event.handled = true }
        }
        gotFocus.addHandler { [weak self] _, _ in self?.content.focusChanged?(true) }
        lostFocus.addHandler { [weak self] _, _ in
            self?.heldKeys = []
            self?.content.focusChanged?(false)
        }
    }

    // MARK: Teclado

    private func key(_ event: KeyRoutedEventArgs, _ phase: KeyPress.Phases) -> Bool {
        guard let handler = content.key, let (key, characters) = Self.read(UInt32(event.key.rawValue)) else { return false }
        return handler(KeyPress(key: key, characters: characters, modifiers: .pressed, phase: phase))
    }

    private static let special: [UInt32: KeyEquivalent] = [
        0x26: .upArrow, 0x28: .downArrow, 0x25: .leftArrow, 0x27: .rightArrow, 0x2E: .deleteForward, 0x24: .home,
        0x23: .end, 0x21: .pageUp, 0x22: .pageDown, 0x08: .delete, 0x1B: .escape, 0x0D: .return, 0x20: .space, 0x09: .tab,
    ]

    /// A tecla e o que ela escreve no teclado da pessoa, seja ABNT2 ou outro.
    private static func read(_ code: UInt32) -> (KeyEquivalent, String)? {
        if let key = special[code] { return (key, String(key.character)) }
        func text(_ held: [Int32]) -> String {
            var state = [UInt8](repeating: 0, count: 256)
            for key in held { state[Int(key)] = 0x80 }
            var buffer = [WCHAR](repeating: 0, count: 8)
            // O 4 impede que a consulta estrague um acento que a pessoa está digitando.
            let count = ToUnicode(UINT(code), MapVirtualKeyW(UINT(code), 0), state, &buffer, 8, 4)
            return count > 0 ? String(decoding: buffer.prefix(Int(count)), as: UTF16.self) : ""
        }
        guard let plain = text([]).first else { return nil }
        return (KeyEquivalent(plain), text(EventModifiers.pressed.contains(.shift) ? [0x10] : []))
    }
}

extension EventModifiers {
    /// O que está apertado agora.
    static var pressed: EventModifiers {
        func isDown(_ key: Int32) -> Bool { GetKeyState(key) < 0 }
        var result: EventModifiers = []
        if isDown(0x10) { result.insert(.shift) }
        if isDown(0x11) { result.formUnion([.control, .command]) }
        if isDown(0x12) { result.insert(.option) }
        return result
    }
}

// MARK: Direct2D

struct DirectWriteMeasurer: TextMeasurer {
    func size(of run: TextRun, width: CGFloat) -> CGSize {
        if run.isSymbol { return Symbols.size(of: run) }
        var (w, h): (Float, Float) = (0, 0)
        run.withText { wd_measure($0, width.isFinite ? Float(width) : 0, &w, &h) }
        return CGSize(width: CGFloat(w), height: CGFloat(h))
    }
}

extension TextRun {
    fileprivate func withText(_ body: (UnsafePointer<WDText>) -> Void) {
        Array(string.utf16).withUnsafeBufferPointer { units in
            guard let start = units.baseAddress else { return }
            var text = WDText(
                text: start, length: Int32(units.count), size: Float(size), weight: weight, design: design.rawValue,
                isItalic: isItalic ? 1 : 0)
            body(&text)
        }
    }
}

extension WDMatrix {
    fileprivate init(_ t: CGAffineTransform) {
        self.init(a: Float(t.a), b: Float(t.b), c: Float(t.c), d: Float(t.d), tx: Float(t.tx), ty: Float(t.ty))
    }
}

private struct Direct2DRenderer {
    let surface: OpaquePointer

    func draw(_ commands: [DrawCommand]) {
        var clips: [ClipShape] = []
        for command in commands {
            // Comandos seguidos costumam ter o mesmo recorte: só troca o que mudou.
            let shared = zip(clips, command.state.clips).prefix { $0 == $1 }.count
            for _ in shared..<clips.count { wd_pop_clip(surface) }
            for clip in command.state.clips[shared...] {
                with(clip.path, isEvenOdd: clip.isEvenOdd) { wd_push_clip(surface, $0, WDMatrix(clip.transform)) }
            }
            clips = command.state.clips
            draw(command)
        }
        for _ in clips { wd_pop_clip(surface) }
    }

    private func draw(_ command: DrawCommand) {
        let state = command.state
        let blend = state.blendMode.rawValue
        // Uma mistura diferente se faz com a forma inteira de uma vez, em uma camada.
        if case .layer(let inside) = command.kind {
            wd_push_layer(surface)
            Direct2DRenderer(surface: surface).draw(inside)
            wd_pop_layer(surface, Float(state.opacity), blend)
            return
        }
        if blend != 0 { wd_push_layer(surface) }
        wd_set_transform(surface, WDMatrix(state.transform))
        paint(command.kind, state)
        if blend != 0 { wd_pop_layer(surface, 1, blend) }
    }

    private func paint(_ kind: DrawCommand.Kind, _ state: DrawState) {
        switch kind {
        case .fill(let path, let paint, let isEvenOdd):
            use(paint, state)
            with(path, isEvenOdd: isEvenOdd) { wd_fill(surface, $0) }
        case .stroke(let path, let paint, let style):
            use(paint, state)
            with(path, isEvenOdd: false) { shape in with(style) { wd_stroke(surface, shape, $0) } }
        case .text(let run, let paint, let box):
            if run.isSymbol {
                for var command in Symbols.commands(for: run, paint: paint, in: box) {
                    wd_set_transform(surface, WDMatrix(command.state.transform.concatenating(state.transform)))
                    command.state = state
                    self.paint(command.kind, state)
                }
                return
            }
            use(paint, state)
            run.withText { wd_text(surface, $0, Float(box.minX), Float(box.minY), Float(box.width) + 1) }
        case .layer: break
        }
    }

    private func use(_ paint: Paint, _ state: DrawState) {
        let opacity = Float(state.opacity), lift = Float(state.brightness)
        func stop(_ color: RGBA, _ location: CGFloat = 0) -> WDStop {
            WDStop(red: min(1, color.red + lift), green: min(1, color.green + lift), blue: min(1, color.blue + lift),
                   alpha: color.alpha, location: Float(location))
        }
        switch paint {
        case .solid(let color): wd_paint_solid(surface, stop(color), opacity)
        case .linear(let stops, let from, let to):
            let list = stops.map { stop($0.color, $0.location) }
            wd_paint_linear(surface, list, Int32(list.count), Float(from.x), Float(from.y), Float(to.x), Float(to.y), opacity)
        case .radial(let stops, let center, let start, let end):
            // O Direct2D sempre começa no centro.
            let list = stops.map { stop($0.color, end > 0 ? (start + $0.location * (end - start)) / end : $0.location) }
            wd_paint_radial(surface, list, Int32(list.count), Float(center.x), Float(center.y), Float(end), opacity)
        }
    }

    private func with(_ style: StrokeStyle, _ body: (UnsafePointer<WDStroke>) -> Void) {
        style.dash.map { Float($0) }.withUnsafeBufferPointer { dash in
            var stroke = WDStroke(
                width: Float(style.lineWidth), miterLimit: Float(style.miterLimit), dashPhase: Float(style.dashPhase),
                cap: style.lineCap.rawValue, join: style.lineJoin.rawValue, dash: dash.baseAddress, dashCount: Int32(dash.count))
            body(&stroke)
        }
    }

    private func with(_ path: Path, isEvenOdd: Bool, _ body: (OpaquePointer) -> Void) {
        for shape in shapes(path, isEvenOdd: isEvenOdd) {
            body(shape)
            wd_shape_destroy(shape)
        }
    }

    private func shapes(_ path: Path, isEvenOdd: Bool) -> [OpaquePointer] {
        var result: [OpaquePointer] = []
        if !path.elements.isEmpty, let shape = plain(path, isEvenOdd: isEvenOdd) { result.append(shape) }
        for item in path.derived {
            switch item {
            case .stroked(let inner, let style):
                for shape in shapes(inner, isEvenOdd: false) {
                    with(style) { if let outline = wd_shape_stroked(shape, $0) { result.append(outline) } }
                    wd_shape_destroy(shape)
                }
            case .union(let a, let b):
                var parts = shapes(a, isEvenOdd: false) + shapes(b, isEvenOdd: false)
                while parts.count > 1 {
                    let (first, second) = (parts.removeFirst(), parts.removeFirst())
                    if let joined = wd_shape_union(first, second) { parts.insert(joined, at: 0) }
                    wd_shape_destroy(first)
                    wd_shape_destroy(second)
                }
                result += parts
            }
        }
        return result
    }

    private func plain(_ path: Path, isEvenOdd: Bool) -> OpaquePointer? {
        var verbs: [UInt8] = []
        var points: [Float] = []
        verbs.reserveCapacity(path.elements.count)
        func add(_ verb: UInt8, _ list: CGPoint...) {
            verbs.append(verb)
            for p in list { points += [Float(p.x), Float(p.y)] }
        }
        for element in path.elements {
            switch element {
            case .move(let p): add(0, p)
            case .line(let p): add(1, p)
            case .quadCurve(let p, let c): add(2, c, p)
            case .curve(let p, let c, let d): add(3, c, d, p)
            case .closeSubpath: add(4)
            }
        }
        return wd_shape_create(verbs, Int32(verbs.count), points, isEvenOdd ? 1 : 0)
    }
}
#endif
