import Foundation
import PortDraw
@_spi(Backends) import SwiftCrossUI

/// Texto com fonte e cor próprias, que serve tanto de view quanto dentro de um `Canvas`.
public struct Text: Equatable, Sendable {
    public var string: String
    var symbol: String?
    var ownFont: Font?
    var ownWeight: Font.Weight?
    var ownColor: Color?
    var isItalic = false
    var isUnderlined = false
    var isStruck = false
    /// Os pedaços, quando cada um tem a própria aparência, como um ícone no meio das palavras.
    var parts: [Text] = []

    @_disfavoredOverload public init<S: StringProtocol>(_ string: S) { self.string = String(string) }
    /// Um texto escrito no código, que pode levar outros textos e ícones dentro.
    public init(_ content: TextContent) {
        string = content.parts.map(\.string).joined()
        parts = content.parts.contains { $0 != Text(verbatim: $0.string) } ? content.parts : []
    }
    public init(verbatim string: String) { self.string = string }
    public init(_ image: Image) {
        string = ""
        symbol = image.symbol
    }
    /// O destaque do Markdown ainda não é desenhado; as palavras ficam.
    @_disfavoredOverload public init(_ string: AttributedString) { self.string = String(string.characters) }

    /// Os pedaços com o que este texto manda e eles não dizem; um só, se não há pedaços.
    var pieces: [Text] {
        parts.isEmpty ? [self] : parts.flatMap(\.pieces).map { part in
            part.with {
                $0.ownFont = $0.ownFont ?? ownFont
                $0.ownWeight = $0.ownWeight ?? ownWeight
                $0.ownColor = $0.ownColor ?? ownColor
                $0.isItalic = $0.isItalic || isItalic
                $0.isUnderlined = $0.isUnderlined || isUnderlined
                $0.isStruck = $0.isStruck || isStruck
            }
        }
    }

    private func with(_ change: (inout Text) -> Void) -> Text {
        var copy = self
        change(&copy)
        return copy
    }

    public func font(_ font: Font?) -> Text { with { $0.ownFont = font } }
    /// Sem o opcional, para ganhar do modificador igual que toda view tem.
    public func font(_ font: Font) -> Text { with { $0.ownFont = font } }
    public func fontWeight(_ weight: Font.Weight?) -> Text { with { $0.ownWeight = weight } }
    public func bold() -> Text { fontWeight(.bold) }
    public func italic() -> Text { with { $0.isItalic = true } }
    public func underline(_ isOn: Bool = true) -> Text { with { $0.isUnderlined = isOn } }
    public func strikethrough(_ isOn: Bool = true) -> Text { with { $0.isStruck = isOn } }
    public func foregroundStyle(_ color: Color) -> Text { with { $0.ownColor = color } }
    public func foregroundColor(_ color: Color?) -> Text { with { $0.ownColor = color } }
    /// Os algarismos já têm a mesma largura nas fontes usadas.
    public func monospacedDigit() -> Text { self }

    @MainActor func run(in environment: EnvironmentValues) -> TextRun {
        let font = (ownFont ?? environment.font).resolve(in: environment.fontResolutionContext)
        let design: TextRun.Design = font.pointSize.isSerifSize ? .serif : font.design == .monospaced ? .monospaced : .standard
        var run = TextRun(
            string: symbol ?? string, size: font.pointSize, weight: (ownWeight ?? font.weight).number,
            design: design, isItalic: isItalic || font.isItalic, isSymbol: symbol != nil)
        run.isUnderlined = isUnderlined
        run.isStruck = isStruck || environment.isStruck
        return run
    }
}

/// O que vai entre as aspas de um `Text`.
public struct TextContent: ExpressibleByStringInterpolation, Sendable {
    var parts: [Text]
    public init(stringLiteral value: String) { parts = [Text(verbatim: value)] }
    public init(stringInterpolation: StringInterpolation) { parts = stringInterpolation.parts }

    public struct StringInterpolation: StringInterpolationProtocol {
        var parts: [Text] = []
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { append(literal) }
        public mutating func appendInterpolation(_ text: Text) { parts += text.pieces }
        public mutating func appendInterpolation(_ image: Image) { parts.append(Text(image)) }
        @_disfavoredOverload public mutating func appendInterpolation<T>(_ value: T) { append("\(value)") }

        private mutating func append(_ words: String) {
            guard !words.isEmpty else { return }
            if let last = parts.last, last == Text(verbatim: last.string) {
                parts[parts.count - 1].string += words
            } else {
                parts.append(Text(verbatim: words))
            }
        }
    }
}

extension Font {
    /// Os desenhos de letra que faltam no SwiftCrossUI.
    public enum ExtraDesign: Sendable { case serif, rounded }

    /// A fonte do SwiftCrossUI não tem onde guardar a serifa: ela vai em um resto do tamanho, pequeno demais para
    /// aparecer. O Windows não tem letra arredondada, então `rounded` é a letra comum.
    public static func system(size: Double, weight: Weight? = nil, design: ExtraDesign) -> Font {
        system(size: design == .serif ? size.markedAsSerif : size, weight: weight, design: Design?.none)
    }
}

extension Font {
    public static func system(_ style: TextStyle, design: ExtraDesign, weight: Weight? = nil) -> Font {
        // Nenhum título dos jogos usa serifa com tamanho do sistema.
        system(style, weight: weight, design: Design?.none)
    }
    public func bold() -> Font { weight(.bold) }
}

extension Double {
    fileprivate var markedAsSerif: Double { (self * 64).rounded() / 64 + 1.0 / 1024 }
    fileprivate var isSerifSize: Bool { (self * 1024).truncatingRemainder(dividingBy: 16) == 1 }
}

extension Font.Weight {
    var number: Int32 {
        switch self {
        case .ultraLight: 200
        case .thin: 100
        case .light: 300
        case .regular: 400
        case .medium: 500
        case .semibold: 600
        case .bold: 700
        case .heavy: 800
        case .black: 900
        }
    }
}

/// Um ícone pelo nome. Os desenhos são nossos: os da Apple só podem ser usados nos sistemas dela.
public struct Image: Equatable, Sendable {
    let symbol: String
    /// Um desenho guardado, no lugar de um ícone.
    var picture: Picture?
    public init(systemName: String) { symbol = systemName }
    public init(decorative picture: Picture, scale: CGFloat) { (symbol, self.picture) = ("", picture) }

    /// Enche o espaço que recebe, em vez de ter o tamanho de uma letra.
    @MainActor public func resizable() -> some View { StretchedImage(image: self) }
}

private struct StretchedImage: View {
    let image: Image
    @Environment(\.foregroundColor) private var color

    var body: some View {
        Canvas { [image, color] context, size in
            var resolved = context.resolve(image)
            if let color { resolved.shading = .color(color) }
            context.draw(resolved, in: CGRect(origin: .zero, size: size))
        }
    }
}

extension Image: View {
    @MainActor public var body: some View { Text(self) }
}

extension Text: View {
    @MainActor public var body: some View { TextBody(text: self) }
}

extension EnvironmentValues {
    @Entry var isStruck = false
}

extension View {
    /// Risca os textos de dentro.
    @_disfavoredOverload
    public func strikethrough(_ isOn: Bool = true) -> some View { environment(\.isStruck, isOn) }
}

/// Palavras são um texto do sistema, que ele sabe ler em voz alta; ícones e letras com serifa são desenhados por nós.
private struct TextBody: View {
    let text: Text
    @Environment(\.self) private var environment

    var body: some View {
        let run = text.run(in: environment)
        if text.parts.contains(where: { $0.symbol != nil }) {
            // O sistema não sabe pôr um ícone no meio de um texto; assim ele não quebra de linha.
            HStack(spacing: 0) { ForEach(Array(text.pieces.enumerated()), id: \.offset) { $0.element } }
        } else if run.isSymbol || run.design == .serif || run.isUnderlined || run.isStruck {
            let size = DrawingSystem.measurer.size(of: run, width: .infinity)
            Canvas { context, size in context.draw(text, at: CGPoint(x: size.width / 2, y: size.height / 2)) }
                .frame(width: size.width, height: size.height)
        } else if let color = text.ownColor {
            plain.foregroundColor(color)
        } else {
            plain
        }
    }

    private var plain: some View {
        var words = Placed(SwiftCrossUI.Text(text.string))
        words.isText = true
        return words.font((text.ownFont ?? environment.font).weighted(text.ownWeight).slanted(text.isItalic))
    }
}

extension Font {
    fileprivate func weighted(_ weight: Weight?) -> Font { weight.map { self.weight($0) } ?? self }
    fileprivate func slanted(_ isItalic: Bool) -> Font { isItalic ? italic() : self }
}

extension Font {
    /// Os algarismos da Segoe UI já têm todos a mesma largura.
    public func monospacedDigit() -> Font { self }
}

/// O tamanho de uma linha de texto na letra do sistema, para achar lugar para um nome antes de desenhar.
public func textSize(_ string: String, size: CGFloat, weight: Font.Weight = .regular, design: Font.ExtraDesign? = nil) -> CGSize {
    let run = TextRun(string: string, size: size, weight: weight.number, design: design == .serif ? .serif : .standard)
    let box = DrawingSystem.measurer.size(of: run, width: .infinity)
    return CGSize(width: box.width.rounded(.up), height: box.height.rounded(.up))
}
