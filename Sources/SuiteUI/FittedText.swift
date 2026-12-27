import AppKit
import SwiftUI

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

/// O tamanho de uma linha de texto na letra do sistema, para achar lugar para um nome antes de desenhar.
public func textSize(_ string: String, size: CGFloat, weight: NSFont.Weight = .regular, design: NSFontDescriptor.SystemDesign = .default) -> CGSize {
    var font = NSFont.systemFont(ofSize: size, weight: weight)
    if design != .default, let other = font.fontDescriptor.withDesign(design) { font = NSFont(descriptor: other, size: size) ?? font }
    let box = NSAttributedString(string: string, attributes: [.font: font]).size()
    return CGSize(width: box.width.rounded(.up), height: box.height.rounded(.up))
}
