import BondesRules
import SwiftUI

/// A figura de cada lugar, a mesma no ponto e em quem quer ir até lá. A silhueta basta para reconhecer,
/// sem depender da cor.
enum PlaceArt {
    /// Cabe em um quadrado de lado 1 com centro na origem. Regra par-ímpar: o que se sobrepõe vira vão.
    private static let shapes: [Path] = Place.allCases.map { shape($0) }

    static func path(_ place: Place, center: CGPoint, size: CGFloat) -> Path {
        shapes[place.rawValue].applying(
            CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: size, y: size))
    }

    static func draw(_ place: Place, in context: GraphicsContext, center: CGPoint, size: CGFloat) {
        context.fill(path(place, center: center, size: size), with: .color(Palette.place(place)),
                     style: FillStyle(eoFill: true))
    }

    private static func shape(_ place: Place) -> Path {
        Path { path in
            func lines(_ points: [(Double, Double)]) {
                path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                path.closeSubpath()
            }
            func circle(_ x: Double, _ y: Double, _ radius: Double) {
                path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
            switch place {
            case .home:
                lines([(0, -0.48), (0.5, -0.04), (0.36, -0.04), (0.36, 0.44), (-0.36, 0.44), (-0.36, -0.04), (-0.5, -0.04)])
                lines([(-0.1, 0.44), (-0.1, 0.12), (0.1, 0.12), (0.1, 0.44)])
            case .market:
                // Barraca: toldo de três gomos sobre o balcão.
                path.move(to: CGPoint(x: -0.36, y: -0.44))
                path.addLine(to: CGPoint(x: 0.36, y: -0.44))
                path.addLine(to: CGPoint(x: 0.5, y: -0.08))
                for x in [1.0 / 6, -1.0 / 6, -0.5] {
                    path.addQuadCurve(to: CGPoint(x: x, y: -0.08), control: CGPoint(x: x + 1.0 / 6, y: 0.2))
                }
                path.closeSubpath()
                path.addRect(CGRect(x: -0.4, y: 0.16, width: 0.8, height: 0.28))
            case .school:
                // Livro aberto.
                lines([(-0.04, -0.26), (-0.5, -0.4), (-0.5, 0.3), (-0.04, 0.42)])
                lines([(0.04, -0.26), (0.5, -0.4), (0.5, 0.3), (0.04, 0.42)])
            case .park:
                circle(0, -0.14, 0.35)
                path.addRect(CGRect(x: -0.08, y: 0.21, width: 0.16, height: 0.27))
            case .clinic:
                path.move(to: CGPoint(x: 0, y: 0.45))
                path.addCurve(to: CGPoint(x: 0, y: -0.2), control1: CGPoint(x: -0.8, y: -0.08), control2: CGPoint(x: -0.36, y: -0.72))
                path.addCurve(to: CGPoint(x: 0, y: 0.45), control1: CGPoint(x: 0.36, y: -0.72), control2: CGPoint(x: 0.8, y: -0.08))
                path.closeSubpath()
            case .stadium:
                circle(0, 0, 0.46)
                lines((0..<5).map { index in
                    let angle = Double(index) * 2 * .pi / 5 - .pi / 2
                    return (cos(angle) * 0.24, sin(angle) * 0.24)
                })
            case .theater:
                lines((0..<10).map { index in
                    let angle = Double(index) * .pi / 5 - .pi / 2, radius = index % 2 == 0 ? 0.52 : 0.23
                    return (cos(angle) * radius, sin(angle) * radius + 0.04)
                })
            case .harbor:
                // Âncora, em um contorno só.
                var anchor = Path()
                anchor.addEllipse(in: CGRect(x: -0.1, y: -0.46, width: 0.2, height: 0.2))
                anchor.move(to: CGPoint(x: 0, y: -0.26))
                anchor.addLine(to: CGPoint(x: 0, y: 0.4))
                anchor.move(to: CGPoint(x: -0.22, y: -0.1))
                anchor.addLine(to: CGPoint(x: 0.22, y: -0.1))
                anchor.move(to: CGPoint(x: -0.4, y: 0.06))
                anchor.addQuadCurve(to: CGPoint(x: 0, y: 0.4), control: CGPoint(x: -0.34, y: 0.38))
                anchor.addQuadCurve(to: CGPoint(x: 0.4, y: 0.06), control: CGPoint(x: 0.34, y: 0.38))
                let outline = anchor.cgPath.copy(strokingWithWidth: 0.14, lineCap: .round, lineJoin: .round, miterLimit: 4)
                path.addPath(Path(outline.normalized(using: .winding)))
            }
        }
    }
}

/// Uma figura parada, para a ajuda e os botões.
struct PlaceIcon: View, Equatable {
    let place: Place

    var body: some View {
        Canvas { context, size in
            PlaceArt.draw(place, in: context, center: CGPoint(x: size.width / 2, y: size.height / 2),
                          size: min(size.width, size.height) * 0.94)
        }
        .accessibilityHidden(true)
    }
}
