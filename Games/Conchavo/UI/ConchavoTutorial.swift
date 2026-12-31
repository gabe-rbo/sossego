import ConchavoRules
import SuiteUI
import SwiftUI

extension ConchavoModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Seja o último de pé",
                "Cada um tem dois aliados escondidos. Quem perde os dois sai do jogo. Vence quem sobrar, e mentir faz parte!") { StartScene() },
            TutorialPage(
                "Uma ação por vez",
                "Na sua vez, faça uma coisa só. Trabalhar dá uma moeda e ninguém impede. A vaquinha dá duas, mas alguém pode barrar.") { CoinScene() },
            TutorialPage(
                "Os aliados dão poderes",
                "Cada aliado permite uma ação melhor. Passe o mouse sobre as suas cartas quando esquecer o que elas fazem.") { AlliesScene() },
            TutorialPage(
                "Você pode blefar",
                "Ninguém vê as suas cartas. Então diga que tem o aliado que quiser, mesmo sem ter! O jogo marca com Blefe o que você não tem.") { BluffScene() },
            TutorialPage(
                "E pode duvidar",
                "Acha que é mentira? Aperte Duvidar. Se a pessoa mentiu, ela perde um aliado. Se disse a verdade, quem perde é você.") { DoubtScene() },
            TutorialPage(
                "Barre o que vier contra você",
                "O Advogado barra uma denúncia, a Cartomante barra um golpe e o Malandro barra a vaquinha de qualquer um. Também dá para barrar blefando.") { BlockScene() },
            TutorialPage(
                "Junte para o escândalo",
                "Com sete moedas, arme um escândalo e derrube um aliado de alguém. Não há defesa. Com dez moedas ou mais, ele é obrigatório.") { ScandalScene() },
            TutorialPage(
                "Um bom começo",
                "Comece dizendo a verdade e observe os outros. Os aliados que caem ficam à vista: conte quantos já saíram antes de duvidar.") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um jogador: uma cabeça, os ombros e uma cara.
private struct Player: View {
    let color: Color
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            RoundedTop(26).fill(color).frame(width: 66, height: 34).offset(y: 30)
            Circle().fill(Color(light: 0xE8B78A, dark: 0xE8B78A)).frame(width: 48, height: 48)
            Face(mood, size: 34)
        }
        .frame(width: 70, height: 96)
    }
}

private struct Coins: View {
    let count: Int

    var body: some View {
        HStack(spacing: -6) {
            ForEach(0..<count, id: \.self) { _ in
                Circle().fill(ConchavoStyle.coin).frame(width: 24, height: 24)
                    .overlay { Circle().strokeBorder(ConchavoStyle.backdrop, lineWidth: 2) }
            }
        }
    }
}

// MARK: Páginas

private struct StartScene: View {
    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            ForEach(0..<3, id: \.self) { index in
                let x = 88 + CGFloat(index) * 152
                Player(color: ConchavoStyle.color([Role.lawyer, .treasurer, .reporter][index]), mood: index == 1 ? .happy : .sad).at(x, 62)
                AllyCard(role: index == 1 ? nil : .trickster, width: 50, isFallen: index != 1).at(x - 28, 156)
                AllyCard(role: index == 1 ? nil : .seer, width: 50, isFallen: index != 1).at(x + 28, 156)
            }
            SceneLabel("fora").at(88, 210)
            SceneLabel("vence!", color: Theme.done, isStrong: true).at(240, 210)
            SceneLabel("fora").at(392, 210)
        }
    }
}

private struct CoinScene: View {
    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            ForEach(0..<2, id: \.self) { index in
                let y = 64 + CGFloat(index) * 102
                ScenePanel(300, 88, color: ConchavoStyle.panel).at(302, y)
                Text(index == 0 ? "Trabalhar" : "Vaquinha").font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().frame(width: 130, alignment: .leading).at(238, y - 14)
                Text(index == 0 ? "ninguém impede" : "podem barrar").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.quietInk).fixedSize().frame(width: 130, alignment: .leading).at(238, y + 14)
                Coins(count: index + 1).at(352, y)
                SceneBadge(index == 0 ? "checkmark" : "hand.raised.fill", color: index == 0 ? Theme.done : Theme.error, size: 32).at(420, y)
            }
            Player(color: ConchavoStyle.color(.lawyer)).at(76, 112)
            SceneLabel("sua vez").at(76, 184)
        }
    }
}

private struct AlliesScene: View {
    private let roles: [(Role, String)] = [
        (.treasurer, "+2 e toma 1"), (.reporter, "derruba um"), (.trickster, "toma até 2"), (.seer, "+1 e troca"), (.lawyer, "só defende"),
    ]

    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            ForEach(Array(roles.enumerated()), id: \.offset) { index, item in
                let x = 50 + CGFloat(index) * 95
                AllyCard(role: item.0, width: 80).at(x, 92)
                Text(item.1).font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().at(x, 170)
            }
            SceneLabel("a denúncia do Jornalista custa 4 moedas").at(240, 206)
        }
    }
}

private struct BluffScene: View {
    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            Player(color: ConchavoStyle.color(.lawyer)).at(80, 92)
            AllyCard(role: .lawyer, width: 46).at(56, 176)
            AllyCard(role: .seer, width: 46).at(106, 176)
            SceneLabel("Sou o Tesoureiro!", isStrong: true).at(220, 40)
            SceneArrow(150, 50, to: 118, 74, bend: 4)
            AllyCard(role: .treasurer, width: 92).at(230, 134)
            SceneLabel("Blefe", color: Theme.error, isStrong: true).at(230, 212)
            Player(color: ConchavoStyle.color(.reporter), mood: .surprised).at(394, 100)
            SceneLabel("será?").at(394, 172)
        }
    }
}

private struct DoubtScene: View {
    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            SceneLabel("Duvido!", color: Theme.error, isStrong: true).at(240, 24)
            ForEach(0..<2, id: \.self) { index in
                let x = 124 + CGFloat(index) * 232
                ScenePanel(216, 172, color: ConchavoStyle.panel).at(x, 130)
                AllyCard(role: index == 0 ? .lawyer : .treasurer, width: 64).at(x - 58, 114)
                SceneBadge(index == 1 ? "checkmark" : "xmark", color: index == 1 ? Theme.done : Theme.error, size: 32).at(x - 58, 176)
                SceneLabel(index == 0 ? "era mentira" : "era verdade", color: index == 0 ? Theme.error : Theme.done).at(x + 42, 66)
                Player(color: ConchavoStyle.color(index == 0 ? .reporter : .lawyer), mood: .sad).at(x + 42, 128)
                Text(index == 0 ? "quem mentiu perde" : "você perde").font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().at(x + 42, 194)
            }
        }
    }
}

private struct BlockScene: View {
    private let rows: [(Role, String)] = [(.lawyer, "denúncia"), (.seer, "golpe"), (.trickster, "vaquinha")]

    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, item in
                let x = 88 + CGFloat(index) * 152
                ScenePanel(140, 196, color: ConchavoStyle.panel).at(x, 115)
                AllyCard(role: item.0, width: 82).at(x, 84)
                Image(systemName: "hand.raised.fill").font(.system(size: 21)).foregroundStyle(Theme.error).at(x, 162)
                Text(item.1).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().at(x, 192)
            }
        }
    }
}

private struct ScandalScene: View {
    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            Player(color: ConchavoStyle.color(.lawyer)).at(70, 90)
            Coins(count: 7).at(84, 168)
            SceneLabel("7 moedas").at(84, 202)
            SceneArrow(150, 100, to: 214, 100)
            Image(systemName: "newspaper.fill").font(.system(size: 46)).foregroundStyle(Theme.ink).at(256, 94)
            SceneLabel("Escândalo!", color: Theme.error, isStrong: true).at(256, 146)
            SceneArrow(300, 100, to: 340, 100)
            AllyCard(role: .seer, width: 58, isFallen: true).at(380, 102)
            AllyCard(role: nil, width: 58).at(442, 102)
            SceneLabel("menos um aliado").at(408, 170)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(ConchavoStyle.backdrop) {
            Player(color: ConchavoStyle.color(.lawyer)).at(90, 116)
            SceneLabel("Já caíram os três...").at(110, 40)
            ForEach(0..<3, id: \.self) { index in AllyCard(role: .trickster, width: 66, isFallen: true).at(238 + CGFloat(index) * 78, 96) }
            SceneLabel("quem disser Malandro está mentindo!", color: Theme.done).at(316, 172)
        }
    }
}
