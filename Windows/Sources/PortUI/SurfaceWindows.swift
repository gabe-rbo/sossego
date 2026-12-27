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

struct NativeSurface: WinUIElementRepresentable {
    func makeCoordinator() -> SurfacePainter { SurfacePainter() }

    func makeWinUIElement(context: Context) -> WinUI.Canvas {
        DrawingSystem.measurer = DirectWriteMeasurer()
        DrawingSystem.copy = { text in Array(text.utf16).withUnsafeBufferPointer { wd_copy_text($0.baseAddress, Int32($0.count)) } }
        return context.coordinator.panel
    }

    func updateWinUIElement(_ element: WinUI.Canvas, context: Context) {
        context.coordinator.update(context.environment.surfaceContent.value, context.environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, winUIElement: WinUI.Canvas, context: Context) -> ViewSize {
        ViewSize(proposal.width ?? 10, proposal.height ?? 10)
    }
}

/// Um painel com uma imagem do tamanho dele, em que o Direct2D desenha.
@MainActor final class SurfacePainter {
    let panel = WinUI.Canvas()
    private var content = SurfaceContent()
    private var environment: EnvironmentValues?
    private let picture = WinUI.Image()
    private var target: OpaquePointer?
    /// Em pixels.
    private var targetSize: (Int32, Int32) = (0, 0)
    private var isQueued = false
    private var reader: PointerReader?

    init() {
        panel.children.append(picture)
        panel.sizeChanged.addHandler { [weak self] _, _ in self?.setNeedsDisplay() }
        panel.loaded.addHandler { [weak self] _, _ in self?.setNeedsDisplay() }
    }

    isolated deinit { if let target { wd_surface_destroy(target) } }

    func update(_ content: SurfaceContent, _ environment: EnvironmentValues) {
        self.content = content
        content.link?.redrawView = { [weak self] in self?.setNeedsDisplay() }
        self.environment = environment
        panel.isHitTestVisible = content.pointer != nil && !content.isPassThrough
        panel.background = panel.isHitTestVisible ? PointerReader.clear : nil
        if content.pointer != nil, reader == nil { reader = PointerReader(panel, isPassThrough: content.isPassThrough) }
        reader?.handler = content.pointer
        setNeedsDisplay()
    }

    private func later(_ action: @escaping () -> Void) { _ = try? panel.dispatcherQueue.tryEnqueue(action) }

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
        let (width, height) = (panel.actualWidth, panel.actualHeight)
        guard let draw = content.draw, let environment, width >= 1, height >= 1 else { return }
        let scale = panel.xamlRoot?.rasterizationScale ?? 1
        let size = (Int32((width * scale).rounded(.up)), Int32((height * scale).rounded(.up)))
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
        let commands = draw(CGSize(width: width, height: height), environment)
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
                isItalic: isItalic ? 1 : 0, isUnderlined: isUnderlined ? 1 : 0, isStruck: isStruck ? 1 : 0)
            body(&text)
        }
    }
}

extension WDMatrix {
    fileprivate init(_ t: CGAffineTransform) {
        self.init(a: Float(t.a), b: Float(t.b), c: Float(t.c), d: Float(t.d), tx: Float(t.tx), ty: Float(t.ty))
    }
}

private final class PictureCache {
    let bitmap: OpaquePointer
    init(_ bitmap: OpaquePointer) { self.bitmap = bitmap }
    deinit { wd_picture_destroy(bitmap) }
}

@MainActor private struct Direct2DRenderer {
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
            with(path, isEvenOdd: isEvenOdd) { wd_fill(surface, $0, state.isAntialiased ? 1 : 0) }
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
        case .picture(let picture, let rect):
            if state.brightness == 0, let bitmap = bitmap(of: picture) {
                wd_draw_picture(surface, bitmap, Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height), Float(state.opacity))
                return
            }
            // Mais clara, por um instante, a figura é desenhada traço a traço.
            for command in picture.commands(in: rect, brightness: state.brightness) {
                var command = command
                command.state.opacity *= state.opacity
                command.state.transform = command.state.transform.concatenating(state.transform)
                for index in command.state.clips.indices {
                    command.state.clips[index].transform = command.state.clips[index].transform.concatenating(state.transform)
                }
                self.draw([command])
            }
        case .layer: break
        }
    }

    /// A imagem fica na placa de vídeo enquanto o desenho existir. Se a placa some, é feita outra.
    private func bitmap(of picture: Picture) -> OpaquePointer? {
        if let cache = picture.cache as? PictureCache, wd_picture_is_current(cache.bitmap) != 0 { return cache.bitmap }
        let size = (Int32((picture.size.width * picture.scale).rounded(.up)), Int32((picture.size.height * picture.scale).rounded(.up)))
        guard size.0 > 0, size.1 > 0, wd_begin_picture(surface, size.0, size.1, Float(picture.scale)) != 0 else { return nil }
        draw(picture.commands)
        guard let bitmap = wd_end_picture(surface) else { return nil }
        picture.cache = PictureCache(bitmap)
        return bitmap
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
