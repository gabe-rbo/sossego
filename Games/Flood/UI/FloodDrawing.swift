import FloodRules
import SuiteCore
import SuiteUI
import SwiftUI

/// As sete cores. Cada uma tem um sinal próprio, para ninguém depender só da cor.
enum FloodInk {
    private static let fills: [Color] = [
        Color(light: 0xD65C4F, dark: 0xC9544A), Color(light: 0xF2CB57, dark: 0xE3BB49), Color(light: 0x3F74B8, dark: 0x4176B8),
        Color(light: 0x79B56A, dark: 0x6CA65F), Color(light: 0x7B5296, dark: 0x7F569B), Color(light: 0x86D0D6, dark: 0x79C2C9),
        Color(light: 0xF0A8BE, dark: 0xE29BB1),
    ]
    private static let names = ["o vermelho", "o amarelo", "o azul", "o verde", "o roxo", "o turquesa", "o rosa"]
    private static let symbols = ["círculo", "quadrado", "triângulo", "losango", "cruz", "anel", "estrela"]
    /// Vermelho, azul e roxo são escuros: o sinal deles é claro.
    private static let isDark = [true, false, true, false, true, false, false]

    static func fill(_ color: Int) -> Color { fills[color] }
    static func mark(_ color: Int) -> Color { isDark[color] ? Color(white: 1, opacity: 0.72) : Color(white: 0.08, opacity: 0.58) }
    /// Com artigo, para o meio de uma frase.
    static func name(_ color: Int) -> String { names[color] }
    static func plainName(_ color: Int) -> String { String(names[color].dropFirst(2)) }
    static func symbolName(_ color: Int) -> String { symbols[color] }

    static func symbol(_ color: Int, in rect: CGRect) -> Path {
        let (side, middle) = (rect.width, CGPoint(x: rect.midX, y: rect.midY))
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: middle.x + x * side, y: middle.y + y * side) }
        func box(_ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: middle.x - width * side / 2, y: middle.y - height * side / 2, width: width * side, height: height * side)
        }
        return Path { path in
            switch color {
            case 0: path.addEllipse(in: box(0.8, 0.8))
            case 1: path.addRoundedRect(in: box(0.74, 0.74), cornerSize: CGSize(width: side * 0.08, height: side * 0.08))
            case 2: path.addLines([at(0, -0.42), at(0.46, 0.38), at(-0.46, 0.38)])
            case 3: path.addLines([at(0, -0.5), at(0.44, 0), at(0, 0.5), at(-0.44, 0)])
            case 4:
                path.addLines([
                    at(-0.14, -0.44), at(0.14, -0.44), at(0.14, -0.14), at(0.44, -0.14), at(0.44, 0.14), at(0.14, 0.14),
                    at(0.14, 0.44), at(-0.14, 0.44), at(-0.14, 0.14), at(-0.44, 0.14), at(-0.44, -0.14), at(-0.14, -0.14),
                ])
            case 5: path.addPath(Path(ellipseIn: box(0.66, 0.66)).strokedPath(StrokeStyle(lineWidth: side * 0.2)))
            default:
                path.addLines((0..<10).map { step in
                    let angle = Double(step) * .pi / 5, reach = step % 2 == 0 ? 0.52 : 0.22
                    return at(CGFloat(sin(angle) * reach), CGFloat(-cos(angle) * reach))
                })
            }
            if color != 5 { path.closeSubpath() }
        }
    }
}

/// O desenho da grade, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct FloodPainter {
    let state: FloodState

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let size = state.size, cells = state.cells, area = state.area, side = metrics.cell
        let whole = CGRect(origin: .zero, size: metrics.boardSize), corner = min(12, side * 0.4)

        var inside = context
        inside.clip(to: Path(roundedRect: whole, cornerRadius: corner))
        // Uma forma por cor, sem antialias, para não aparecer emenda entre casas vizinhas.
        for color in 0..<state.colors {
            let path = Path { path in
                for index in cells.indices where cells[index] == color { path.addRect(metrics.rect(size.point(index))) }
            }
            inside.fill(path, with: .color(FloodInk.fill(color)), style: FillStyle(antialiased: false))
        }
        // A área do canto fica lisa: o contorno já a distingue, e a cor dela está nos botões.
        for index in cells.indices where !area.contains(index) {
            let rect = metrics.rect(size.point(index)).insetBy(dx: side * 0.3, dy: side * 0.3)
            inside.fill(FloodInk.symbol(cells[index], in: rect), with: .color(FloodInk.mark(cells[index])))
        }

        guard !state.isUniform else { return }
        let shore = Path { path in
            for index in area {
                let point = size.point(index), rect = metrics.rect(point)
                for (direction, from, to) in [
                    (GridDirection.right, CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)),
                    (.left, CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)),
                    (.up, CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY)),
                    (.down, CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)),
                ] {
                    let next = point.moved(direction)
                    guard size.contains(next), !area.contains(size.index(next)) else { continue }
                    path.move(to: from)
                    path.addLine(to: to)
                }
            }
        }
        let width = max(1.5, side * 0.07)
        inside.stroke(shore, with: .color(.white), style: StrokeStyle(lineWidth: width * 2.4, lineCap: .round))
        inside.stroke(shore, with: .color(Color(white: 0.12)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// A grade no meio de uma partida.
struct FloodArtwork: View {
    private static let state: FloodState = {
        let rows = ["22204531", "22042513", "02223105", "42215034", "13220453", "50134221", "24501352", "31425014"]
        return FloodState(size: GridSize(rows: 8, columns: 8), cells: rows.flatMap { $0.map { $0.wholeNumberValue! } }, colors: 6, limit: 20)!
    }()

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.size, fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86), maximumCell: 64)
            Canvas { context, _ in FloodPainter(state: Self.state).draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
