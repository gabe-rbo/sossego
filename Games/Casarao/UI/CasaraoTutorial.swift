import CasaraoRules
import SuiteUI
import SwiftUI

extension CasaraoModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Sumiu a coruja de prata!",
                "Alguém a levou, com um objeto, e a escondeu em um cômodo. Descubra quem, com o quê e onde antes dos outros.") { MysteryScene() },
            TutorialPage(
                "Três cartas ficam escondidas",
                "São 21 cartas: 6 pessoas, 6 objetos e 9 cômodos. Uma de cada tipo é a resposta. As outras são divididas entre vocês: se você tem uma carta, ela não é a resposta.") { DealScene() },
            TutorialPage(
                "Ande até um cômodo",
                "Lance os dados e clique em um lugar azul para ir até lá. Dois túneis cortam caminho: Adega com Cocheira e Biblioteca com Capela.") { WalkScene() },
            TutorialPage(
                "Faça uma pergunta",
                "Em um cômodo, escolha uma pessoa e um objeto. A pergunta sai completa: foi a Íris, com a corda, na adega? O cômodo é sempre aquele em que você está.") { AskScene() },
            TutorialPage(
                "Alguém mostra uma carta",
                "Os outros respondem em ordem. Quem não tem nenhuma das três passa. O primeiro que tiver mostra uma só, e só para quem perguntou.") { ShowScene() },
            TutorialPage(
                "O caderno anota sozinho",
                "Marca verde: a carta é daquela pessoa. X cinza: ela não tem. Ponto: talvez. Você também pode clicar em uma casa para fazer a sua marca.") { NotesScene() },
            TutorialPage(
                "Preste atenção nos outros",
                "Se alguém passa, não tem nenhuma daquelas três cartas. E, se todos passam, a resposta pode estar bem ali. As perguntas dos outros também contam.") { ListenScene() },
            TutorialPage(
                "Acuse quando tiver certeza",
                "Na sua vez, de qualquer lugar da casa, aponte os três. Acertou, venceu. Errou, você sai do caso e só responde às perguntas.") { AccuseScene() },
            TutorialPage(
                "Um bom começo",
                "Pergunte por cartas que você não tem. E um truque: misture uma carta sua na pergunta, para saber melhor das outras duas. Boa sorte!") { TrickScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um personagem com cara, na cor da peça dele.
private struct Guest: View {
    let suspect: Int
    var mood = Face.Mood.happy
    var isMine = false
    var scale: CGFloat = 1

    var body: some View {
        ZStack {
            Circle().fill([Color(light: 0xF1C9A5, dark: 0xF1C9A5), Color(light: 0xC78F64, dark: 0xC78F64), Color(light: 0xE2AE82, dark: 0xE2AE82)][suspect % 3])
                .frame(width: 46 * scale, height: 46 * scale).offset(y: -18 * scale)
            Face(mood, size: 32 * scale).offset(y: -16 * scale)
            Pawn(suspect: suspect, size: 34 * scale, isMine: isMine).offset(y: 19 * scale)
        }
        .frame(width: 56 * scale, height: 84 * scale)
    }
}

/// Uma carta virada para baixo.
private struct Back: View {
    var width: CGFloat = 40
    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(CasaraoStyle.wall)
            .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(CasaraoStyle.paper, lineWidth: 2) }
            .overlay { Text("?").font(.system(size: width * 0.55, weight: .heavy, design: .rounded)).foregroundStyle(CasaraoStyle.paper) }
            .frame(width: width, height: width * 1.35)
    }
}

/// Um cômodo como o do mapa.
private struct Room: View {
    let room: Int
    var width: CGFloat = 130
    var height: CGFloat = 92
    var isOpen = false

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(CasaraoStyle.floors[room])
            HStack(spacing: 4) {
                Image(systemName: Clue.room(room).symbol).font(.system(size: 12))
                Text(Clue.room(room).name).font(.system(size: 13, weight: .bold, design: .rounded)).fixedSize()
            }
            .foregroundStyle(Theme.ink)
            .padding(.top, 7)
            Rectangle().strokeBorder(isOpen ? Theme.selection : CasaraoStyle.wall, lineWidth: isOpen ? 3.5 : 2)
        }
        .frame(width: width, height: height)
    }
}

/// O que alguém diz.
private struct Speech: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(CasaraoStyle.paper, in: .rect(cornerRadius: 11))
            .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(CasaraoStyle.wall, lineWidth: 1.2) }
    }
}

private let iris = Clue(rawValue: 3), rope = Clue(rawValue: 7), cellar = Clue.room(1)

// MARK: Páginas

private struct MysteryScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Owl().frame(width: 124, height: 124).at(240, 98)
            Text("?").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(CasaraoStyle.wall).at(168, 58)
            Text("?").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(CasaraoStyle.wall).at(312, 58)
            Guest(suspect: 0).at(44, 104)
            Guest(suspect: 1, mood: .surprised).at(108, 104)
            Guest(suspect: 3, mood: .surprised).at(372, 104)
            Guest(suspect: 4).at(436, 104)
            SceneLabel("quem?", isStrong: true).at(124, 194)
            SceneLabel("com o quê?", isStrong: true).at(240, 194)
            SceneLabel("onde?", isStrong: true).at(352, 194)
        }
    }
}

private struct DealScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            ScenePanel(204, 204, color: CasaraoStyle.panel).at(114, 115)
            ForEach(0..<3, id: \.self) { index in Back(width: 46).at(58 + CGFloat(index) * 56, 84) }
            Text("quem").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(58, 132)
            Text("objeto").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(114, 132)
            Text("onde").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(170, 132)
            SceneLabel("a resposta", color: CasaraoStyle.color(Clue.suspects[0]), isStrong: true).at(114, 180)
            ScenePanel(224, 204, color: CasaraoStyle.panel).at(350, 115)
            ClueCard(clue: Clue(rawValue: 2), width: 96).at(296, 48)
            ClueCard(clue: Clue(rawValue: 8), width: 96).at(404, 48)
            ClueCard(clue: Clue(rawValue: 12), width: 96).at(296, 86)
            ClueCard(clue: Clue(rawValue: 19), width: 96).at(404, 86)
            SceneBadge("xmark", color: CasaraoStyle.color(Clue.suspects[0]), size: 26).at(350, 130)
            SceneLabel("suas cartas: não são elas").at(350, 180)
        }
    }
}

private struct WalkScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Canvas { context, _ in
                for row in 0..<2 {
                    for column in 0..<10 {
                        let tile = CGRect(x: 40 + CGFloat(column) * 32, y: 118 + CGFloat(row) * 32, width: 31, height: 31)
                        context.fill(Path(tile), with: .color(CasaraoStyle.hall))
                        if column + (1 - row) <= 7 { context.fill(Path(tile), with: .color(Theme.selection.opacity(0.35))) }
                    }
                }
            }
            Room(room: 1, isOpen: true).at(174, 72)
            Room(room: 2, width: 100).at(310, 72)
            Rectangle().fill(CasaraoStyle.hall).overlay { Rectangle().strokeBorder(CasaraoStyle.wall, lineWidth: 1) }.frame(width: 28, height: 9).at(184, 118)
            Pawn(suspect: 2, size: 28, isMine: true).at(56, 166)
            SceneArrow(76, 160, to: 180, 94, bend: -16)
            ScenePointer().at(196, 82)
            SceneDie(4, size: 28).at(408, 72)
            SceneDie(3, size: 28).at(440, 72)
            SceneLabel("7 passos").at(424, 106)
            SceneLabel("azul: dá para ir").at(140, 204)
        }
    }
}

private struct AskScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Room(room: 1, width: 210, height: 150).at(126, 128)
            Pawn(suspect: 2, size: 38, isMine: true).at(96, 150)
            Pawn(suspect: 3, size: 38).at(156, 150)
            SceneArrow(262, 178, to: 186, 158, bend: -10, isDashed: true)
            SceneLabel("a Íris vem para cá").at(312, 196)
            Speech(text: "Foi a Íris, com a corda, na adega?").at(240, 28)
            ClueCard(clue: iris, width: 104).at(330, 82)
            ClueCard(clue: rope, width: 104).at(330, 118)
            ClueCard(clue: cellar, width: 104).at(330, 154)
            SceneLabel("quem").at(431, 82)
            SceneLabel("com o quê").at(431, 118)
            SceneLabel("onde").at(431, 154)
        }
    }
}

private struct ShowScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Guest(suspect: 2, isMine: true).at(60, 112)
            Guest(suspect: 0).at(180, 112)
            Guest(suspect: 1).at(300, 112)
            Guest(suspect: 4, mood: .sleepy).at(420, 112)
            Speech(text: "Passo.").at(180, 44)
            Speech(text: "Tenho uma!").at(300, 44)
            SceneArrow(276, 166, to: 76, 166, bend: -14)
            ClueCard(clue: rope, width: 86).at(176, 196)
            SceneLabel("você").at(60, 36)
            SceneLabel("nem responde").at(420, 184)
        }
    }
}

private struct NotesScene: View {
    private let rows: [(Clue, [String])] = [(iris, ["no", "maybe", "none"]), (rope, ["no", "yes", "no"]), (cellar, ["no", "maybe", "none"]), (Clue(rawValue: 8), ["no", "no", "none"])]

    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            ScenePanel(276, 206, color: CasaraoStyle.panel).at(152, 115)
            Text("Caderno").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink).fixedSize().at(62, 38)
            ForEach(0..<3, id: \.self) { index in Pawn(suspect: [0, 1, 4][index], size: 26).at(158 + CGFloat(index) * 46, 38) }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                let y = 78 + CGFloat(index) * 36
                HStack(spacing: 6) {
                    Image(systemName: row.0.symbol).font(.system(size: 13)).foregroundStyle(CasaraoStyle.color(row.0)).frame(width: 20)
                    Text(row.0.name).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.ink).fixedSize()
                    Spacer(minLength: 0)
                }
                .frame(width: 112).at(82, y)
                ForEach(0..<3, id: \.self) { column in NoteLook(kind: row.1[column]).at(158 + CGFloat(column) * 46, y) }
            }
            NoteLook(kind: "yes").at(322, 58)
            NoteLook(kind: "no").at(322, 100)
            NoteLook(kind: "maybe").at(322, 142)
            legend("a carta é dela").at(404, 58)
            legend("ela não tem").at(404, 100)
            legend("talvez tenha").at(404, 142)
            Guest(suspect: 2, isMine: true, scale: 0.6).at(390, 192)
        }
    }

    private func legend(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).fixedSize().frame(width: 130, alignment: .leading)
    }
}

private struct NoteLook: View {
    let kind: String

    var body: some View {
        ZStack {
            switch kind {
            case "yes": Image(systemName: "checkmark").font(.system(size: 18, weight: .heavy)).foregroundStyle(Theme.done)
            case "no": Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.quietInk)
            case "maybe": Circle().fill(CasaraoStyle.color(Clue.suspects[4])).frame(width: 11, height: 11)
            default: Circle().fill(Theme.line).frame(width: 5, height: 5)
            }
        }
        .frame(width: 30, height: 30)
    }
}

private struct ListenScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Guest(suspect: 0).at(52, 78)
            Speech(text: "Íris, corda, adega?").at(160, 62)
            Guest(suspect: 1, mood: .sad).at(290, 78)
            Guest(suspect: 4, mood: .sad).at(360, 78)
            Guest(suspect: 5, mood: .sad).at(430, 78)
            ForEach(0..<3, id: \.self) { index in SceneLabel("passo").at(290 + CGFloat(index) * 70, 24) }
            SceneArrow(360, 126, to: 330, 158, bend: 4)
            Back(width: 38).at(96, 176)
            Back(width: 38).at(142, 176)
            Back(width: 38).at(188, 176)
            Guest(suspect: 2, mood: .surprised, isMine: true, scale: 0.8).at(256, 182)
            Speech(text: "Será que são elas?").at(368, 184)
        }
    }
}

private struct AccuseScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Guest(suspect: 2, isMine: true).at(56, 96)
            Speech(text: "Já sei!").at(56, 30)
            ClueCard(clue: iris, width: 108).at(170, 64)
            ClueCard(clue: rope, width: 108).at(170, 104)
            ClueCard(clue: cellar, width: 108).at(170, 144)
            SceneArrow(232, 96, to: 288, 66, bend: 4)
            SceneArrow(232, 116, to: 288, 152, bend: -4)
            ScenePanel(170, 92, color: CasaraoStyle.panel).at(382, 62)
            ScenePanel(170, 92, color: CasaraoStyle.panel).at(382, 168)
            Owl().frame(width: 66, height: 66).at(338, 62)
            SceneLabel("venceu!", color: Theme.done, isStrong: true).at(416, 62)
            Face(.sad, size: 44, color: Theme.ink).at(336, 166)
            SceneLabel("fora do caso").at(412, 168)
        }
    }
}

private struct TrickScene: View {
    var body: some View {
        TutorialScene(CasaraoStyle.backdrop) {
            Guest(suspect: 2, isMine: true).at(60, 108)
            Speech(text: "Íris, lanterna, adega?").at(132, 36)
            ClueCard(clue: iris, width: 110).at(230, 84)
            ClueCard(clue: Clue(rawValue: 8), width: 110).at(230, 122)
            ClueCard(clue: cellar, width: 110).at(230, 160)
            SceneLabel("será ela?").at(370, 84)
            SceneLabel("é sua: ninguém mostra", color: Theme.done).at(382, 122)
            SceneLabel("será aqui?").at(370, 160)
        }
    }
}
