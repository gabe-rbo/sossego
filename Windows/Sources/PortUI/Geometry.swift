import Foundation
import SwiftCrossUI

public struct GeometryProxy: Equatable, Sendable {
    public let size: CGSize
}

public struct GeometryReader<Content: View>: View {
    private let content: (GeometryProxy) -> Content
    public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }

    // Como no SwiftUI, o conteúdo começa no canto de cima.
    public var body: some View {
        SwiftCrossUI.GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width, height: proxy.size.height)
            content(GeometryProxy(size: size)).frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
}
