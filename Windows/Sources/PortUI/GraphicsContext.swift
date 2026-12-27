import Foundation
import PortDraw
import SwiftCrossUI

/// O desenho livre do SwiftUI. Anota os comandos, e cada sistema os desenha depois.
///
/// É um valor, como o da Apple: uma cópia pode mudar de posição, recorte e transparência sem afetar o original, e as duas
/// desenham na mesma lista.
public struct GraphicsContext {
    final class Recorder {
        var commands: [DrawCommand] = []
        let environment: EnvironmentValues
        /// Procurar a versão clara ou escura custa caro para fazer a cada forma.
        var colors: [Color: RGBA] = [:]

        init(environment: EnvironmentValues) { self.environment = environment }
    }

    let recorder: Recorder
    var state = DrawState()

    init(environment: EnvironmentValues) { recorder = Recorder(environment: environment) }

    var commands: [DrawCommand] { recorder.commands }
    public var environment: EnvironmentValues { recorder.environment }

    public var opacity: Double {
        get { state.opacity }
        set { state.opacity = newValue }
    }
    public var blendMode: BlendMode {
        get { state.blendMode }
        set { state.blendMode = newValue }
    }
    public var transform: CGAffineTransform {
        get { state.transform }
        set { state.transform = newValue }
    }

    // MARK: Posição

    public mutating func translateBy(x: CGFloat, y: CGFloat) { state.transform = state.transform.translatedBy(x: x, y: y) }
    public mutating func scaleBy(x: CGFloat, y: CGFloat) { state.transform = state.transform.scaledBy(x: x, y: y) }
    public mutating func rotate(by angle: Angle) { state.transform = state.transform.rotated(by: angle.radians) }
    public mutating func concatenate(_ matrix: CGAffineTransform) { state.transform = matrix.concatenating(state.transform) }

    // MARK: Recorte, filtro e camada

    public mutating func clip(to path: Path, style: FillStyle = FillStyle()) {
        state.clips.append(ClipShape(path: path, isEvenOdd: style.isEOFilled, transform: state.transform))
    }

    public enum Filter: Sendable {
        case brightness(Double)
    }

    public mutating func addFilter(_ filter: Filter) {
        switch filter {
        case .brightness(let amount): state.brightness += amount
        }
    }

    public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {
        var layer = GraphicsContext(environment: recorder.environment)
        layer.recorder.colors = recorder.colors
        // Quem desenha na camada continua na mesma posição; a camada inteira só tem recorte, transparência e mistura.
        layer.state.transform = state.transform
        try content(&layer)
        var whole = state
        whole.transform = .identity
        recorder.commands.append(DrawCommand(.layer(layer.commands), whole))
    }

    // MARK: Cores

    public enum Shading: Sendable {
        case color(Color)
        case linearGradient(Gradient, startPoint: CGPoint, endPoint: CGPoint)
        case radialGradient(Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat)
        case resolved(Paint)
    }

    public func resolve(_ shading: Shading) -> Shading { .resolved(paint(shading)) }

    private func rgba(_ color: Color) -> RGBA {
        if let known = recorder.colors[color] { return known }
        let environment = UncheckedBox(recorder.environment)
        // As telas só desenham na thread principal; `Canvas` garante isso.
        let resolved = MainActor.assumeIsolated { UncheckedBox(color.resolve(in: environment.value)) }.value
        let value = RGBA(red: resolved.red, green: resolved.green, blue: resolved.blue, alpha: resolved.opacity)
        recorder.colors[color] = value
        return value
    }

    private func paint(_ shading: Shading) -> Paint {
        func stops(_ gradient: Gradient) -> [PaintStop] {
            gradient.stops.map { PaintStop(color: rgba($0.color), location: $0.location) }
        }
        return switch shading {
        case .color(let color): .solid(rgba(color))
        case .linearGradient(let gradient, let from, let to): .linear(stops(gradient), from: from, to: to)
        case .radialGradient(let gradient, let center, let start, let end):
            .radial(stops(gradient), center: center, startRadius: start, endRadius: end)
        case .resolved(let paint): paint
        }
    }

    // MARK: Formas

    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        guard !path.isEmpty else { return }
        var state = state
        state.isAntialiased = style.isAntialiased
        recorder.commands.append(DrawCommand(.fill(path, paint(shading), isEvenOdd: style.isEOFilled), state))
    }

    public func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) {
        stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth))
    }

    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        guard !path.isEmpty, style.lineWidth > 0 else { return }
        recorder.commands.append(DrawCommand(.stroke(path, paint(shading), style), state))
    }

    // MARK: Texto e ícones

    public struct ResolvedText {
        let run: TextRun
        public var shading: Shading
        /// Os pedaços de um texto de várias aparências, em uma linha só. Um sem cor própria usa a do texto.
        var pieces: [(run: TextRun, shading: Shading?)] = []

        public func measure(in size: CGSize) -> CGSize {
            guard !pieces.isEmpty else { return DrawingSystem.measurer.size(of: run, width: size.width) }
            let sizes = pieces.map { DrawingSystem.measurer.size(of: $0.run, width: .infinity) }
            return CGSize(width: sizes.reduce(0) { $0 + $1.width }, height: sizes.map(\.height).max() ?? 0)
        }
    }

    public struct ResolvedImage {
        let run: TextRun
        var picture: Picture?
        public var shading: Shading?
        public var size: CGSize { picture?.size ?? DrawingSystem.measurer.size(of: run, width: .infinity) }
    }

    public func resolve(_ text: Text) -> ResolvedText {
        let environment = UncheckedBox(recorder.environment)
        let run = MainActor.assumeIsolated { text.run(in: environment.value) }
        var resolved = ResolvedText(run: run, shading: .color(text.ownColor ?? recorder.environment.foregroundColor ?? .portPrimary))
        if !text.parts.isEmpty {
            resolved.pieces = text.pieces.map { piece in
                (MainActor.assumeIsolated { piece.run(in: environment.value) }, piece.ownColor.map { .color($0) })
            }
        }
        return resolved
    }

    public func resolve(_ image: Image) -> ResolvedImage {
        ResolvedImage(run: TextRun(string: image.symbol, size: 17, isSymbol: true), picture: image.picture)
    }

    public func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(resolve(text), at: point, anchor: anchor)
    }

    public func draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {
        let size = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity))
        place(text, CGRect(
            x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height))
    }

    public func draw(_ text: Text, in rect: CGRect) { draw(resolve(text), in: rect) }
    public func draw(_ text: ResolvedText, in rect: CGRect) { place(text, rect) }

    public func draw(_ image: Image, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(resolve(image), at: point, anchor: anchor)
    }

    public func draw(_ image: ResolvedImage, at point: CGPoint, anchor: UnitPoint = .center) {
        let size = image.size
        draw(image, in: CGRect(
            x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height))
    }

    public func draw(_ image: Image, in rect: CGRect) { draw(resolve(image), in: rect) }

    /// O ícone enche o retângulo, como uma imagem.
    public func draw(_ image: ResolvedImage, in rect: CGRect) {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return }
        if let picture = image.picture {
            recorder.commands.append(DrawCommand(.picture(picture, in: rect), state))
            return
        }
        var run = image.run
        run.size *= min(rect.width / size.width, rect.height / size.height)
        place(run, image.shading ?? .color(.portPrimary), rect)
    }

    private func place(_ text: ResolvedText, _ box: CGRect) {
        guard !text.pieces.isEmpty else { return place(text.run, text.shading, box) }
        var x = box.minX
        for piece in text.pieces {
            let size = DrawingSystem.measurer.size(of: piece.run, width: .infinity)
            place(piece.run, piece.shading ?? text.shading, CGRect(
                x: x, y: box.minY + (box.height - size.height) / 2, width: size.width, height: size.height))
            x += size.width
        }
    }

    private func place(_ run: TextRun, _ shading: Shading, _ box: CGRect) {
        guard !run.string.isEmpty else { return }
        recorder.commands.append(DrawCommand(.text(run, paint(shading), box: box), state))
    }
}

struct UncheckedBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

extension Color {
    /// A cor do texto comum: preta no claro, branca no escuro.
    static let portPrimary = Color.adaptive(light: Color(white: 0, opacity: 0.85), dark: Color(white: 1, opacity: 0.85))
}

/// O do SwiftCrossUI não pode ser criado fora dele.
public struct Gradient: Hashable, Sendable {
    public struct Stop: Hashable, Sendable {
        public var color: Color
        public var location: CGFloat
        public init(color: Color, location: CGFloat) { (self.color, self.location) = (color, location) }
    }

    public var stops: [Stop]
    public init(stops: [Stop]) { self.stops = stops }
    public init(colors: [Color]) {
        stops = colors.enumerated().map { Stop(color: $1, location: CGFloat($0) / CGFloat(max(1, colors.count - 1))) }
    }
}
