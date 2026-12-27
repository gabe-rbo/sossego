import Foundation
import PortDraw
import SwiftCrossUI

// MARK: Vidro

/// No Windows, o vidro dos controles do Mac vira um fundo opaco com uma borda fina.
public struct Glass: Sendable {
    var fill: Color?
    public static let regular = Glass()
    public static let clear = Glass()
    public func tint(_ color: Color?) -> Glass { Glass(fill: color) }
    public func interactive(_ isInteractive: Bool = true) -> Glass { self }
}

extension View {
    public func glassEffect<S: InsettableShape>(_ glass: Glass = .regular, in shape: S) -> some View {
        background {
            shape.fill(glass.fill ?? .adaptive(light: Color(white: 0.99), dark: Color(white: 0.2)))
            shape.strokeBorder(.adaptive(light: Color(white: 0, opacity: 0.12), dark: Color(white: 1, opacity: 0.14)))
        }
    }

    public func glassEffect(_ glass: Glass = .regular) -> some View { glassEffect(glass, in: Capsule()) }
}

extension Shape where Self == Capsule { public static var capsule: Capsule { Capsule() } }
extension Shape where Self == Circle { public static var circle: Circle { Circle() } }
extension Shape where Self == Rectangle { public static var rect: Rectangle { Rectangle() } }
extension Shape where Self == RoundedRectangle {
    public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius)
    }
}

// MARK: Fundos e sobreposições

extension View {
    public func background<S: Shape>(_ color: Color, in shape: S) -> some View { background { shape.fill(color) } }
    @_disfavoredOverload
    public func overlay<V: View>(_ view: V, alignment: Alignment = .center) -> some View { overlay(alignment: alignment) { view } }

    /// Só os cantos arredondados são recortados.
    public func clipShape<S: Shape>(_ shape: S) -> some View {
        cornerRadius(Int((shape as? RoundedRectangle)?.cornerRadius ?? 0))
    }
    public func clipped() -> some View { cornerRadius(0) }

    /// A área que recebe o clique já é a da view inteira.
    public func contentShape<S: Shape>(_ shape: S) -> some View { self }
    /// Só no Mac: as sombras que importam em uma partida são desenhadas no `Canvas`.
    public func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
}
