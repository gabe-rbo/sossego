import Foundation

/// Uma cor já resolvida para o modo claro ou escuro, em sRGB.
public struct RGBA: Hashable, Sendable {
    public var red, green, blue, alpha: Float
    public init(red: Float, green: Float, blue: Float, alpha: Float) {
        (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha)
    }
}

public struct PaintStop: Equatable, Sendable {
    public var color: RGBA
    public var location: CGFloat
    public init(color: RGBA, location: CGFloat) { (self.color, self.location) = (color, location) }
}

public enum Paint: Equatable, Sendable {
    case solid(RGBA)
    case linear([PaintStop], from: CGPoint, to: CGPoint)
    case radial([PaintStop], center: CGPoint, startRadius: CGFloat, endRadius: CGFloat)
}

/// Um trecho de texto com uma aparência só.
public struct TextRun: Hashable, Sendable {
    /// Os mesmos valores do CSS e do DirectWrite, de 100 a 900.
    public enum Design: Int32, Sendable { case standard, serif, rounded, monospaced, pictures }

    public var string: String
    public var size: CGFloat
    public var weight: Int32
    public var design: Design
    public var isItalic: Bool
    /// O texto é o nome de um ícone, desenhado por nós, e não palavras.
    public var isSymbol: Bool
    public var isUnderlined = false
    public var isStruck = false

    public init(
        string: String, size: CGFloat, weight: Int32 = 400, design: Design = .standard, isItalic: Bool = false,
        isSymbol: Bool = false
    ) {
        self.string = string
        self.size = size
        self.weight = weight
        self.design = design
        self.isItalic = isItalic
        self.isSymbol = isSymbol
    }
}

public enum BlendMode: Int32, Sendable { case normal, destinationIn, destinationOut }

public struct ClipShape: Equatable, Sendable {
    public var path: Path
    public var isEvenOdd: Bool
    public var transform: CGAffineTransform
    public init(path: Path, isEvenOdd: Bool, transform: CGAffineTransform) {
        (self.path, self.isEvenOdd, self.transform) = (path, isEvenOdd, transform)
    }
}

/// O que vale para um desenho: posição, recortes e transparência.
public struct DrawState: Equatable, Sendable {
    public var transform = CGAffineTransform.identity
    public var clips: [ClipShape] = []
    public var opacity: CGFloat = 1
    public var blendMode = BlendMode.normal
    /// Quanto clarear, de 0 a 1.
    public var brightness: CGFloat = 0
    public var isAntialiased = true
    public init() {}
}

public struct DrawCommand: Equatable, Sendable {
    public indirect enum Kind: Equatable, Sendable {
        case fill(Path, Paint, isEvenOdd: Bool)
        case stroke(Path, Paint, StrokeStyle)
        /// `box` diz onde o texto quebra e alinha; o texto começa no canto de cima.
        case text(TextRun, Paint, box: CGRect)
        case picture(Picture, in: CGRect)
        /// Desenhado à parte e só então posto na tela, com a transparência e a mistura do estado.
        case layer([DrawCommand])
    }

    public var kind: Kind
    public var state: DrawState
    public init(_ kind: Kind, _ state: DrawState) { (self.kind, self.state) = (kind, state) }
}

/// Quem sabe medir texto em cada sistema.
public protocol TextMeasurer: Sendable {
    /// O tamanho do texto quebrado em linhas de até `width`.
    func size(of run: TextRun, width: CGFloat) -> CGSize
}

public enum DrawingSystem {
    /// Escolhido uma vez, ao abrir o app, antes de qualquer desenho.
    nonisolated(unsafe) public static var measurer: any TextMeasurer = RoughMeasurer()
    /// Põe um texto na área de transferência.
    nonisolated(unsafe) public static var copy: (String) -> Void = { _ in }
}

/// Uma estimativa, para os testes que não têm sistema de texto.
public struct RoughMeasurer: TextMeasurer {
    public init() {}
    public func size(of run: TextRun, width: CGFloat) -> CGSize {
        if run.isSymbol { return CGSize(width: run.size * 1.2, height: run.size * 1.2) }
        let whole = CGFloat(run.string.count) * run.size * 0.55
        let lines = width > 0 && width.isFinite ? max(1, (whole / width).rounded(.up)) : 1
        return CGSize(width: lines > 1 ? width : whole, height: lines * run.size * 1.25)
    }
}
