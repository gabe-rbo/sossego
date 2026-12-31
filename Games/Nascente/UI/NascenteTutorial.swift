import NascenteRules
import SuiteUI
import SwiftUI

extension NascenteModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Seu povo começa pequeno",
                "Você tem uma capital e quase nada à vista. Explore, funde vilas e cresça. Depois de 25 rodadas, vence o povo com mais prestígio.") { CapitalScene() },
            TutorialPage(
                "Ande para descobrir o mapa",
                "Clique em uma tropa e depois em uma casa marcada. Cada passo mostra as casas em volta. A tropa com um anel ainda pode agir nesta vez.") { ExploreScene() },
            TutorialPage(
                "Víveres pagam tudo",
                "No começo da sua vez, cada vila sua rende víveres. Use para recrutar, trabalhar a terra e aprender. Mais vilas e vilas maiores rendem mais.") { FoodScene() },
            TutorialPage(
                "Funde vilas nas nascentes",
                "A gota azul é uma nascente. Pare uma tropa nela e, por 4 víveres, funde uma vila. As casas em volta passam a ser suas.") { FoundScene() },
            TutorialPage(
                "Trabalhe a terra",
                "Clique em uma casa sua com o sinal de mais. Colher, caçar ou plantar traz moradores. Com moradores suficientes, a vila sobe de nível e ganha uma melhoria.") { WorkScene() },
            TutorialPage(
                "Aprenda saberes",
                "O botão Saberes abre quatro ramos. Lavoura libera roças, Montaria dá cavaleiros, Escalada leva à serra e Pesca enche a rede. Cada um abre o seguinte.") { SkillsScene() },
            TutorialPage(
                "Conheça suas tropas",
                "Clique em uma vila para recrutar. O batedor explora e o lanceiro serve para tudo. Já o arqueiro, o cavaleiro, o trabuco e o guarda pedem saberes.") { TroopsScene() },
            TutorialPage(
                "Ande e depois ataque",
                "Clique em um inimigo contornado para atacar. A placa mostra o dano antes. Quem sobrevive revida, e quem defende na mata, na serra ou na vila aguenta mais.") { FightScene() },
            TutorialPage(
                "Como tomar uma vila",
                "Entre nela e aguente até a sua próxima vez. Cuide também da sua: quem perde a capital sai da partida.") { SiegeScene() },
            TutorialPage(
                "Um bom começo",
                "Mande o batedor explorar, colha as frutas perto da capital e corra para a primeira nascente. Crescer cedo rende muito depois. Boa sorte!") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um pedaço do mapa: a coluna e a linha contam a partir do centro dado.
private struct Patch {
    let context: GraphicsContext
    let origin: CGPoint
    let unit: CGFloat

    func center(_ column: Int, _ row: Int) -> CGPoint {
        CGPoint(x: origin.x + unit * sqrt(3) * (CGFloat(column) + (row % 2 == 0 ? 0 : 0.5)), y: origin.y + unit * 1.5 * CGFloat(row))
    }

    func hex(_ column: Int, _ row: Int, _ scale: CGFloat = 1) -> Path {
        let center = center(column, row)
        var path = Path()
        path.addLines((0..<6).map { index in
            let angle = CGFloat(index) * .pi / 3 - .pi / 2
            return CGPoint(x: center.x + unit * scale * cos(angle), y: center.y + unit * scale * sin(angle))
        })
        path.closeSubpath()
        return path
    }

    func tile(_ column: Int, _ row: Int, _ terrain: Terrain, _ goods: Goods = .none, _ work: Work? = nil, owner: Int? = nil) {
        context.fill(hex(column, row, 0.985), with: .color(NascenteStyle.ground(terrain)))
        NascenteStyle.drawLand(context, terrain, goods, work, at: center(column, row), unit: unit)
        guard let owner else { return }
        context.fill(hex(column, row), with: .color(NascenteStyle.people(owner).opacity(0.13)))
        context.stroke(hex(column, row, 0.92), with: .color(NascenteStyle.people(owner).opacity(0.8)), lineWidth: 2)
    }

    func reach(_ column: Int, _ row: Int) {
        context.fill(hex(column, row, 0.9), with: .color(.white.opacity(0.28)))
        context.stroke(hex(column, row, 0.86), with: .color(NascenteStyle.people(0)), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
    }

    func plus(_ column: Int, _ row: Int) {
        let center = center(column, row), spot = CGPoint(x: center.x + unit * 0.5, y: center.y - unit * 0.46), radius = unit * 0.24
        context.fill(Path(ellipseIn: CGRect(x: spot.x - radius, y: spot.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(NascenteStyle.people(0)))
        NascenteStyle.drawSymbol(context, "plus", at: spot, size: radius * 1.15, color: NascenteStyle.onPeople)
    }

    func troop(_ kind: UnitKind, _ seat: Int, _ column: Int, _ row: Int, isReady: Bool = false, isHome: Bool = false) {
        var center = center(column, row)
        if isHome { center = CGPoint(x: center.x + unit * 0.24, y: center.y + unit * 0.24) }
        let radius = unit * (isHome ? 0.44 : 0.56)
        if isReady { context.stroke(NascenteStyle.token(seat, center, radius + 5), with: .color(NascenteStyle.people(seat)), lineWidth: 2) }
        NascenteStyle.drawPiece(context, kind, seat, at: center, radius: radius)
    }
}

/// Um desenho do mapa que enche o quadro.
private struct MapDrawing: View {
    var x: CGFloat = 120
    var y: CGFloat = 78
    var unit: CGFloat = 44
    let draw: @MainActor @Sendable (Patch) -> Void

    var body: some View {
        Canvas { [x, y, unit, draw] context, _ in
            MainActor.assumeIsolated { draw(Patch(context: context, origin: CGPoint(x: x, y: y), unit: unit)) }
        }
    }
}

/// Alguém do povo, com a peça dele no peito.
private struct Villager: View {
    let kind: UnitKind
    var seat = 0
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            Circle().fill(Color(light: 0xE0A878, dark: 0xE0A878)).frame(width: 46, height: 46).offset(y: -22)
            Face(mood, size: 32).offset(y: -20)
            Canvas { [kind, seat] context, size in NascenteStyle.drawPiece(context, kind, seat, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: 20) }
                .frame(width: 52, height: 52).offset(y: 20)
        }
        .frame(width: 60, height: 96)
    }
}

private struct FoodBadge: View {
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "basket.fill").font(.system(size: 13)).foregroundStyle(NascenteStyle.earth)
            Text(text).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(NascenteStyle.ink).fixedSize()
        }
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(NascenteStyle.panel, in: .rect(cornerRadius: 13, style: .continuous))
    }
}

// MARK: Páginas

private struct CapitalScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.fog) {
            MapDrawing(x: 170, y: 115) { patch in
                patch.tile(0, 0, .field, owner: 0)
                patch.tile(-1, 0, .wood, .game, owner: 0)
                patch.tile(1, 0, .field, .fruit, owner: 0)
                patch.tile(-1, -1, .field, .soil, owner: 0)
                patch.tile(0, -1, .hill, owner: 0)
                patch.tile(-1, 1, .water, .fish, owner: 0)
                patch.tile(0, 1, .wood, owner: 0)
                NascenteStyle.drawVillage(patch.context, owner: 0, level: 1, isCapital: true, at: patch.center(0, 0), unit: patch.unit)
            }
            SceneLabel("sua capital").at(52, 28)
            SceneArrow(62, 42, to: 144, 104, bend: -10)
            Villager(kind: .spear).at(362, 102)
            Villager(kind: .scout).at(426, 102)
            SceneLabel("O que há lá fora?").at(394, 172)
        }
    }
}

private struct ExploreScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.fog) {
            MapDrawing(x: 82, y: 82, unit: 46) { patch in
                patch.tile(0, 0, .field)
                patch.tile(1, 0, .field)
                patch.tile(2, 0, .wood)
                patch.tile(0, 1, .wood)
                patch.tile(1, 1, .field, .fruit)
                patch.tile(3, 0, .field)
                patch.tile(2, 1, .field, .spring)
                patch.reach(1, 0)
                patch.reach(2, 0)
                patch.troop(.scout, 0, 0, 0, isReady: true)
            }
            SceneArrow(108, 58, to: 224, 58, bend: 14)
            ScenePointer().at(248, 86)
            SceneLabel("casa marcada").at(240, 24)
            Image(systemName: "eye.fill").font(.system(size: 28)).foregroundStyle(NascenteStyle.ink).at(420, 72)
            SceneLabel("terra nova").at(420, 106)
        }
    }
}

private struct FoodScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.backdrop) {
            Canvas { context, _ in
                NascenteStyle.drawVillage(context, owner: 0, level: 3, isCapital: true, at: CGPoint(x: 72, y: 72), unit: 56)
                NascenteStyle.drawVillage(context, owner: 0, level: 1, at: CGPoint(x: 72, y: 168), unit: 46)
            }
            SceneArrow(116, 78, to: 172, 100, bend: 6)
            SceneArrow(110, 166, to: 172, 132, bend: -6)
            Image(systemName: "basket.fill").font(.system(size: 52)).foregroundStyle(NascenteStyle.earth).at(218, 112)
            SceneLabel("víveres", isStrong: true).at(218, 166)
            SceneArrow(260, 96, to: 316, 52)
            SceneArrow(264, 114, to: 316, 114)
            SceneArrow(260, 132, to: 316, 178)
            Canvas { context, _ in
                NascenteStyle.drawPiece(context, .spear, 0, at: CGPoint(x: 346, y: 46), radius: 20)
                NascenteStyle.drawLand(context, .field, .none, .farm, at: CGPoint(x: 346, y: 114), unit: 38)
            }
            Image(systemName: "book.fill").font(.system(size: 30)).foregroundStyle(NascenteStyle.people(0)).at(346, 182)
            SceneLabel("tropas").at(418, 46)
            SceneLabel("trabalhos").at(418, 114)
            SceneLabel("saberes").at(418, 182)
        }
    }
}

private struct FoundScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.fog) {
            MapDrawing(x: 104, y: 100, unit: 37) { patch in
                patch.tile(-1, 0, .wood)
                patch.tile(0, 0, .field, .spring)
                patch.tile(1, 0, .field, .soil)
                patch.tile(-1, -1, .field)
                patch.tile(0, -1, .hill)
                patch.tile(-1, 1, .field, .fruit)
                patch.tile(0, 1, .wood)
                patch.troop(.spear, 0, -1, 0, isReady: true)
            }
            SceneArrow(60, 78, to: 96, 80, bend: 10)
            SceneArrow(206, 100, to: 272, 100)
            FoodBadge(text: "4").at(238, 72)
            MapDrawing(x: 374, y: 100, unit: 37) { patch in
                patch.tile(-1, 0, .wood, owner: 0)
                patch.tile(0, 0, .field, owner: 0)
                patch.tile(1, 0, .field, .soil, owner: 0)
                patch.tile(-1, -1, .field, owner: 0)
                patch.tile(0, -1, .hill, owner: 0)
                patch.tile(-1, 1, .field, .fruit, owner: 0)
                patch.tile(0, 1, .wood, owner: 0)
                NascenteStyle.drawVillage(patch.context, owner: 0, level: 1, at: patch.center(0, 0), unit: patch.unit)
            }
            SceneLabel("pare na gota").at(104, 212)
            SceneLabel("vila nova!", color: Theme.done).at(374, 212)
        }
    }
}

private struct WorkScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.backdrop) {
            MapDrawing(x: 62, y: 74, unit: 44) { patch in
                patch.tile(0, 0, .field, .fruit, owner: 0)
                patch.tile(1, 0, .field, .soil, owner: 0)
                patch.tile(0, 1, .wood, .game, owner: 0)
                patch.plus(0, 0)
                patch.plus(1, 0)
                patch.plus(0, 1)
            }
            ScenePointer().at(76, 82)
            SceneArrow(196, 106, to: 244, 106)
            ForEach(0..<3, id: \.self) { index in
                ZStack {
                    Circle().fill(Color(light: 0xE0A878, dark: 0xE0A878))
                    Face(.happy, size: 24)
                }
                .frame(width: 34, height: 34).at(268 + CGFloat(index) * 24, 88 + CGFloat(index % 2) * 34)
            }
            SceneLabel("moradores").at(290, 164)
            SceneArrow(340, 106, to: 380, 106)
            Canvas { context, _ in NascenteStyle.drawVillage(context, owner: 0, level: 2, at: CGPoint(x: 428, y: 102), unit: 56) }
            SceneLabel("nível 2!", color: Theme.done).at(428, 164)
        }
    }
}

private struct SkillsScene: View {
    private let branches: [(String, [Skill])] = [
        ("Campo", [.farming, .feasts, .trade]), ("Caminhos", [.riding, .roads, .couriers]), ("Serra", [.climbing, .mining, .forge]), ("Águas e matas", [.fishing, .archery, .engines]),
    ]

    var body: some View {
        TutorialScene(NascenteStyle.backdrop) {
            ForEach(Array(branches.enumerated()), id: \.offset) { index, branch in
                let x = 66 + CGFloat(index) * 116
                Text(branch.0).font(.system(size: 13, weight: .bold)).foregroundStyle(NascenteStyle.ink).fixedSize().at(x, 28)
                ForEach(Array(branch.1.enumerated()), id: \.offset) { step, skill in
                    SkillLook(name: NascenteText.skill(skill), isKnown: step == 0 && index < 2, isOpen: step == 0 || (step == 1 && index < 2)).at(x, 66 + CGFloat(step) * 56)
                    if step < 2 { SceneArrow(x, 84 + CGFloat(step) * 56, to: x, 103 + CGFloat(step) * 56, color: NascenteStyle.nobody) }
                }
            }
            SceneBadge("checkmark", color: Theme.done, size: 17).at(110, 50)
            SceneBadge("checkmark", color: Theme.done, size: 17).at(226, 50)
        }
    }
}

private struct SkillLook: View {
    let name: String
    let isKnown: Bool, isOpen: Bool

    var body: some View {
        Text(name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isKnown ? NascenteStyle.onPeople : isOpen ? NascenteStyle.ink : Theme.quietInk)
            .frame(width: 98, height: 32)
            .background(isKnown ? NascenteStyle.people(0) : NascenteStyle.panel, in: .rect(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(isOpen ? NascenteStyle.people(0) : Theme.line, lineWidth: isOpen ? 1.8 : 1) }
    }
}

private struct TroopsScene: View {
    private let samples: [(UnitKind, String)] = [
        (.scout, "vai longe"), (.spear, "faz de tudo"), (.archer, "atira a 2 casas"), (.rider, "chega depressa"), (.engine, "atira a 3 casas"), (.guardian, "difícil de cair"),
    ]

    var body: some View {
        TutorialScene(NascenteStyle.backdrop) {
            ForEach(0..<6, id: \.self) { index in
                let x = 86 + CGFloat(index % 3) * 154, y = 62 + CGFloat(index / 3) * 106
                ScenePanel(146, 98, color: NascenteStyle.panel).at(x, y)
                Canvas { [kind = samples[index].0] context, size in NascenteStyle.drawPiece(context, kind, 0, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: 20) }
                    .frame(width: 50, height: 50).at(x, y - 20)
                Text(NascenteText.unit(samples[index].0)).font(.system(size: 13, weight: .bold)).foregroundStyle(NascenteStyle.ink).fixedSize().at(x, y + 16)
                Text(samples[index].1).font(.system(size: 12)).foregroundStyle(Theme.quietInk).fixedSize().at(x, y + 34)
            }
        }
    }
}

private struct FightScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.fog) {
            MapDrawing(x: 116, y: 108, unit: 48) { patch in
                patch.tile(-1, 0, .field)
                patch.tile(0, 0, .field)
                patch.tile(1, 0, .field)
                patch.tile(2, 0, .wood)
                patch.tile(-1, 1, .wood)
                patch.tile(0, 1, .field)
                patch.tile(1, 1, .hill)
                patch.tile(-1, -1, .field)
                patch.tile(0, -1, .field)
                patch.tile(1, -1, .field)
                patch.context.stroke(patch.hex(1, 0, 0.88), with: .color(NascenteStyle.target), lineWidth: 5)
                patch.troop(.spear, 0, 0, 0, isReady: true)
                patch.troop(.spear, 1, 1, 0)
            }
            SceneArrow(148, 100, to: 176, 100, color: NascenteStyle.people(0))
            ScenePointer().at(212, 122)
            Text("tira 10, leva 5").font(.system(size: 13, weight: .semibold)).foregroundStyle(NascenteStyle.ink).fixedSize()
                .padding(.horizontal, 8).frame(height: 24).background(NascenteStyle.panel, in: .rect(cornerRadius: 6)).at(200, 46)
            Villager(kind: .spear, mood: .angry).at(378, 86)
            Villager(kind: .spear, seat: 1, mood: .surprised).at(440, 86)
            SceneLabel("quem defende revida").at(394, 168)
        }
    }
}

private struct SiegeScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.backdrop) {
            ForEach(0..<3, id: \.self) { index in
                ScenePanel(146, 200, color: NascenteStyle.panel).at(86 + CGFloat(index) * 154, 115)
                SceneStep(index + 1).at(86 + CGFloat(index) * 154, 36)
            }
            MapDrawing(x: 86, y: 110, unit: 48) { patch in
                patch.tile(0, 0, .field, owner: 1)
                NascenteStyle.drawVillage(patch.context, owner: 1, level: 1, at: patch.center(0, 0), unit: patch.unit, isOccupied: true)
                patch.troop(.rider, 0, 0, 0, isHome: true)
            }
            Image(systemName: "hourglass").font(.system(size: 46)).foregroundStyle(NascenteStyle.earth).at(240, 108)
            MapDrawing(x: 394, y: 110, unit: 48) { patch in
                patch.tile(0, 0, .field, owner: 0)
                NascenteStyle.drawVillage(patch.context, owner: 0, level: 1, at: patch.center(0, 0), unit: patch.unit, isOccupied: true)
                patch.troop(.rider, 0, 0, 0, isHome: true)
            }
            SceneLabel("entre").at(86, 186)
            SceneLabel("aguente uma volta").at(240, 186)
            SceneLabel("é sua!", color: Theme.done).at(394, 186)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(NascenteStyle.fog) {
            MapDrawing(x: 66, y: 112, unit: 44) { patch in
                patch.tile(0, 0, .field, owner: 0)
                patch.tile(1, 0, .field, .fruit, owner: 0)
                patch.tile(0, -1, .wood, owner: 0)
                patch.tile(0, 1, .field, .fruit, owner: 0)
                patch.tile(1, -1, .field)
                patch.tile(1, 1, .field)
                patch.tile(2, 0, .field)
                patch.tile(3, 0, .field, .spring)
                patch.tile(2, 1, .wood)
                patch.plus(1, 0)
                patch.plus(0, 1)
                NascenteStyle.drawVillage(patch.context, owner: 0, level: 1, isCapital: true, at: patch.center(0, 0), unit: patch.unit)
                patch.troop(.scout, 0, 1, -1, isReady: true)
            }
            SceneArrow(204, 44, to: 292, 82, bend: 16)
            Villager(kind: .scout).at(414, 106)
            SceneLabel("Achei água!").at(410, 34)
        }
    }
}
