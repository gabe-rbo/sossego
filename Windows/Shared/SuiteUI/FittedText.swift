// `textSize`, que no Mac fica neste arquivo, aqui vem do `PortUI`.
import PortUI

extension GraphicsContext {
    /// O texto inteiro ou, se não couber em `width`, o começo dele com reticências. Para nomes de pessoas em um `Canvas`,
    /// que não corta texto sozinho.
    public func fitted(_ string: String, font: Font, width: CGFloat) -> String {
        func fits(_ text: String) -> Bool {
            resolve(Text(text).font(font)).measure(in: CGSize(width: CGFloat.infinity, height: .infinity)).width <= width
        }
        guard !fits(string) else { return string }
        var short = string
        while !short.isEmpty {
            short.removeLast()
            let text = short.trimmingCharacters(in: .whitespaces) + "…"
            if fits(text) { return text }
        }
        return "…"
    }
}
