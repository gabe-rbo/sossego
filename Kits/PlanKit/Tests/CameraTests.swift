import Foundation
import Testing
@testable import PlanKit

private let window = CGSize(width: 800, height: 500)

@Test func zoomKeepsThePlaceUnderThePointer() {
    var camera = Camera(columns: 48, rows: 32, cell: 30, window)
    let point = CGPoint(x: 420, y: 260), cell = camera.cell(at: point)
    camera.zoom(by: 1.7, around: point, window)
    #expect(camera.cell(at: point) == cell)
}

@Test func cellsAndRectanglesAgree() {
    var camera = Camera(columns: 48, rows: 32, cell: 30, window)
    camera.pan(CGSize(width: 77, height: -31), window)
    for cell in stride(from: 0, to: 48 * 32, by: 7) { #expect(camera.cell(at: camera.center(cell)) == cell) }
    #expect(camera.cell(at: CGPoint(x: -4000, y: 0)) == nil)
}

@Test func thePlanNeverLeavesTheWindow() {
    var camera = Camera(columns: 48, rows: 32, cell: 30, window)
    camera.pan(CGSize(width: 1e5, height: 1e5), window)
    #expect(camera.x == 0 && camera.y == 0)
    camera.pan(CGSize(width: -1e5, height: -1e5), window)
    #expect(abs(camera.x + window.width / camera.cell - 48) < 1e-9)
    camera.showAll(window)
    #expect(camera.showsAll(window) && camera.columns(window) == 0..<48 && camera.rows(window) == 0..<32)
}

@Test func revealBringsTheCellIn() {
    var camera = Camera(columns: 48, rows: 32, cell: 40, window)
    for cell in [0, 47, 31 * 48, 32 * 48 - 1, 700] {
        camera.reveal(cell, window)
        #expect(CGRect(origin: .zero, size: window).insetBy(dx: -1, dy: -1).contains(camera.rect(cell)))
    }
}
