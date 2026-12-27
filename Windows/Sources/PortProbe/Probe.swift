import DefaultBackend
import PortUI

@main
struct Probe: App {
    #if os(macOS)
    init() { Photo.scheduleIfAsked() }
    #endif

    var body: some Scene {
        WindowGroup("Prova") {
            VStack {
                Text("Ação, coração e pão de queijo").font(.system(size: 20, weight: .bold))
                Canvas { context, size in
                    if ProcessInfo.processInfo.environment["SOSSEGO_JOGO"] == "icones" {
                        for (i, name) in Icons.names.enumerated() {
                            context.draw(Text(Image(systemName: name)).font(.system(size: 26)), at: CGPoint(x: 20 + i % 20 * 44, y: 20 + i / 20 * 44))
                        }
                    } else {
                        Self.draw(&context, size)
                    }
                }
            }
            .padding()
        }
        .defaultSize(width: 920, height: 660)
    }

    /// Um pouco de tudo o que os jogos usam.
    static func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let board = CGRect(x: 10, y: 10, width: 240, height: 240)
        var inner = context
        inner.clip(to: Path(roundedRect: board, cornerRadius: 24))
        inner.fill(Path(board), with: .color(Color(red: 0.99, green: 0.99, blue: 0.98)))
        for row in 0..<4 {
            for column in 0..<4 where (row + column) % 2 == 0 {
                inner.fill(Path(CGRect(x: 10 + column * 60, y: 10 + row * 60, width: 60, height: 60)), with: .color(.blue.opacity(0.35)))
            }
        }
        inner.fill(Path(ellipseIn: CGRect(x: 80, y: 80, width: 100, height: 100)), with: .radialGradient(
            Gradient(stops: [.init(color: .orange, location: 0), .init(color: .orange.opacity(0), location: 1)]),
            center: CGPoint(x: 130, y: 130), startRadius: 5, endRadius: 50))
        context.stroke(Path(roundedRect: board, cornerRadius: 24), with: .color(.gray), lineWidth: 2)
        context.stroke(Path(roundedRect: board.insetBy(dx: 12, dy: 12), cornerRadius: 14), with: .color(.red),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [10, 8]))
        let fonts: [Font] = [
            .system(size: 26, weight: .semibold), .system(size: 26, weight: .semibold, design: .rounded),
            .system(size: 26, weight: .semibold, design: .serif), .system(size: 26, weight: .semibold, design: .monospaced),
        ]
        for (i, font) in fonts.enumerated() {
            context.draw(Text("Ção 12 ♠").font(font).foregroundStyle(.purple),
                         at: CGPoint(x: 280, y: 20 + i * 36), anchor: .topLeading)
        }
        var turned = context
        turned.translateBy(x: 330, y: 215)
        turned.rotate(by: .degrees(20))
        turned.opacity = 0.6
        turned.fill(Path(CGRect(x: -40, y: -25, width: 80, height: 50)), with: .color(.green))
        turned.draw(Text("girado").font(.system(size: 18)), at: .zero)
        context.drawLayer { layer in
            layer.fill(Path(ellipseIn: CGRect(x: 420, y: 180, width: 70, height: 70)), with: .color(.red))
            layer.blendMode = .destinationOut
            layer.fill(Path(ellipseIn: CGRect(x: 445, y: 180, width: 70, height: 70)), with: .color(.black))
        }
        let ring = Path(ellipseIn: CGRect(x: 30, y: 280, width: 60, height: 60)).strokedPath(StrokeStyle(lineWidth: 10))
        context.fill(ring.union(Path(CGRect(x: 85, y: 300, width: 60, height: 20))), with: .color(.teal))
        for (i, name) in ["plus", "xmark", "checkmark", "arrow.uturn.backward", "arrow.uturn.forward", "questionmark", "lightbulb", "sem.desenho"].enumerated() {
            context.draw(Text(Image(systemName: name)).font(.system(size: 26)), at: CGPoint(x: 180 + i * 42, y: 310))
        }
    }
}
