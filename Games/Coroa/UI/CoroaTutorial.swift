import CoroaRules
import SuiteCore
import SuiteUI
import SwiftUI

extension CoroaModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Uma coroa em três pedaços",
                "O feiticeiro Nerval partiu a coroa, e o rei não acorda mais. Ache os três pedaços e enfrente Nerval no castelo. Não há pressa: tudo fica guardado sozinho.") { CrownScene() },
            TutorialPage(
                "Ande pelo mundo",
                "Use as setas ou clique aonde quer ir. Espaço fala com as pessoas, abre baús e puxa alavancas. A tecla M abre o menu.") { WalkScene() },
            TutorialPage(
                "Converse com todo mundo",
                "As pessoas das vilas dizem para onde ir e contam o ponto fraco dos monstros. Alguns até entram no seu grupo, que começa com Tomé e Lia.") { TalkScene() },
            TutorialPage(
                "Lute por turnos",
                "Monstros aparecem pelo caminho. Na vez de um herói, escolha Atacar, Técnicas, Bolsa ou Defender. Clicar em um monstro também ataca.") { FightScene() },
            TutorialPage(
                "Procure o ponto fraco",
                "Fogo, gelo, raio ou luz: quase todo monstro tem medo de um deles e leva bem mais dano. A gosma, por exemplo, não suporta fogo.") { WeakScene() },
            TutorialPage(
                "Cuide do grupo",
                "Vida baixa? Use uma erva da bolsa ou uma técnica de cura. Na pousada, o grupo dorme e acorda inteiro. As fontes das masmorras fazem o mesmo.") { RestScene() },
            TutorialPage(
                "Fique mais forte",
                "Vencer dá experiência e moedas. A cada nível, o grupo melhora e aprende técnicas. Com as moedas, compre armas e proteções nas vilas.") { GrowScene() },
            TutorialPage(
                "Cair não é o fim",
                "Se todos caírem, o grupo acorda no último lugar em que descansou. Pode perder metade das moedas, mas guarda toda a experiência.") { FallScene() },
            TutorialPage(
                "Um bom começo",
                "Fale com todos na primeira vila, compre ervas e lute um pouco ali perto. Durma na pousada antes de entrar em uma masmorra. Boa aventura!") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um pedaço de mundo: o céu, o chão e o que se desenha em cima, com `unit` pontos por casa.
private struct World: View {
    var sky = Color(light: 0xF6D9B8, dark: 0x3A2F4A)
    var ground = Color(light: 0xA9CB7C, dark: 0x3F5B33)
    var horizon: CGFloat = 130
    var unit: CGFloat = 100
    let draw: @MainActor @Sendable (Pen) -> Void

    var body: some View {
        Canvas { [sky, ground, horizon, unit, draw] context, size in
            MainActor.assumeIsolated {
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(sky))
                context.fill(Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)), with: .color(ground))
                draw(Pen(context: context, unit: unit))
            }
        }
    }
}

/// Uma caneta com a origem em um ponto do quadro.
@MainActor private func spot(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ pen: Pen) -> Pen {
    pen.moved(Double(x / pen.unit), Double(y / pen.unit), scale: Double(size / pen.unit))
}

private struct Command: View {
    let title: String, symbol: String
    var isPicked = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(isPicked ? Theme.cell : Theme.ink).frame(width: 18)
            Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(isPicked ? Theme.cell : Theme.ink).fixedSize()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(width: 120, height: 32)
        .background(isPicked ? Theme.selection : Theme.cell, in: .rect(cornerRadius: 8, style: .continuous))
    }
}

private struct KeyCap: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink)
            .frame(width: 30, height: 30).background(Theme.cell, in: .rect(cornerRadius: 7, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5) }
    }
}

// MARK: Páginas

private struct CrownScene: View {
    var body: some View {
        TutorialScene {
            World(horizon: 170) { pen in
                let wall = Color(light: 0x7A6791, dark: 0x251E33), castle = spot(384, 168, 86, pen)
                castle.box(0, -0.35, 1.0, 0.8, wall)
                for (x, height) in [(-0.55, 1.15), (0.55, 1.15), (0, 1.28)] {
                    castle.box(x, -height / 2 + 0.05, 0.3, height, wall)
                    castle.shape([(x - 0.22, -height + 0.08), (x, -height - 0.3), (x + 0.22, -height + 0.08)], wall)
                    castle.box(x, -height + 0.35, 0.08, 0.14, Ink.gold, round: 0.04)
                }
                // Os três pedaços da coroa.
                for (x, y, tilt) in [(128, 62, -14), (188, 44, 0), (248, 62, 14)] as [(CGFloat, CGFloat, Double)] {
                    var piece = spot(x, y, 50, pen)
                    piece.context.rotate(by: .degrees(tilt))
                    piece.shape([(-0.45, 0.35), (-0.45, -0.2), (-0.2, 0.05), (0, -0.4), (0.2, 0.05), (0.45, -0.2), (0.45, 0.35)], Ink.gold)
                    piece.box(0, 0.27, 0.9, 0.16, Ink.darkGold)
                    piece.oval(0, 0.05, 0.16, 0.16, Ink.red)
                }
                PeopleArt.draw(.hero(.tome), facing: .right, with: spot(120, 172, 92, pen))
                PeopleArt.draw(.hero(.lia), facing: .right, with: spot(196, 176, 92, pen))
            }
            SceneArrow(236, 178, to: 304, 178)
        }
    }
}

private struct WalkScene: View {
    var body: some View {
        TutorialScene {
            World(horizon: 0) { pen in
                let path = Color(light: 0xE3CD9C, dark: 0x8C7850)
                pen.box(1.83, 1.5, 3.66, 0.5, path)
                for x in [0.35, 1.0, 2.9, 3.5] {
                    pen.box(x, 0.72, 0.1, 0.3, Ink.darkWood)
                    pen.oval(x, 0.45, 0.5, 0.5, Ink.darkGreen)
                    pen.oval(x - 0.06, 0.39, 0.3, 0.3, Ink.green)
                }
                // Um baú.
                let chest = spot(338, 146, 60, pen)
                chest.box(0, 0.12, 0.8, 0.42, Ink.wood, round: 0.05)
                chest.box(0, -0.16, 0.84, 0.26, Ink.darkWood, round: 0.1)
                chest.box(0, 0, 0.16, 0.2, Ink.gold, round: 0.03)
                PeopleArt.draw(.hero(.tome), facing: .right, step: 1, with: spot(90, 134, 92, pen))
            }
            SceneArrow(126, 158, to: 298, 158, isDashed: true)
            KeyCap(symbol: "arrow.up").at(424, 122)
            KeyCap(symbol: "arrow.left").at(391, 155)
            KeyCap(symbol: "arrow.down").at(424, 155)
            KeyCap(symbol: "arrow.right").at(457, 155)
            SceneLabel("Espaço: abrir").at(338, 200)
            SceneLabel("M: menu").at(60, 204)
        }
    }
}

private struct TalkScene: View {
    var body: some View {
        TutorialScene {
            World(horizon: 146) { pen in
                let house = spot(400, 112, 100, pen)
                house.box(0, 0.1, 0.9, 0.7, Ink.hex(0xEBD9B8))
                house.shape([(-0.6, -0.22), (0, -0.72), (0.6, -0.22)], Ink.darkRed)
                house.box(0, 0.25, 0.22, 0.4, Ink.darkWood, round: 0.04)
                PeopleArt.draw(.hero(.tome), facing: .right, with: spot(74, 158, 92, pen))
                PeopleArt.draw(.hero(.lia), facing: .right, with: spot(140, 162, 92, pen))
                PeopleArt.draw(.elder, facing: .left, with: spot(260, 158, 92, pen))
            }
            SceneLabel("A gosma tem medo de fogo!").at(226, 48)
            SceneArrow(258, 62, to: 260, 92)
        }
    }
}

private struct FightScene: View {
    var body: some View {
        TutorialScene {
            World(horizon: 104) { pen in
                MonsterArt.draw(.slime, with: spot(66, 146, 96, pen))
                MonsterArt.draw(.bat, with: spot(150, 104, 86, pen))
                PeopleArt.fighter(.tome, isActing: true, isDown: false, with: spot(262, 138, 92, pen))
                PeopleArt.fighter(.lia, isActing: false, isDown: false, with: spot(310, 160, 92, pen))
            }
            Command(title: "Atacar", symbol: "burst", isPicked: true).at(408, 48)
            Command(title: "Técnicas", symbol: "sparkles").at(408, 86)
            Command(title: "Bolsa", symbol: "bag").at(408, 124)
            Command(title: "Defender", symbol: "shield").at(408, 162)
            SceneLabel("Vez de Tomé").at(250, 58)
        }
    }
}

private struct WeakScene: View {
    private let elements: [(Element, String, Color)] = [
        (.fire, "flame.fill", Ink.orange), (.ice, "snowflake", Ink.darkIce), (.thunder, "bolt.fill", Ink.darkGold), (.light, "sun.max.fill", Ink.gold),
    ]

    var body: some View {
        TutorialScene {
            World(horizon: 104) { pen in
                MonsterArt.draw(.slime, with: spot(96, 134, 116, pen))
                pen.glow(1.1, 1.2, 0.45, Ink.orange.opacity(0.9))
                PeopleArt.fighter(.lia, isActing: true, isDown: false, with: spot(276, 142, 100, pen))
            }
            Image(systemName: "flame.fill").font(.system(size: 36)).foregroundStyle(Ink.red).at(110, 104)
            SceneArrow(214, 96, to: 150, 104, bend: -10, color: Ink.red)
            SceneLabel("ponto fraco!", color: Theme.error, isStrong: true).at(104, 38)
            ForEach(Array(elements.enumerated()), id: \.offset) { index, item in
                let y = 42 + CGFloat(index) * 48
                ScenePanel(100, 40).at(406, y)
                Image(systemName: item.1).font(.system(size: 19)).foregroundStyle(item.2).at(380, y)
                Text(item.0.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(420, y)
            }
        }
    }
}

private struct RestScene: View {
    var body: some View {
        TutorialScene {
            ForEach(0..<3, id: \.self) { index in ScenePanel(146, 200).at(86 + CGFloat(index) * 154, 115) }
            Canvas { context, _ in
                let pen = Pen(context: context, unit: 80)
                // Uma erva.
                let herb = spot(86, 88, 80, pen)
                herb.curve((0, 0.45), (0.05, 0.1), (0, -0.2), 0.07, Ink.darkGreen)
                for (x, y) in [(-0.24, 0.0), (0.24, -0.06), (-0.18, -0.3), (0.2, -0.36), (0, -0.52)] { herb.oval(x, y, 0.36, 0.24, Ink.green) }
                // Uma cama.
                let bed = spot(240, 100, 100, pen)
                bed.box(-0.5, -0.05, 0.08, 0.6, Ink.darkWood)
                bed.box(0.5, 0.05, 0.08, 0.4, Ink.darkWood)
                bed.box(0, 0.1, 1.0, 0.2, Ink.wood)
                bed.box(0.08, -0.03, 0.82, 0.18, Ink.blue, round: 0.06)
                bed.oval(-0.32, -0.12, 0.26, 0.2, Ink.white)
                // Uma fonte.
                let well = spot(394, 94, 80, pen)
                well.oval(0, 0.3, 1.1, 0.4, Ink.darkStone)
                well.oval(0, 0.24, 0.92, 0.28, Ink.ice)
                well.box(0, -0.05, 0.16, 0.5, Ink.stone)
                well.curve((0, -0.3), (0.36, -0.36), (0.36, 0.2), 0.06, Ink.darkIce)
                well.curve((0, -0.3), (-0.36, -0.36), (-0.36, 0.2), 0.06, Ink.darkIce)
            }
            Face(.sleepy, size: 22).at(208, 90)
            SceneLabel("erva").at(86, 168)
            SceneLabel("pousada").at(240, 168)
            SceneLabel("fonte").at(394, 168)
        }
    }
}

private struct GrowScene: View {
    var body: some View {
        TutorialScene {
            World(horizon: 168) { pen in
                PeopleArt.draw(.hero(.tome), facing: .down, with: spot(72, 154, 80, pen))
                PeopleArt.fighter(.tome, isActing: false, isDown: false, with: spot(250, 140, 124, pen))
            }
            SceneArrow(116, 126, to: 180, 126)
            SceneLabel("nível 1").at(72, 64)
            SceneLabel("nível 5!", color: Theme.done, isStrong: true).at(250, 40)
            Command(title: "Arma", symbol: "wand.and.rays").at(400, 58)
            Command(title: "Proteção", symbol: "shield").at(400, 98)
            Command(title: "Amuleto", symbol: "circle.hexagongrid").at(400, 138)
        }
    }
}

private struct FallScene: View {
    var body: some View {
        TutorialScene {
            World(sky: Color(light: 0xD8CFE0, dark: 0x2B2538), horizon: 104) { pen in
                PeopleArt.fighter(.tome, isActing: false, isDown: true, with: spot(80, 128, 90, pen))
                PeopleArt.fighter(.lia, isActing: false, isDown: true, with: spot(150, 164, 90, pen))
                PeopleArt.draw(.hero(.tome), facing: .down, with: spot(336, 148, 90, pen))
                PeopleArt.draw(.hero(.lia), facing: .down, with: spot(412, 148, 90, pen))
            }
            SceneArrow(202, 128, to: 280, 128)
            SceneLabel("ai!").at(100, 60)
            SceneLabel("de volta à pousada", color: Theme.done).at(374, 56)
            SceneLabel("a experiência fica").at(374, 210)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene {
            World(horizon: 140) { pen in
                for x in [76.0, 404] {
                    let house = spot(x, 96, 96, pen)
                    house.box(0, 0.12, 0.9, 0.7, Ink.hex(0xEBD9B8))
                    house.shape([(-0.6, -0.2), (0, -0.66), (0.6, -0.2)], x < 200 ? Ink.darkBlue : Ink.darkRed)
                    house.box(0, 0.27, 0.22, 0.4, Ink.darkWood, round: 0.04)
                }
                for (index, look) in [Person.Look.innkeeper, .hero(.tome), .hero(.lia), .merchant].enumerated() {
                    PeopleArt.draw(look, facing: index < 2 ? .right : .left, with: spot(150 + CGFloat(index) * 62, 158, 88, pen))
                }
            }
            SceneLabel("pousada").at(76, 206)
            SceneLabel("loja").at(404, 206)
            SceneLabel("Prontos? Vamos!").at(240, 84)
        }
    }
}
