import RincaoRules
import SuiteUI
import SwiftUI

extension RincaoModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Um vale para dividir",
                "Você e os vizinhos abrem estradas e erguem ranchos e vilas no mesmo vale. Rancho vale 1 ponto e vila vale 2. Vence quem chegar primeiro a 10.") { ValleyScene() },
            TutorialPage(
                "Os dados trazem os bens",
                "Lance os dois dados e some. Os terrenos com aquele número dão um bem a cada rancho encostado neles, e dois a cada vila. Vale para todos, mesmo na vez dos outros.") { DiceScene() },
            TutorialPage(
                "Cada terreno dá um bem",
                "Mata dá madeira, barreiro dá barro, roça dá milho, pasto dá leite e pedreira dá pedra. A terra seca não dá nada.") { LandsScene() },
            TutorialPage(
                "Junte e construa",
                "Gaste os bens para construir. Clique em Estrada, Rancho ou Vila e o mapa mostra onde cabe. A vila fica no lugar de um rancho seu.") { PricesScene() },
            TutorialPage(
                "Onde cabe um rancho",
                "Ele precisa encostar em uma estrada sua e deixar pelo menos duas beiras até outro rancho ou vila. Por isso, abra a estrada antes.") { PlaceScene() },
            TutorialPage(
                "Troque o que sobra",
                "No botão Trocar, proponha um negócio aos vizinhos ou vá ao armazém, que dá 1 bem por 4 iguais. Um rancho em um porto baixa esse preço.") { TradeScene() },
            TutorialPage(
                "Cuidado com o 7",
                "Com um 7 ninguém recebe, e quem tem mais de 7 bens perde metade. Quem lançou leva o Saci para um terreno, que para de render, e pega um bem de um vizinho dali.") { SaciScene() },
            TutorialPage(
                "As cartas do baú",
                "Cada carta é uma surpresa: mover o Saci, estradas de graça, bens a mais ou um ponto escondido. Jogue uma por vez, a partir da vez seguinte à compra.") { CardsScene() },
            TutorialPage(
                "Dois títulos valem pontos",
                "A maior estrada seguida, de 5 ou mais, vale 2 pontos. Jogar mais peneiras que os outros, 3 ou mais, também vale 2. Dá para tomar o título de alguém.") { TitlesScene() },
            TutorialPage(
                "Um bom começo",
                "Ponha os dois primeiros ranchos perto de números com muitos pontinhos, como 6 e 8, e em terrenos variados. Madeira e barro ajudam no início. Boa sorte!") { OpeningScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um pedaço do vale, com os hexágonos encaixados: `column` e `row` contam a partir do centro dado.
private struct Valley: Sendable {
    let origin: CGPoint
    let side: CGFloat

    func center(_ column: Int, _ row: Int) -> CGPoint {
        CGPoint(x: origin.x + side * sqrt(3) * (CGFloat(column) + (row % 2 == 0 ? 0 : 0.5)), y: origin.y + side * 1.5 * CGFloat(row))
    }

    /// O canto `index` de um hexágono, a partir do de cima, no sentido do relógio.
    func corner(_ column: Int, _ row: Int, _ index: Int) -> CGPoint {
        let center = center(column, row), angle = CGFloat(index) * .pi / 3 - .pi / 2
        return CGPoint(x: center.x + side * cos(angle), y: center.y + side * sin(angle))
    }

    func land(_ context: GraphicsContext, _ good: Good?, _ column: Int, _ row: Int, number: Int? = nil, isLit: Bool = false) {
        let center = center(column, row)
        RincaoStyle.drawLand(context, good, center: center, side: side, seed: column + row)
        if let number { RincaoStyle.drawNumber(context, number, center: center, side: side, isLit: isLit) }
    }

    func bank(_ context: GraphicsContext, _ places: [(Int, Int)]) {
        for (column, row) in places { context.fill(RincaoStyle.hexagon(center(column, row), side * 1.12), with: .color(RincaoStyle.bank)) }
    }
}

/// O desenho inteiro do quadro em um `Canvas`.
private struct Picture: View {
    let draw: @MainActor @Sendable (GraphicsContext) -> Void

    var body: some View {
        Canvas { [draw] context, _ in MainActor.assumeIsolated { draw(context) } }
    }
}

private struct Goodie: View {
    let good: Good
    var size: CGFloat = 34
    init(_ good: Good, _ size: CGFloat = 34) { (self.good, self.size) = (good, size) }
    var body: some View { GoodIcon(good).frame(width: size, height: size) }
}

private struct Building: View {
    let isTown: Bool
    let seat: Int
    var side: CGFloat = 70

    var body: some View {
        Canvas { [isTown, seat, side] context, size in
            RincaoStyle.drawBuilding(context, isTown: isTown, center: CGPoint(x: size.width / 2, y: size.height * 0.68), player: seat, side: side)
        }
        .frame(width: side, height: side)
    }
}

/// Um vizinho: a carinha com um chapéu da cor do lugar dele.
private struct Neighbor: View {
    let seat: Int
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            Circle().fill(Color(light: 0xE8B78A, dark: 0xE8B78A)).frame(width: 48, height: 48)
            Face(mood, size: 32).offset(y: 5)
            Capsule().fill(RincaoStyle.players[seat]).overlay { Capsule().strokeBorder(RincaoStyle.ink, lineWidth: 1.2) }.frame(width: 64, height: 11).offset(y: -15)
            RoundedTop(12).fill(RincaoStyle.players[seat]).frame(width: 34, height: 17).offset(y: -27)
        }
        .frame(width: 68, height: 76)
    }
}

// MARK: Páginas

private struct ValleyScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.river) {
            Picture { context in
                let valley = Valley(origin: CGPoint(x: 156, y: 72), side: 47)
                let places = [(-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1)]
                valley.bank(context, places)
                for (place, good) in zip(places, [Good.wood, .corn, .stone, .milk, .clay]) { valley.land(context, good, place.0, place.1) }
                RincaoStyle.drawRoad(context, valley.corner(0, 0, 4), valley.corner(0, 0, 3), player: 0, side: 47)
                RincaoStyle.drawRoad(context, valley.corner(0, 0, 3), valley.corner(0, 0, 2), player: 0, side: 47)
                RincaoStyle.drawBuilding(context, isTown: true, center: valley.corner(0, 0, 4), player: 0, side: 47)
                RincaoStyle.drawBuilding(context, isTown: false, center: valley.corner(0, 0, 2), player: 0, side: 47)
                RincaoStyle.drawBuilding(context, isTown: false, center: valley.corner(-1, 0, 5), player: 1, side: 47)
            }
            Building(isTown: false, seat: 0).at(338, 56)
            SceneLabel("1 ponto").at(338, 100)
            Building(isTown: true, seat: 0).at(424, 56)
            SceneLabel("2 pontos").at(424, 100)
            Neighbor(seat: 0).at(338, 164)
            Neighbor(seat: 1).at(424, 164)
        }
    }
}

private struct DiceScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.river) {
            Picture { context in
                let valley = Valley(origin: CGPoint(x: 240, y: 104), side: 62)
                valley.bank(context, [(0, 0), (1, 0)])
                valley.land(context, .wood, 0, 0, number: 8, isLit: true)
                valley.land(context, .stone, 1, 0, number: 4)
                RincaoStyle.drawBuilding(context, isTown: false, center: valley.corner(0, 0, 5), player: 0, side: 58)
                RincaoStyle.drawBuilding(context, isTown: true, center: valley.corner(0, 0, 3), player: 1, side: 58)
            }
            SceneDie(5, size: 42).at(50, 52)
            SceneDie(3, size: 42).at(102, 52)
            SceneLabel("5 + 3 = 8", isStrong: true).at(76, 94)
            SceneArrow(188, 88, to: 118, 146, bend: -12)
            Goodie(.wood, 40).at(92, 166)
            SceneLabel("rancho: 1 madeira").at(92, 202)
            SceneArrow(262, 172, to: 322, 184, bend: -8)
            Goodie(.wood, 40).at(352, 178)
            Goodie(.wood, 40).at(396, 178)
            SceneLabel("vila: 2 madeiras").at(374, 212)
        }
    }
}

private struct LandsScene: View {
    private let names: [(Good, String, String)] = [
        (.wood, "mata", "madeira"), (.clay, "barreiro", "barro"), (.corn, "roça", "milho"), (.milk, "pasto", "leite"), (.stone, "pedreira", "pedra"),
    ]

    var body: some View {
        TutorialScene(RincaoStyle.backdrop) {
            Picture { context in
                for (index, good) in [Good.wood, .clay, .corn, .milk, .stone].enumerated() {
                    RincaoStyle.drawLand(context, good, center: CGPoint(x: 52 + CGFloat(index) * 94, y: 64), side: 46, seed: 0)
                }
            }
            ForEach(Array(names.enumerated()), id: \.offset) { index, item in
                let x = 52 + CGFloat(index) * 94
                Text(item.1).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink).fixedSize().at(x, 122)
                SceneArrow(x, 134, to: x, 154)
                Goodie(item.0, 36).at(x, 176)
                Text(item.2).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink).fixedSize().at(x, 208)
            }
        }
    }
}

private struct PricesScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.backdrop) {
            ForEach(0..<4, id: \.self) { index in ScenePanel(224, 94, color: RincaoStyle.panel).at(index % 2 == 0 ? 122 : 358, index < 2 ? 62 : 168) }
            Picture { context in
                RincaoStyle.drawRoad(context, CGPoint(x: 18, y: 70), CGPoint(x: 78, y: 38), player: 0, side: 58)
            }
            Building(isTown: false, seat: 0, side: 66).at(286, 50)
            Building(isTown: true, seat: 0, side: 66).at(50, 156)
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(RincaoStyle.paper).overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(RincaoStyle.ink, lineWidth: 1.5) }
                .frame(width: 36, height: 48).at(286, 158)
            Text("?").font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(RincaoStyle.hot).at(286, 158)
            name("Estrada").at(48, 94)
            name("Rancho").at(286, 94)
            name("Vila").at(50, 200)
            name("Carta").at(286, 200)
            Goodie(.wood).at(130, 58)
            Goodie(.clay).at(174, 58)
            ForEach(Array([Good.wood, .clay, .corn, .milk].enumerated()), id: \.offset) { index, good in Goodie(good, 32).at(342 + CGFloat(index) * 34, 58) }
            ForEach(Array([Good.corn, .corn, .stone, .stone, .stone].enumerated()), id: \.offset) { index, good in Goodie(good, 26).at(104 + CGFloat(index) * 27, 164) }
            ForEach(Array([Good.corn, .milk, .stone].enumerated()), id: \.offset) { index, good in Goodie(good).at(350 + CGFloat(index) * 42, 164) }
        }
    }

    private func name(_ text: String) -> some View { Text(text).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink).fixedSize() }
}

private struct PlaceScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.river) {
            Picture { context in
                let valley = Valley(origin: CGPoint(x: 186, y: 120), side: 66)
                valley.bank(context, [(0, 0), (1, 0)])
                valley.land(context, .milk, 0, 0)
                valley.land(context, .corn, 1, 0)
                let start = valley.corner(0, 0, 5), middle = valley.corner(0, 0, 0), end = valley.corner(0, 0, 1)
                RincaoStyle.drawRoad(context, start, middle, player: 0, side: 62)
                RincaoStyle.drawRoad(context, middle, end, player: 0, side: 62)
                RincaoStyle.drawBuilding(context, isTown: false, center: start, player: 0, side: 62)
                let ring = Path(ellipseIn: CGRect(x: end.x - 17, y: end.y - 17, width: 34, height: 34))
                context.fill(ring, with: .color(Theme.glow))
                context.stroke(ring, with: .color(RincaoStyle.ink), lineWidth: 2)
                let cross = Path(ellipseIn: CGRect(x: middle.x - 10, y: middle.y - 10, width: 20, height: 20))
                context.fill(cross, with: .color(RincaoStyle.hot))
                var bars = Path()
                bars.move(to: CGPoint(x: middle.x - 4, y: middle.y - 4))
                bars.addLine(to: CGPoint(x: middle.x + 4, y: middle.y + 4))
                bars.move(to: CGPoint(x: middle.x + 4, y: middle.y - 4))
                bars.addLine(to: CGPoint(x: middle.x - 4, y: middle.y + 4))
                context.stroke(bars, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            ScenePointer().at(246, 90)
            SceneLabel("seu rancho").at(62, 96)
            SceneLabel("perto demais").at(186, 24)
            SceneLabel("aqui cabe!", color: Theme.done).at(302, 52)
            Neighbor(seat: 0).at(424, 130)
        }
    }
}

private struct TradeScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.backdrop) {
            ScenePanel(224, 206, color: RincaoStyle.panel).at(122, 115)
            ScenePanel(224, 206, color: RincaoStyle.panel).at(358, 115)
            Neighbor(seat: 0).at(50, 92)
            Neighbor(seat: 1).at(194, 92)
            Goodie(.corn, 32).at(122, 50)
            SceneArrow(92, 72, to: 152, 72)
            SceneArrow(152, 100, to: 92, 100, color: RincaoStyle.players[1])
            Goodie(.clay, 32).at(122, 124)
            SceneLabel("com um vizinho", isStrong: true).at(122, 192)
            ForEach(0..<4, id: \.self) { index in Goodie(.milk, 32).at(278 + CGFloat(index % 2) * 34, 74 + CGFloat(index / 2) * 40) }
            SceneArrow(336, 94, to: 366, 94)
            Image(systemName: "house.fill").font(.system(size: 40)).foregroundStyle(RincaoStyle.wood).at(400, 60)
            Goodie(.stone, 40).at(400, 116)
            SceneLabel("no armazém: 4 por 1", isStrong: true).at(358, 192)
        }
    }
}

private struct SaciScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.river) {
            Picture { context in
                let valley = Valley(origin: CGPoint(x: 256, y: 110), side: 68)
                valley.bank(context, [(0, 0)])
                valley.land(context, .corn, 0, 0, number: 6)
                RincaoStyle.drawBuilding(context, isTown: false, center: valley.corner(0, 0, 1), player: 1, side: 60)
                RincaoStyle.drawSaci(context, center: CGPoint(x: 256, y: 106), side: 92)
            }
            SceneDie(3, size: 42).at(50, 52)
            SceneDie(4, size: 42).at(102, 52)
            SceneLabel("3 + 4 = 7", isStrong: true).at(76, 94)
            ForEach(0..<3, id: \.self) { index in Goodie([Good.wood, .milk, .clay][index], 30).at(42 + CGFloat(index) * 34, 148) }
            SceneLabel("mais de 7: perde metade").at(100, 188)
            Neighbor(seat: 1, mood: .surprised).at(412, 74)
            SceneArrow(388, 132, to: 336, 162, bend: -8)
            Goodie(.stone, 34).at(410, 136)
            SceneLabel("um bem é seu").at(400, 188)
        }
    }
}

private struct CardsScene: View {
    private let samples: [(Card, String)] = [(.sieve, "move o Saci"), (.roadwork, "2 estradas"), (.plenty, "2 bens"), (.broker, "todos de um bem"), (.feast, "1 ponto")]

    var body: some View {
        TutorialScene(RincaoStyle.backdrop) {
            ForEach(Array(samples.enumerated()), id: \.offset) { index, sample in
                let x = 50 + CGFloat(index) * 95
                CardLook(card: sample.0).at(x, 92)
                Text(sample.1).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.ink).multilineTextAlignment(.center).frame(width: 84, height: 34).at(x, 178)
            }
        }
    }
}

private struct CardLook: View {
    let card: Card
    var scale: CGFloat = 1

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RincaoStyle.paper)
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(RincaoStyle.wood, lineWidth: 2)
            Image(systemName: RincaoStyle.symbol(card)).font(.system(size: 28 * scale)).foregroundStyle(RincaoStyle.hot).offset(y: -14 * scale)
            Text(card.name).font(.system(size: scale < 1 ? 10 : card.name.count > 10 ? 10.5 : 11.5, weight: .bold)).foregroundStyle(RincaoStyle.ink).fixedSize().offset(y: 34 * scale)
        }
        .frame(width: 86 * scale, height: 118 * scale)
    }
}

private struct TitlesScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.backdrop) {
            ScenePanel(224, 206, color: RincaoStyle.panel).at(122, 115)
            ScenePanel(224, 206, color: RincaoStyle.panel).at(358, 115)
            Picture { context in
                let points = [(26, 92), (60, 72), (94, 92), (128, 72), (162, 92), (196, 72)].map { CGPoint(x: $0.0, y: $0.1) }
                for index in 0..<5 { RincaoStyle.drawRoad(context, points[index], points[index + 1], player: 0, side: 46) }
            }
            SceneLabel("maior estrada", isStrong: true).at(122, 142)
            SceneLabel("2 pontos", color: Theme.done).at(122, 182)
            ForEach(0..<3, id: \.self) { index in CardLook(card: .sieve, scale: 0.74).at(288 + CGFloat(index) * 70, 74) }
            SceneLabel("mais peneiras", isStrong: true).at(358, 142)
            SceneLabel("2 pontos", color: Theme.done).at(358, 182)
        }
    }
}

private struct OpeningScene: View {
    var body: some View {
        TutorialScene(RincaoStyle.river) {
            Picture { context in
                let valley = Valley(origin: CGPoint(x: 120, y: 74), side: 54)
                valley.bank(context, [(0, 0), (1, 0), (0, 1)])
                valley.land(context, .wood, 0, 0, number: 8)
                valley.land(context, .corn, 1, 0, number: 5)
                valley.land(context, .clay, 0, 1, number: 6)
                RincaoStyle.drawRoad(context, valley.corner(0, 0, 2), valley.corner(0, 0, 1), player: 0, side: 58)
                RincaoStyle.drawBuilding(context, isTown: false, center: valley.corner(0, 0, 2), player: 0, side: 62)
            }
            Picture { context in
                RincaoStyle.drawNumber(context, 8, center: CGPoint(x: 330, y: 62), side: 96, isLit: false)
                RincaoStyle.drawNumber(context, 2, center: CGPoint(x: 424, y: 62), side: 96, isLit: false)
            }
            SceneLabel("sai muito", color: Theme.done).at(330, 112)
            SceneLabel("sai pouco").at(424, 112)
            Neighbor(seat: 0).at(376, 172)
        }
    }
}
