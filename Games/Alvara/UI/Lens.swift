import AlvaraRules
import PlanKit
import SuiteUI
import SwiftUI

/// Um mapa sobre a cidade: mostra uma coisa só, em claro e escuro e com número.
enum Lens: Int, CaseIterable, Equatable {
    case none, power, water, value, smoke, traffic, school, clinic

    var name: String { ["Cidade", "Luz", "Água", "Valor", "Fumaça", "Trânsito", "Escola", "Posto"][rawValue] }
    var symbol: String {
        ["map", "bolt.fill", "drop.fill", "star.fill", "smoke.fill", "car.fill", "book.closed.fill", "cross.fill"][rawValue]
    }
    var note: String {
        [
            "", "Quem recebe luz. Um × marca quem está sem.", "Quem recebe água. Um × marca quem está sem.",
            "Quanto vale cada terreno, de 0 a 100.", "Quanta fumaça chega a cada casa.",
            "Quanto cada rua está cheia, em porcentagem do que aguenta.", "Onde a escola atende.", "Onde o posto de saúde atende.",
        ][rawValue]
    }

    /// O mapa que ajuda a escolher o lugar de uma obra.
    static func helping(_ block: Block) -> Lens? {
        switch block {
        case .school: .school
        case .clinic: .clinic
        default: nil
        }
    }
}

struct LensView: View, Equatable {
    let lens: Lens
    let camera: Camera
    let blocks: [Block]
    let values: [Int]

    /// De 0 a 100; -1 não aparece.
    init(lens: Lens, state: AlvaraState, camera: Camera) {
        (self.lens, self.camera) = (lens, camera)
        let survey = state.survey
        blocks = lens == .none ? [] : state.blocks
        func flags(_ values: [Bool]) -> [Int] {
            state.blocks.indices.map { state.blocks[$0].isZone || state.blocks[$0].isService ? (values[$0] ? 100 : 0) : -1 }
        }
        values = switch lens {
        case .none: []
        case .power: flags(survey.hasPower)
        case .water: flags(survey.hasWater)
        case .value: state.blocks.indices.map { state.blocks[$0].isRoad || state.ground[$0] == .water ? -1 : survey.value[$0] }
        case .smoke: survey.pollution.map { $0 == 0 ? -1 : $0 }
        case .traffic: state.blocks.indices.map { state.blocks[$0].isRoad ? survey.traffic[$0] : -1 }
        case .school: survey.hasSchool.map { $0 ? 100 : -1 }
        case .clinic: survey.hasClinic.map { $0 ? 100 : -1 }
        }
    }

    var body: some View {
        if lens != .none {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.backdrop.opacity(0.55)))
                let showsNumbers = [.value, .smoke, .traffic].contains(lens) && camera.cell >= 24
                let isFlag = lens == .power || lens == .water
                for row in camera.rows(size) {
                    for column in camera.columns(size) {
                        let cell = row * Land.width + column, value = values[cell]
                        guard value >= 0 else { continue }
                        let rect = camera.rect(cell).insetBy(dx: 0.5, dy: 0.5)
                        context.fill(Path(rect), with: .color(Self.shade(value, lens)))
                        if isFlag, value == 0 {
                            var cross = Path()
                            let box = rect.insetBy(dx: rect.width * 0.28, dy: rect.width * 0.28)
                            cross.move(to: box.origin)
                            cross.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                            cross.move(to: CGPoint(x: box.maxX, y: box.minY))
                            cross.addLine(to: CGPoint(x: box.minX, y: box.maxY))
                            context.stroke(cross, with: .color(.white), lineWidth: max(1.5, rect.width * 0.1))
                        } else if showsNumbers {
                            context.draw(
                                Text("\(value)").font(.system(size: camera.cell * 0.36, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(value >= 45 ? .white : .black.opacity(0.75)),
                                at: CGPoint(x: rect.midX, y: rect.midY))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// Mais escuro quer dizer mais; a cor muda só o assunto.
    private static func shade(_ value: Int, _ lens: Lens) -> Color {
        let part = Double(min(100, value)) / 100
        switch lens {
        case .power, .water: return value > 0 ? Palette.hex(0x2F6FBF).opacity(0.75) : Palette.hex(0xB23A2E).opacity(0.9)
        case .smoke, .traffic: return Color(hue: 0.06 - 0.04 * part, saturation: 0.25 + 0.6 * part, brightness: 0.98 - 0.45 * part).opacity(0.88)
        default: return Color(hue: 0.47, saturation: 0.15 + 0.6 * part, brightness: 0.98 - 0.55 * part).opacity(0.85)
        }
    }
}
