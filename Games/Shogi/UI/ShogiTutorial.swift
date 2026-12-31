import ShogiRules
import SuiteUI
import SwiftUI

extension ShogiModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "O xadrez do Japão",
                "Prenda o rei adversário: quando ele não tiver mais como escapar, você vence. A ponta da peça mostra de quem ela é. As suas apontam para cima.") { KingScene() },
            TutorialPage(
                "Os que andam pouco",
                "O rei anda uma casa para qualquer lado. O ouro não volta na diagonal. A prata não anda para os lados nem reto para trás. O peão só vai uma casa à frente.") { ShortScene() },
            TutorialPage(
                "Os que vão longe",
                "A torre corre em linha reta e o bispo, na diagonal. A lança só corre para a frente. O cavalo pula duas casas à frente e uma para o lado.") { LongScene() },
            TutorialPage(
                "Clique e veja",
                "Não precisa decorar nada. Clique em uma peça e o tabuleiro marca aonde ela pode ir. Vale também para as peças do adversário.") { ClickScene() },
            TutorialPage(
                "Quem você captura muda de lado",
                "Esta é a graça do shogi. A peça capturada vai para a sua mão e, em outra vez, você pode pôr essa peça em quase qualquer casa vazia.") { CaptureScene() },
            TutorialPage(
                "Chegue ao fundo e promova",
                "As três linhas do outro lado são a zona de promoção. Uma peça que anda ali pode virar e ficar mais forte. As promovidas têm letra vermelha.") { PromoteScene() },
            TutorialPage(
                "Cuidado com os peões da mão",
                "Você não pode ter dois peões comuns seus na mesma coluna, nem dar o mate pondo um peão. As casas proibidas não ficam marcadas.") { PawnScene() },
            TutorialPage(
                "Um bom começo",
                "Leve o rei para um canto e cerque-o com o ouro e a prata. Depois ataque com a torre. Com letras ou ideogramas: escolha em Aparência.") { CastleScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um pedaço de tabuleiro. As casas marcadas são aonde uma peça pode ir.
private struct Grid: View {
    let columns: Int, rows: Int
    var cell: CGFloat = 44
    var pieces: [(Int, Int, ShogiPiece)] = []
    var marks: [(Int, Int)] = []
    /// Quantas linhas do alto são a zona de promoção.
    var zone = 0

    var body: some View {
        Canvas { [columns, rows, cell, pieces, marks, zone] context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ShogiStyle.board))
            if zone > 0 {
                context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: cell * CGFloat(zone))), with: .color(Theme.done.opacity(0.35)))
            }
            var lines = Path()
            for column in 0...columns {
                lines.move(to: CGPoint(x: 1 + CGFloat(column) * cell, y: 1))
                lines.addLine(to: CGPoint(x: 1 + CGFloat(column) * cell, y: size.height - 1))
            }
            for row in 0...rows {
                lines.move(to: CGPoint(x: 1, y: 1 + CGFloat(row) * cell))
                lines.addLine(to: CGPoint(x: size.width - 1, y: 1 + CGFloat(row) * cell))
            }
            context.stroke(lines, with: .color(ShogiStyle.line), lineWidth: 1.5)
            for (column, row) in marks {
                let radius = cell * 0.17, x = 1 + (CGFloat(column) + 0.5) * cell, y = 1 + (CGFloat(row) + 0.5) * cell
                context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(ShogiStyle.marker.opacity(0.75)))
            }
            for (column, row, piece) in pieces {
                let box = CGRect(x: 1 + CGFloat(column) * cell, y: 1 + CGFloat(row) * cell, width: cell, height: cell).insetBy(dx: 1.5, dy: 1.5)
                ShogiStyle.draw(piece, .both, pointsUp: piece.color == .black, in: box, &context)
            }
        }
        .frame(width: CGFloat(columns) * cell + 2, height: CGFloat(rows) * cell + 2)
    }
}

private struct Koma: View {
    let kind: ShogiKind
    var color = ShogiColor.black
    var size: CGFloat = 50
    var smallest: CGFloat = 12
    init(_ kind: ShogiKind, _ color: ShogiColor = .black, _ size: CGFloat = 50, smallest: CGFloat = 12) {
        (self.kind, self.color, self.size, self.smallest) = (kind, color, size, smallest)
    }

    var body: some View {
        ShogiPieceView(piece: ShogiPiece(kind, color), face: .both, pointsUp: color == .black, smallest: smallest).frame(width: size, height: size)
    }
}

// MARK: Páginas

private struct KingScene: View {
    var body: some View {
        TutorialScene {
            Grid(columns: 4, rows: 4, cell: 48, pieces: [
                (1, 0, ShogiPiece(.king, .white)), (1, 1, ShogiPiece(.gold, .black)), (1, 2, ShogiPiece(.pawn, .black)),
            ]).at(122, 115)
            SceneLabel("xeque-mate!", color: Theme.error, isStrong: true).at(304, 48)
            SceneArrow(256, 48, to: 106, 40, bend: 4, color: Theme.error)
            Koma(.gold, .black, 56).at(278, 124)
            SceneLabel("sua").at(278, 172)
            Koma(.gold, .white, 56).at(388, 124)
            SceneLabel("do adversário").at(388, 172)
        }
    }
}

private struct ShortScene: View {
    private let items: [(ShogiKind, String, [(Int, Int)])] = [
        (.king, "rei", [(0, 0), (1, 0), (2, 0), (0, 1), (2, 1), (0, 2), (1, 2), (2, 2)]),
        (.gold, "ouro", [(0, 0), (1, 0), (2, 0), (0, 1), (2, 1), (1, 2)]),
        (.silver, "prata", [(0, 0), (1, 0), (2, 0), (0, 2), (2, 2)]),
        (.pawn, "peão", [(1, 0)]),
    ]

    var body: some View {
        TutorialScene {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let x = 66 + CGFloat(index) * 116
                Grid(columns: 3, rows: 3, cell: 37, pieces: [(1, 1, ShogiPiece(item.0, .black))], marks: item.2).at(x, 98)
                SceneLabel(item.1).at(x, 182)
            }
        }
    }
}

private struct LongScene: View {
    private let items: [(ShogiKind, String, Int, [(Int, Int)])] = [
        (.rook, "torre", 2, [(2, 0), (2, 1), (2, 3), (2, 4), (0, 2), (1, 2), (3, 2), (4, 2)]),
        (.bishop, "bispo", 2, [(0, 0), (1, 1), (3, 3), (4, 4), (4, 0), (3, 1), (1, 3), (0, 4)]),
        (.lance, "lança", 4, [(2, 0), (2, 1), (2, 2), (2, 3)]),
        (.knight, "cavalo", 4, [(1, 2), (3, 2)]),
    ]

    var body: some View {
        TutorialScene {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let x = 64 + CGFloat(index) * 117.5
                Grid(columns: 5, rows: 5, cell: 22, pieces: [], marks: item.3).at(x, 92)
                Koma(item.0, .black, 36, smallest: 10.5).at(x, 92 + CGFloat(item.2 - 2) * 22)
                SceneLabel(item.1).at(x, 176)
            }
        }
    }
}

private struct ClickScene: View {
    var body: some View {
        TutorialScene {
            Grid(columns: 7, rows: 4, cell: 48, pieces: [(3, 2, ShogiPiece(.silver, .black)), (1, 0, ShogiPiece(.pawn, .white)), (5, 3, ShogiPiece(.pawn, .black))],
                 marks: [(2, 1), (3, 1), (4, 1), (2, 3), (4, 3)]).at(190, 115)
            ScenePointer().at(204, 150)
            SceneLabel("pode ir").at(418, 91)
            SceneArrow(382, 91, to: 252, 91)
        }
    }
}

private struct CaptureScene: View {
    var body: some View {
        TutorialScene {
            Grid(columns: 2, rows: 3, cell: 46, pieces: [(0, 2, ShogiPiece(.rook, .black)), (0, 0, ShogiPiece(.silver, .white))]).at(66, 100)
            SceneArrow(43, 118, to: 43, 84)
            SceneStep(1).at(24, 200)
            SceneLabel("capture").at(76, 200)
            SceneArrow(126, 100, to: 166, 100)
            ScenePanel(96, 76, color: ShogiStyle.tray).at(224, 100)
            Koma(.silver).at(224, 100)
            SceneStep(2).at(178, 200)
            SceneLabel("na sua mão").at(240, 200)
            SceneArrow(284, 100, to: 324, 100)
            Grid(columns: 3, rows: 3, cell: 40, pieces: [(1, 0, ShogiPiece(.king, .white)), (1, 1, ShogiPiece(.silver, .black)), (1, 2, ShogiPiece(.pawn, .black))]).at(398, 100)
            SceneStep(3).at(342, 200)
            SceneLabel("volta sua!", color: Theme.done).at(404, 200)
        }
    }
}

private struct PromoteScene: View {
    var body: some View {
        TutorialScene {
            Grid(columns: 4, rows: 5, cell: 40, pieces: [(1, 3, ShogiPiece(.pawn, .black)), (3, 0, ShogiPiece(.gold, .white))], marks: [(1, 2)], zone: 3).at(108, 115)
            SceneLabel("zona de promoção", color: Theme.done).at(292, 48)
            SceneArrow(228, 48, to: 194, 48, color: Theme.done)
            Koma(.pawn, .black, 58).at(264, 132)
            SceneArrow(302, 132, to: 346, 132)
            Koma(.tokin, .black, 58).at(384, 132)
            SceneLabel("peão").at(264, 184)
            SceneLabel("anda como ouro").at(384, 184)
        }
    }
}

private struct PawnScene: View {
    var body: some View {
        TutorialScene {
            Grid(columns: 5, rows: 4, cell: 48, pieces: [(1, 3, ShogiPiece(.pawn, .black)), (3, 0, ShogiPiece(.pawn, .white))], marks: [0, 2, 3, 4].flatMap { column in (1...3).map { (column, $0) } }).at(146, 115)
            Image(systemName: "xmark").font(.system(size: 26, weight: .heavy)).foregroundStyle(Theme.error).at(98, 91)
            Image(systemName: "xmark").font(.system(size: 26, weight: .heavy)).foregroundStyle(Theme.error).at(98, 139)
            ScenePanel(92, 72, color: ShogiStyle.tray).at(384, 84)
            Koma(.pawn).at(384, 84)
            SceneLabel("peão na mão").at(384, 142)
            SceneLabel("nesta coluna já tem", color: Theme.error).at(388, 186)
            SceneBadge("xmark", color: Theme.error, size: 22).at(304, 186)
        }
    }
}

private struct CastleScene: View {
    var body: some View {
        TutorialScene {
            Grid(columns: 4, rows: 4, cell: 50, pieces: [
                (0, 1, ShogiPiece(.pawn, .black)), (1, 1, ShogiPiece(.pawn, .black)), (2, 1, ShogiPiece(.pawn, .black)),
                (1, 2, ShogiPiece(.silver, .black)), (2, 2, ShogiPiece(.gold, .black)), (0, 3, ShogiPiece(.lance, .black)), (1, 3, ShogiPiece(.king, .black)), (2, 3, ShogiPiece(.gold, .black)),
            ]).at(120, 115)
            Koma(.king, .black, 92).at(340, 120)
            SceneLabel("Aqui estou seguro!").at(340, 192)
        }
    }
}
