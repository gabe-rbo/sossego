import SwiftUI
import TropeadaRules

/// O mapa em um plano fixo de 500 por 320, esticado por igual até caber. Desenho, clique e realce usam
/// as mesmas casas.
enum TropeadaGeometry {
    static let size = CGSize(width: 500, height: 320)
    static let townRadius: CGFloat = 5
    static let fontSize: CGFloat = 9

    static let towns: [CGPoint] = TropeadaMap.towns.indices.map { index in
        let town = TropeadaMap.towns[index], nudge = nudges[index] ?? .zero
        return CGPoint(x: 250 + (town.x - 50) * 5.1 + nudge.x, y: 160 + (town.y - 33) * 5.35 + nudge.y)
    }

    /// Vilas um pouco fora do lugar, só no desenho, para abrir espaço aos nomes.
    private static let nudges: [Int: CGPoint] = [2: CGPoint(x: -4, y: 8)]

    /// Uma casa de trilha: um retângulo inclinado.
    struct House {
        let center: CGPoint
        let angle: CGFloat
        let length: CGFloat
        let thickness: CGFloat

        func path(grow: CGFloat = 0, corner: CGFloat = 1.6) -> Path {
            let w = length + grow * 2, h = thickness + grow * 2
            return Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h),
                        cornerRadius: min(corner + grow, h / 2))
                .applying(CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle))
        }

        func point(along u: CGFloat, across v: CGFloat = 0) -> CGPoint {
            CGPoint(x: center.x + u * cos(angle) - v * sin(angle), y: center.y + u * sin(angle) + v * cos(angle))
        }
    }

    struct Way {
        let houses: [House]
        /// Pontas da linha das casas.
        let start: CGPoint, end: CGPoint
        /// Onde vai o símbolo da carga (ou o sinal do dono).
        let badge: CGPoint
        var middle: CGPoint { CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2) }

        var line: Path {
            Path { $0.move(to: start); $0.addLine(to: end) }
        }

        func distance(to p: CGPoint) -> CGFloat {
            let dx = end.x - start.x, dy = end.y - start.y
            let t = max(0, min(1, ((p.x - start.x) * dx + (p.y - start.y) * dy) / (dx * dx + dy * dy)))
            return hypot(p.x - start.x - t * dx, p.y - start.y - t * dy)
        }
    }

    static let ways: [Way] = TropeadaMap.trails.indices.map { index in
        let trail = TropeadaMap.trails[index]
        let a = towns[trail.from], b = towns[trail.to]
        let distance = hypot(b.x - a.x, b.y - a.y)
        let ux = (b.x - a.x) / distance, uy = (b.y - a.y) / distance
        let side: CGFloat = trail.twin.map { index < $0 ? -1 : 1 } ?? 0
        let offset = side * 4.1
        let inset = townRadius + 3
        let start = CGPoint(x: a.x + ux * inset - uy * offset, y: a.y + uy * inset + ux * offset)
        let end = CGPoint(x: b.x - ux * inset - uy * offset, y: b.y - uy * inset + ux * offset)
        let step = (distance - 2 * inset) / CGFloat(trail.length)
        let houses = (0..<trail.length).map { n in
            let along = (CGFloat(n) + 0.5) * step
            return House(center: CGPoint(x: start.x + ux * along, y: start.y + uy * along),
                         angle: atan2(uy, ux), length: step - 2.6, thickness: side == 0 ? 7 : 6.2)
        }
        // Nas duplas os símbolos ficam desencontrados, para um não cobrir o outro.
        let fraction: CGFloat = side == 0 ? 0.5 : side < 0 ? 0.34 : 0.66
        let badge = CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
        return Way(houses: houses, start: start, end: end, badge: badge)
    }

    /// A trilha sob o ponto, se houver.
    static func trail(at p: CGPoint) -> Int? {
        let near = ways.indices.map { ($0, ways[$0].distance(to: p)) }.min { $0.1 < $1.1 }!
        return near.1 <= 7 ? near.0 : nil
    }

    static func town(at p: CGPoint) -> Int? {
        towns.indices.first { hypot(towns[$0].x - p.x, towns[$0].y - p.y) <= 8 }
            ?? labels.indices.first { labels[$0].rect.contains(p) }
    }

    // MARK: Nomes

    struct Label {
        let text: String
        let rect: CGRect

        init(text: String, x: Double, y: Double, width: Double, height: Double) {
            self.text = text
            rect = CGRect(x: x, y: y, width: width, height: height)
        }
    }

    /// Onde cada nome vai, calculado fora do app para não cobrir trilha, vila (nem o número de uma
    /// encomenda sobre ela) nem outro nome.
    static let labels: [Label] = [
        Label(text: "Porto\nManso", x: 8.6, y: 297.0, width: 34, height: 21.8),
        Label(text: "Barra do Sal", x: 90.4, y: 304.6, width: 59, height: 11.4),
        Label(text: "Três\nCruzes", x: 78.8, y: 250.5, width: 35, height: 21.8),
        Label(text: "Pedra Alta", x: 27.6, y: 130.8, width: 51, height: 11.4),
        Label(text: "Olho\nd'Água", x: 41.1, y: 153.9, width: 35, height: 21.8),
        Label(text: "Serra Fria", x: 19.3, y: 6.0, width: 48, height: 11.4),
        Label(text: "Boqueirão", x: 73.5, y: 54.8, width: 50, height: 11.4),
        Label(text: "Capão\ndo\nMeio", x: 128.5, y: 212.4, width: 32, height: 32.2),
        Label(text: "Vila das Flores", x: 148.7, y: 288.4, width: 70, height: 11.4),
        Label(text: "Morro Azul", x: 130.3, y: 101.1, width: 53, height: 11.4),
        Label(text: "Pouso Frio", x: 243.4, y: 4.0, width: 52, height: 11.4),
        Label(text: "Lagoa Seca", x: 249.5, y: 217.6, width: 56, height: 11.4),
        Label(text: "Estiva", x: 275.3, y: 307.8, width: 31, height: 11.4),
        Label(text: "Mato\nDentro", x: 224.4, y: 136.4, width: 35, height: 21.8),
        Label(text: "Sete\nVoltas", x: 262.1, y: 54.2, width: 32, height: 21.8),
        Label(text: "Ponte Velha", x: 344.9, y: 177.5, width: 58, height: 11.4),
        Label(text: "Vargem\nAlegre", x: 348.3, y: 277.6, width: 38, height: 21.8),
        Label(text: "Arraial\nNovo", x: 388.2, y: 80.1, width: 34, height: 21.8),
        Label(text: "Invernada", x: 345.3, y: 4.0, width: 49, height: 11.4),
        Label(text: "Ribeirão\nFundo", x: 432.6, y: 170.3, width: 41, height: 21.8),
        Label(text: "Passo da Anta", x: 394.5, y: 307.8, width: 68, height: 11.4),
        Label(text: "Cachoei-\nrinha", x: 452.5, y: 99.4, width: 45, height: 21.8),
        Label(text: "Rancho\nGrande", x: 460.5, y: 1.2, width: 38, height: 21.8),
        Label(text: "Ponta\nda\nAreia", x: 464.5, y: 269.9, width: 30, height: 32.2),
    ]

    /// A trilha vizinha mais próxima na direção da seta, entre as que se pode visitar.
    static func step(from current: Int, _ dx: CGFloat, _ dy: CGFloat, among list: [Int]) -> Int? {
        let from = ways[current].middle
        return list.compactMap { trail -> (Int, CGFloat)? in
            guard trail != current else { return nil }
            let x = ways[trail].middle.x - from.x, y = ways[trail].middle.y - from.y
            let along = x * dx + y * dy, across = abs(x * dy) + abs(y * dx)
            return along > 0.5 ? (trail, hypot(x, y) + across * 0.6) : nil
        }.min { $0.1 < $1.1 }?.0
    }
}
