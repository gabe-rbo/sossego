import BatalhaNavalRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Os navios de um lado, uma linha por tamanho, riscando os afundados.
struct BatalhaNavalFleetList: View {
    let title: String
    let lengths: [Int]
    /// Os tamanhos ainda flutuando.
    let afloat: [Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.quietInk)
            ForEach(Set(lengths).sorted(by: >), id: \.self) { length in
                let total = lengths.count { $0 == length }
                let left = afloat.count { $0 == length }
                HStack(spacing: 4) {
                    ForEach(0..<total, id: \.self) { ship(length, sunk: $0 >= left) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(length, total: total, left: left))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func ship(_ length: Int, sunk: Bool) -> some View {
        Canvas { context, size in
            let part = size.width / CGFloat(length)
            for index in 0..<length {
                let box = CGRect(x: CGFloat(index) * part, y: 1, width: part, height: size.height - 2)
                    .insetBy(dx: 0.75, dy: 0)
                context.fill(Path(roundedRect: box, cornerRadius: 2),
                             with: .color(sunk ? BatalhaNavalStyle.hit.opacity(0.4) : BatalhaNavalStyle.hull))
            }
            if sunk {
                var strike = Path()
                strike.move(to: CGPoint(x: 0, y: size.height / 2))
                strike.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(strike, with: .color(Theme.ink), lineWidth: 1.5)
            }
        }
        .frame(width: CGFloat(length) * 8, height: 10)
    }

    private func label(_ length: Int, total: Int, left: Int) -> String {
        let name = Ship(bow: GridPoint(0, 0), length: length, isHorizontal: true).name.lowercased()
        let size = length == 1 ? "1 casa" : "\(length) casas"
        return "\(name), \(size): \(left) de \(total) flutuando"
    }
}
