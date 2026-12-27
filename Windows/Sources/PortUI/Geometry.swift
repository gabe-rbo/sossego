import Foundation
@_spi(Backends) import SwiftCrossUI

/// O ponto inteiro mais próximo. Enquanto a janela não tem tamanho, uma conta pode dar infinito ou nem ser um número;
/// como no SwiftUI, isso não derruba o app.
func whole(_ length: Double) -> Int { length.isFinite ? Int(max(-1e6, min(1e6, length)).rounded()) : 0 }

public struct GeometryProxy: Equatable, Sendable {
    public let size: CGSize
}

/// O do SwiftCrossUI monta o conteúdo a cada medida que experimenta, e um `ForEach` lá dentro fica com a primeira. Este
/// ocupa sempre o espaço oferecido, então só monta o conteúdo no fim, uma vez, com a medida que vale.
public struct GeometryReader<Content: View>: View {
    private let content: (GeometryProxy) -> Content
    public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }

    public let body = SwiftCrossUI.EmptyView()

    public func children<B: BaseAppBackend>(
        backend: B, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren { MeasuredChildren<Content>() }

    public func layoutableChildren<B: BaseAppBackend>(
        backend: B, children: any ViewGraphNodeChildren
    ) -> [LayoutSystem.LayoutableChild] { [] }

    public func asWidget<B: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: B) -> B.Widget {
        backend.createContainer()
    }

    public func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        // Uma pilha pergunta quanto ele mede sem espaço nenhum. Zero não quer dizer que ele não está lá.
        ViewLayoutResult(
            size: ViewSize(proposedSize.width ?? 10, proposedSize.height ?? 10), childResults: [],
            participateInStackLayoutsWhenEmpty: true)
    }

    public func commit<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: B
    ) {
        let children = children as! MeasuredChildren<Content>
        let view = Measured(size: CGSize(width: layout.size.width, height: layout.size.height), content: content)
        let environment = environment.with(\.layoutAlignment, .leading)
        if children.node == nil {
            let node = AnyViewGraphNode(for: view, backend: backend, environment: environment)
            children.node = node
            backend.insert(node.widget.into(), into: widget, at: 0)
            backend.setPosition(ofChildAt: 0, in: widget, to: .zero)
        }
        _ = children.node?.computeLayout(with: view, proposedSize: ProposedViewSize(layout.size), environment: environment)
        _ = children.node?.commit()
        backend.setSize(of: widget, to: SIMD2(whole(layout.size.width), whole(layout.size.height)))
    }
}

/// À parte, para o que o conteúdo lê ser acompanhado e ele se refazer sozinho.
private struct Measured<Content: View>: View {
    let size: CGSize
    let content: (GeometryProxy) -> Content

    // Como no SwiftUI, o conteúdo começa no canto de cima.
    var body: some View {
        content(GeometryProxy(size: size)).frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

private final class MeasuredChildren<Content: View>: ViewGraphNodeChildren {
    var node: AnyViewGraphNode<Measured<Content>>?
    var widgets: [AnyWidget] { node.map { [$0.widget] } ?? [] }
    var erasedNodes: [ErasedViewGraphNode] { node.map { [ErasedViewGraphNode(wrapping: $0)] } ?? [] }
}
