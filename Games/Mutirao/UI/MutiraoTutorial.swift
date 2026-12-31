import MutiraoRules
import SuiteUI
import SwiftUI

extension MutiraoModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Todo mundo no mesmo time",
                "Quatro doenças se espalham pelo Brasil, e o seu grupo corre para achar a cura de cada uma. Com as quatro curas, vocês vencem. Ninguém ganha sozinho.") { TeamScene() },
            TutorialPage(
                "Cada vez tem três partes",
                "Primeiro você faz até quatro ações. Depois compra duas cartas. No fim vem o contágio, que põe casos novos em algumas cidades.") { TurnScene() },
            TutorialPage(
                "Ande e trate",
                "Clique em uma cidade azulada para ir até ela. Lá, o botão Tratar tira um caso. Cada passo e cada caso tratado gastam uma ação.") { TreatScene() },
            TutorialPage(
                "Como achar uma cura",
                "Junte cinco cartas da mesma cor, vá a uma cidade com posto e clique em Achar a cura. Brasília já começa com um posto. Nas opções, dá para baixar para quatro cartas.") { CureScene() },
            TutorialPage(
                "Uma carta também ajuda de outros jeitos",
                "Gaste a carta de uma cidade para voar até lá, ou para erguer um posto onde você está. Mas pense bem: carta gasta não vira cura.") { CardScene() },
            TutorialPage(
                "Passe cartas aos parceiros",
                "Quando dois estão na mesma cidade, a carta daquela cidade pode mudar de mão. É assim que alguém junta as cinco mais depressa.") { ShareScene() },
            TutorialPage(
                "Cuidado com o surto",
                "Uma cidade aguenta três casos de cada doença. O quarto vira um surto e leva um caso a cada vizinha. Com oito surtos, o jogo acaba.") { OutbreakScene() },
            TutorialPage(
                "Quando sai uma epidemia",
                "Uma cidade nova recebe três casos de uma vez, e as que já adoeceram podem adoecer de novo logo em seguida. Trate as mais cheias.") { EpidemicScene() },
            TutorialPage(
                "Cada um tem um talento",
                "O ofício dá um poder só seu. As cartas de ajuda, como Carona e Noite tranquila, não gastam ação: guarde-as para um aperto.") { RoleScene() },
            TutorialPage(
                "Um bom começo",
                "Trate primeiro as cidades com círculo vermelho, que estão à beira de um surto. Depois, combinem quem junta cada cor. Boa sorte!") { StartScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Uma doença com cara: a mesma forma do mapa.
private struct Germ: View {
    let disease: Disease
    let size: CGFloat
    var mood = Face.Mood.angry

    var body: some View {
        ZStack {
            Mark(disease: disease).fill(MutiraoStyle.color(disease)).frame(width: size, height: size)
            Face(mood, size: size * 0.52, color: MutiraoStyle.panel).offset(y: size * (disease == .yellow ? 0.16 : 0.02))
        }
    }
}

/// Alguém do grupo: a carinha e, embaixo, a peça do ofício.
private struct Helper: View {
    let role: Role
    var mood = Face.Mood.happy
    var isMine = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(isMine ? Theme.selection : MutiraoStyle.road).frame(width: 56, height: 40).offset(y: 36)
            Circle().fill(MutiraoStyle.skin(role)).frame(width: 46, height: 46)
            Face(mood, size: 32).offset(y: 2)
            RoleBadge(role: role, size: 28, isMine: isMine).offset(y: 38)
        }
        .frame(width: 60, height: 112)
    }
}

extension MutiraoStyle {
    fileprivate static func skin(_ role: Role) -> Color {
        [Color(light: 0xF2C9A0, dark: 0xF2C9A0), Color(light: 0xC98F62, dark: 0xC98F62), Color(light: 0xE3AE7F, dark: 0xE3AE7F)][role.rawValue % 3]
    }
}

/// Uma cidade como a do mapa, com nome e casos.
private struct Town: View {
    let city: City
    var cases = 0
    var isOpen = false
    var hasPost = false
    var isAtRisk = false

    var body: some View {
        ZStack {
            if isAtRisk { Circle().stroke(MutiraoStyle.danger, lineWidth: 3).frame(width: 58, height: 58) }
            if isOpen { Circle().fill(Theme.selection.opacity(0.35)).frame(width: 52, height: 52) }
            Mark(disease: city.disease).fill(MutiraoStyle.color(city.disease)).frame(width: 32, height: 32)
            if hasPost { Image(systemName: "house.fill").font(.system(size: city.disease == .yellow ? 12 : 16, weight: .bold)).foregroundStyle(MutiraoStyle.panel).offset(y: city.disease == .yellow ? 5 : 0) }
            HStack(spacing: 2) {
                ForEach(0..<cases, id: \.self) { _ in
                    Mark(disease: city.disease).fill(MutiraoStyle.color(city.disease))
                        .overlay { Mark(disease: city.disease).stroke(MutiraoStyle.panel, lineWidth: 1) }
                        .frame(width: 14, height: 14)
                }
            }
            .offset(y: 23)
            Text(city.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().offset(y: 42)
        }
        .frame(width: 100, height: 104)
    }
}

/// O chão dos desenhos com mapa: terra, e as estradas entre os pontos dados.
private struct Ground: View {
    var roads: [(CGPoint, CGPoint)] = []

    var body: some View {
        Canvas { [roads] context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MutiraoStyle.land))
            var lines = Path()
            for (a, b) in roads {
                lines.move(to: a)
                lines.addLine(to: b)
            }
            context.stroke(lines, with: .color(MutiraoStyle.road), lineWidth: 4)
        }
    }
}

private func road(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> (CGPoint, CGPoint) { (CGPoint(x: x1, y: y1), CGPoint(x: x2, y: y2)) }

/// Um botão da tela do jogo.
private struct ActionLook: View {
    let title: String
    var symbol: String?
    var disease: Disease?

    var body: some View {
        HStack(spacing: 5) {
            if let disease { Mark(disease: disease).fill(MutiraoStyle.color(disease)).frame(width: 11, height: 11) }
            if let symbol { Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Theme.ink) }
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).fixedSize()
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(MutiraoStyle.paper, in: .rect(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, lineWidth: 1) }
    }
}

private let yellows = [12, 14, 16, 20, 19].map(City.init(rawValue:))

// MARK: Páginas

private struct TeamScene: View {
    var body: some View {
        TutorialScene(MutiraoStyle.sea) {
            MutiraoLand(inset: 0).fill(MutiraoStyle.land).frame(width: 440, height: 300).at(240, 170)
            Germ(disease: .green, size: 50).at(88, 58)
            Germ(disease: .yellow, size: 54).at(190, 44)
            Germ(disease: .purple, size: 46).at(292, 52)
            Germ(disease: .blue, size: 58).at(394, 58)
            Helper(role: .nurse).at(130, 160)
            Helper(role: .driver, isMine: true).at(240, 160)
            Helper(role: .researcher).at(350, 160)
        }
    }
}

private struct TurnScene: View {
    var body: some View {
        TutorialScene {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cell).frame(width: 136, height: 170).at(82 + CGFloat(index) * 158, 118)
                SceneStep(index + 1).at(82 + CGFloat(index) * 158, 34)
            }
            ForEach(0..<4, id: \.self) { index in
                Image(systemName: ["figure.walk", "cross.fill", "house.fill", "airplane"][index])
                    .font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.ink)
                    .frame(width: 42, height: 42).background(Theme.backdrop, in: .rect(cornerRadius: 10, style: .continuous))
                    .at(58 + CGFloat(index % 2) * 48, 84 + CGFloat(index / 2) * 48)
            }
            CardChip(card: Card(yellows[2]), isBig: true).at(240, 92)
            CardChip(card: Card(City(rawValue: 4)), isBig: true).at(240, 126)
            Germ(disease: .green, size: 34).at(368, 86)
            Germ(disease: .blue, size: 38).at(424, 92)
            Germ(disease: .purple, size: 32).at(394, 130)
            SceneLabel("até 4 ações").at(82, 180)
            SceneLabel("2 cartas").at(240, 180)
            SceneLabel("contágio").at(398, 180)
            SceneArrow(150, 118, to: 171, 118)
            SceneArrow(308, 118, to: 329, 118)
        }
    }
}

private struct TreatScene: View {
    var body: some View {
        TutorialScene {
            Ground(roads: [road(90, 95, 235, 95), road(90, 95, 60, 0), road(235, 95, 300, 0), road(235, 95, 240, 230)])
            Town(city: City(rawValue: 32), hasPost: true).at(90, 95)
            Town(city: City(rawValue: 31), cases: 2, isOpen: true).at(235, 95)
            RoleBadge(role: .driver, size: 32, isMine: true).at(62, 68)
            SceneArrow(82, 58, to: 208, 66, bend: 18)
            ScenePointer().at(256, 76)
            ActionLook(title: "Tratar", disease: .purple).at(390, 60)
            ScenePointer().at(412, 68)
            SceneLabel("1 ação").at(145, 26)
            Germ(disease: .purple, size: 34, mood: .sad).at(370, 126)
            SceneArrow(392, 126, to: 440, 126, isDashed: true)
            SceneLabel("azulada: dá para ir agora").at(110, 196)
            SceneLabel("menos um caso").at(390, 172)
        }
    }
}

private struct CureScene: View {
    var body: some View {
        TutorialScene {
            ForEach(Array(yellows.enumerated()), id: \.offset) { index, city in
                CardChip(card: Card(city), isBig: true).at(84, 42 + CGFloat(index) * 33)
            }
            SceneLabel("5 da mesma cor").at(84, 212)
            Text("+").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(Theme.quietInk).at(168, 104)
            Town(city: City(rawValue: 32), hasPost: true).at(230, 112)
            SceneLabel("um posto").at(230, 180)
            SceneArrow(286, 104, to: 334, 104)
            Circle().fill(Theme.glow).frame(width: 104, height: 104).at(400, 98)
            Image(systemName: "flask.fill").font(.system(size: 46)).foregroundStyle(MutiraoStyle.color(.yellow)).at(400, 96)
            Image(systemName: "checkmark.seal.fill").font(.system(size: 24)).foregroundStyle(Theme.done).at(438, 134)
            SceneLabel("cura achada!", color: Theme.done).at(400, 180)
        }
    }
}

private struct CardScene: View {
    var body: some View {
        TutorialScene {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cell).frame(width: 212, height: 190).at(124, 115)
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cell).frame(width: 212, height: 190).at(356, 115)
            CardChip(card: Card(City(rawValue: 14)), isBig: true).at(124, 42)
            RoleBadge(role: .driver, size: 32, isMine: true).at(52, 132)
            SceneArrow(72, 118, to: 158, 112, bend: 22, isDashed: true)
            Image(systemName: "airplane").font(.system(size: 22)).foregroundStyle(Theme.ink).at(112, 82)
            Town(city: City(rawValue: 14)).at(186, 124)
            SceneLabel("voar até lá").at(124, 190)
            CardChip(card: Card(City(rawValue: 16)), isBig: true).at(356, 42)
            SceneArrow(356, 60, to: 356, 90)
            Town(city: City(rawValue: 16), hasPost: true).at(356, 118)
            RoleBadge(role: .driver, size: 30, isMine: true).at(322, 96)
            SceneLabel("erguer um posto ali").at(356, 190)
        }
    }
}

private struct ShareScene: View {
    var body: some View {
        TutorialScene {
            Ground(roads: [road(240, 176, 0, 206), road(240, 176, 480, 206)])
            Town(city: City(rawValue: 20)).at(240, 176)
            Helper(role: .driver, isMine: true).at(120, 100)
            Helper(role: .researcher).at(360, 100)
            CardChip(card: Card(City(rawValue: 20)), isBig: true).at(240, 72)
            SceneArrow(164, 96, to: 312, 96)
            SceneLabel("Vocês dois em Salvador").at(240, 32)
        }
    }
}

private struct OutbreakScene: View {
    var body: some View {
        TutorialScene {
            Ground(roads: [road(240, 104, 90, 60), road(240, 104, 390, 60), road(240, 104, 110, 170), road(240, 104, 385, 170)])
            Town(city: City(rawValue: 24), cases: 1).at(74, 62)
            Town(city: City(rawValue: 25), cases: 1).at(404, 62)
            Town(city: City(rawValue: 27), cases: 1).at(90, 172)
            Town(city: City(rawValue: 28), cases: 1).at(396, 172)
            Image(systemName: "burst.fill").font(.system(size: 116)).foregroundStyle(MutiraoStyle.danger.opacity(0.3)).at(240, 104)
            Germ(disease: .purple, size: 58).at(240, 102)
            SceneArrow(196, 88, to: 116, 66, color: MutiraoStyle.danger)
            SceneArrow(284, 88, to: 362, 66, color: MutiraoStyle.danger)
            SceneArrow(198, 122, to: 130, 156, color: MutiraoStyle.danger)
            SceneArrow(282, 122, to: 354, 156, color: MutiraoStyle.danger)
            SceneLabel("o quarto caso!", color: MutiraoStyle.danger).at(240, 184)
        }
    }
}

private struct EpidemicScene: View {
    var body: some View {
        TutorialScene {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MutiraoStyle.danger).frame(width: 96, height: 130).at(84, 100)
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 34)).foregroundStyle(MutiraoStyle.panel).at(84, 76)
            Text("Epidemia").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(MutiraoStyle.panel).at(84, 130)
            SceneLabel("sai entre as cartas").at(84, 192)
            SceneArrow(142, 78, to: 204, 60)
            SceneArrow(142, 130, to: 204, 160)
            Town(city: City(rawValue: 38), cases: 3, isAtRisk: true).at(256, 62)
            SceneLabel("três casos de uma vez").at(388, 58)
            ForEach(0..<3, id: \.self) { index in
                CardChip(card: Card(City(rawValue: [4, 31, 42][index])), isBig: true).at(268, 140 + CGFloat(index) * 30)
            }
            SceneArrow(324, 200, to: 324, 144, bend: -14, color: MutiraoStyle.danger)
            SceneLabel("voltam a sair logo").at(412, 174)
        }
    }
}

private struct RoleScene: View {
    private let samples: [(Role, String, String)] = [
        (.nurse, "Enfermeira", "trata tudo de uma vez"), (.driver, "Motorista", "anda duas ligações"), (.researcher, "Cientista", "cura com menos cartas"),
    ]

    var body: some View {
        TutorialScene {
            ForEach(Array(samples.enumerated()), id: \.offset) { index, sample in
                let x = 84 + CGFloat(index) * 156
                Helper(role: sample.0, isMine: index == 1).at(x, 62)
                Text(sample.1).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink).at(x, 128)
                Text(sample.2).font(.system(size: 11.5)).foregroundStyle(Theme.quietInk).fixedSize().at(x, 146)
            }
            SceneLabel("ajudas").at(66, 196)
            CardChip(card: Card(.ride), isBig: true).at(162, 196)
            CardChip(card: Card(.calm), isBig: true).at(272, 196)
            CardChip(card: Card(.vaccine), isBig: true).at(394, 196)
        }
    }
}

private struct StartScene: View {
    var body: some View {
        TutorialScene {
            Ground(roads: [road(110, 92, 270, 92), road(110, 92, 40, 0), road(270, 92, 330, 0), road(110, 92, 0, 120)])
            Town(city: City(rawValue: 32), hasPost: true).at(110, 92)
            Town(city: City(rawValue: 31), cases: 3, isAtRisk: true).at(270, 92)
            RoleBadge(role: .driver, size: 32, isMine: true).at(80, 66)
            SceneArrow(138, 60, to: 236, 60, bend: 16)
            SceneLabel("à beira de um surto", color: MutiraoStyle.danger).at(270, 168)
            Helper(role: .nurse).at(408, 104)
            SceneLabel("Eu junto as roxas!").at(394, 30)
        }
    }
}
