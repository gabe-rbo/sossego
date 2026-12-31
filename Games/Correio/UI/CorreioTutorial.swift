import CorreioRules
import SuiteUI
import SwiftUI

extension CorreioModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Quem guarda qual carta?",
                "Cada um tem uma carta escondida. Descubra a dos outros e proteja a sua. Quem fica por último ganha a rodada e um coração.") { SecretScene() },
            TutorialPage(
                "Compre uma, jogue uma",
                "Na sua vez você compra uma carta e fica com duas. Escolha uma para jogar e faça o que ela manda. A outra continua escondida com você.") { TurnScene() },
            TutorialPage(
                "Chute, espie e compare",
                "Com a Fofoqueira, chute a carta de alguém: se acertar, a pessoa sai. O Vizinho espia uma carta. Com o Valentão, sai quem tiver a menor.") { AttackScene() },
            TutorialPage(
                "Proteja, troque e embaralhe",
                "Com a Madrinha, ninguém mexe com você até a sua próxima vez. O Pé de Valsa faz alguém largar a carta. O Carteiro troca a sua com a de alguém.") { TrickScene() },
            TutorialPage(
                "As duas mais altas",
                "O Amor Secreto vale oito, mas, se sair da sua mão, você está fora. A Noiva precisa ser jogada se estiver com o Pé de Valsa ou o Carteiro.") { HighScene() },
            TutorialPage(
                "Se o monte acabar",
                "Os que ainda estão no jogo mostram as cartas, e a mais alta ganha a rodada. Por isso vale a pena guardar uma carta alta para o fim.") { EndScene() },
            TutorialPage(
                "Um bom começo",
                "Jogue a carta mais baixa e olhe a lista ao lado: ela mostra quantas cartas de cada tipo ainda não apareceram. Assim o seu chute fica bem melhor!") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

private struct Dancer: View {
    let color: Color
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            RoundedTop(24).fill(color).frame(width: 62, height: 32).offset(y: 32)
            Circle().fill(Color(light: 0xE8B78A, dark: 0xE8B78A)).frame(width: 46, height: 46)
            Face(mood, size: 32).offset(y: 3)
            Capsule().fill(Color(light: 0xD9A441, dark: 0xD9A441)).frame(width: 66, height: 9).offset(y: -15)
            RoundedTop(10).fill(Color(light: 0xE7BC63, dark: 0xE7BC63)).frame(width: 34, height: 16).offset(y: -26)
        }
        .frame(width: 70, height: 98)
    }
}

private struct Three: View {
    let guests: [Guest]
    let notes: [String]

    var body: some View {
        ForEach(0..<3, id: \.self) { index in
            let x = 88 + CGFloat(index) * 152
            ScenePanel(140, 200, color: CorreioStyle.panel).at(x, 115)
            NoteCard(guest: guests[index], width: 78).at(x, 80)
            Text(guests[index].name).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(CorreioStyle.color(guests[index])).fixedSize().at(x, 156)
            Text(notes[index]).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.ink).fixedSize().at(x, 182)
        }
    }
}

// MARK: Páginas

private struct SecretScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) {
            Bunting().frame(width: 480, height: 48).at(240, 24)
            ForEach(0..<4, id: \.self) { index in
                let x = 66 + CGFloat(index) * 116
                Dancer(color: CorreioStyle.flags[index], mood: [.happy, .surprised, .sleepy, .happy][index]).at(x, 104)
                NoteCard(guest: index == 0 ? .bride : nil, width: 44).at(x, 186)
            }
        }
    }
}

private struct TurnScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) {
            ForEach(0..<3, id: \.self) { index in NoteCard(guest: nil, width: 62).at(56 + CGFloat(index) * 4, 100 - CGFloat(index) * 4) }
            SceneStep(1).at(30, 176)
            SceneLabel("compre").at(80, 176)
            SceneArrow(106, 98, to: 146, 98)
            NoteCard(guest: .courier, width: 68).at(196, 98)
            NoteCard(guest: .gossip, width: 68).at(272, 98)
            SceneLabel("fica com você").at(196, 176)
            SceneArrow(314, 98, to: 354, 98)
            NoteCard(guest: .gossip, width: 78).at(408, 98)
            SceneStep(2).at(370, 176)
            SceneLabel("jogue").at(416, 176)
        }
    }
}

private struct AttackScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) { Three(guests: [.gossip, .neighbor, .bully], notes: ["chuta uma carta", "espia uma carta", "a menor sai"]) }
    }
}

private struct TrickScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) { Three(guests: [.godmother, .dancer, .courier], notes: ["protege você", "larga e compra", "troca de carta"]) }
    }
}

private struct HighScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) {
            ScenePanel(216, 200, color: CorreioStyle.panel).at(122, 115)
            ScenePanel(216, 200, color: CorreioStyle.panel).at(358, 115)
            NoteCard(guest: .crush, width: 84).at(82, 96)
            Dancer(color: CorreioStyle.flags[2], mood: .sad).at(178, 98)
            Text("largou, saiu").font(.system(size: 13.5, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().at(122, 186)
            NoteCard(guest: .bride, width: 84).at(312, 88)
            NoteCard(guest: .dancer, width: 48).at(410, 60)
            NoteCard(guest: .courier, width: 48).at(410, 132)
            Text("com 5 ou 6, sai a Noiva").font(.system(size: 13.5, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().at(358, 186)
        }
    }
}

private struct EndScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) {
            RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.quietInk, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(width: 66, height: 92).at(70, 96)
            SceneLabel("monte vazio").at(70, 166)
            SceneArrow(122, 96, to: 164, 96)
            NoteCard(guest: .godmother, width: 58).at(222, 148)
            Dancer(color: CorreioStyle.flags[1], mood: .sad).at(222, 54)
            NoteCard(guest: .bride, width: 58).at(356, 148)
            Dancer(color: CorreioStyle.flags[3]).at(356, 54)
            Image(systemName: "heart.fill").font(.system(size: 30)).foregroundStyle(CorreioStyle.heart).at(430, 60)
            SceneLabel("ganhou!", color: Theme.done, isStrong: true).at(356, 208)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(CorreioStyle.backdrop) {
            Dancer(color: CorreioStyle.flags[0]).at(70, 126)
            SceneLabel("Você tem o Vizinho!").at(98, 54)
            NoteCard(guest: .gossip, width: 76).at(176, 136)
            ScenePanel(210, 176, color: CorreioStyle.panel).at(354, 115)
            ForEach(0..<4, id: \.self) { index in
                let guest = [Guest.neighbor, .bully, .godmother, .dancer][index], y = 54 + CGFloat(index) * 40
                Image(systemName: guest.symbol).font(.system(size: 17)).foregroundStyle(CorreioStyle.color(guest)).at(280, y)
                Text(guest.name).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().frame(width: 90, alignment: .leading).at(346, y)
                Text(index == 0 ? "restam 2" : "acabou").font(.system(size: 12.5, weight: .bold)).foregroundStyle(index == 0 ? Theme.done : Theme.quietInk).fixedSize().at(424, y)
            }
        }
    }
}
