import ArcadeKit
import Foundation
import SuiteCore
import Testing

@Suite struct ScoreRecordsTests {
    let store = SaveStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    @Test func keepsOnlyTheBestOfEachMode() {
        let records = ScoreRecords(game: "teste", store: store)
        #expect(records.best("normal") == 0)
        records.submit(10, mode: "normal")
        records.submit(4, mode: "normal")
        records.submit(7, mode: "rápido")
        #expect(records.best("normal") == 10 && records.best("rápido") == 7)
        #expect(store.savedGames().isEmpty, "recorde não é partida em andamento")
    }
}
