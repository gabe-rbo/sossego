import SuiteCore
@testable import SuiteUI
import Testing

/// O cursor do teclado dos tabuleiros em grade.
@Suite struct GridCursorTests {
    let size = GridSize(rows: 7, columns: 7)

    @Test func startsWhereTheGameAsks() {
        var cursor = GridCursor(at: GridPoint(3, 3))
        #expect(cursor.cell == GridPoint(3, 3) && !cursor.isVisible)
        // A primeira seta só mostra o cursor.
        cursor.move(.up, in: size)
        #expect(cursor.cell == GridPoint(3, 3) && cursor.isVisible)
        cursor.move(.up, in: size)
        #expect(cursor.cell == GridPoint(2, 3))
    }

    @Test func goesBackToTheStartOnAnotherBoard() {
        var cursor = GridCursor(at: GridPoint(3, 3))
        cursor.touch(GridPoint(6, 4))
        cursor.show()
        cursor.restart(at: GridPoint(0, 2))
        #expect(cursor.cell == GridPoint(0, 2) && cursor.isVisible)
    }

    @Test func staysInsideTheGrid() {
        var cursor = GridCursor(at: GridPoint(0, 0))
        for _ in 0..<3 { cursor.move(.up, in: size) }
        #expect(cursor.cell == GridPoint(0, 0))
        for _ in 0..<20 { cursor.move(.right, in: size) }
        #expect(cursor.cell == GridPoint(0, 6))
        // Tocar fora da grade não muda o cursor de lugar.
        cursor.touch(nil)
        #expect(cursor.cell == GridPoint(0, 6) && !cursor.isVisible)
    }
}
