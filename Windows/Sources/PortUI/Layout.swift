import Foundation
@_spi(Backends) import SwiftCrossUI

// O SwiftCrossUI não deixa um jogo escrever a própria arrumação. Aqui há o mesmo contrato do SwiftUI, sem memória entre
// as contas, que nenhum jogo usa.

/// Uma arrumação própria: diz o tamanho do conjunto e onde fica cada parte.
@MainActor public protocol Layout {
    typealias Subviews = [LayoutSubview]
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
}

extension Layout {
    public func callAsFunction<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        Arranged(layout: self, pieces: Piece.list(content()))
    }
}

/// Uma das partes, que se mede e depois se põe no lugar.
@MainActor public struct LayoutSubview {
    let measure: @MainActor (ProposedViewSize) -> CGSize
    let put: @MainActor (CGPoint, ProposedViewSize) -> Void

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { measure(proposal) }
    /// `point` é o canto de cima, à esquerda.
    public func place(at point: CGPoint, proposal: ProposedViewSize) { put(point, proposal) }
}

extension ProposedViewSize {
    public init(_ size: CGSize) { self.init(Double(size.width), Double(size.height)) }
}

private struct Arranged<L: Layout>: View {
    let layout: L
    let pieces: [Piece]

    final class Nodes: ViewGraphNodeChildren {
        var nodes: [AnyHashable: AnyViewGraphNode<AnyView>] = [:]
        /// As que estão na tela, na ordem.
        var shown: [AnyHashable] = []
        /// Onde cada uma ficou na última conta.
        var origins: [AnyHashable: CGPoint] = [:]
        var widgets: [AnyWidget] { shown.compactMap { nodes[$0]?.widget } }
        var erasedNodes: [ErasedViewGraphNode] { shown.compactMap { nodes[$0].map(ErasedViewGraphNode.init(wrapping:)) } }
    }

    let body = SwiftCrossUI.EmptyView()

    func children<B: BaseAppBackend>(
        backend: B, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren { Nodes() }

    func layoutableChildren<B: BaseAppBackend>(
        backend: B, children: any ViewGraphNodeChildren
    ) -> [LayoutSystem.LayoutableChild] { [] }

    func asWidget<B: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: B) -> B.Widget { backend.createContainer() }

    private static func erase<V: View>(_ view: V) -> AnyView { AnyView(view) }

    func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        let nodes = children as! Nodes
        var last: [AnyHashable: ViewLayoutResult] = [:]
        var origins: [AnyHashable: CGPoint] = [:]
        // As medidas são sondagens, que cada parte guarda e não refaz; só a de quem é posto no lugar vale.
        let probing = environment.with(\.allowLayoutCaching, true)
        let parts = pieces.map { piece in
            let view = Self.erase(piece.view)
            let node = nodes.nodes[piece.key] ?? AnyViewGraphNode(for: view, backend: backend, environment: environment)
            nodes.nodes[piece.key] = node
            @MainActor func compute(_ proposal: ProposedViewSize, _ environment: EnvironmentValues) -> CGSize {
                let result = node.computeLayout(with: view, proposedSize: proposal, environment: environment)
                last[piece.key] = result
                return CGSize(width: result.size.width, height: result.size.height)
            }
            return LayoutSubview(measure: { compute($0, probing) }) { point, proposal in
                _ = compute(proposal, environment)
                origins[piece.key] = point
            }
        }
        var cache: () = ()
        let size = layout.sizeThatFits(proposal: proposedSize, subviews: parts, cache: &cache)
        if !environment.allowLayoutCaching {
            layout.placeSubviews(in: CGRect(origin: .zero, size: size), proposal: proposedSize, subviews: parts, cache: &cache)
            nodes.origins = origins
        }
        return ViewLayoutResult(
            size: ViewSize(Double(size.width), Double(size.height)), childResults: pieces.compactMap { last[$0.key] })
    }

    func commit<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: B
    ) {
        let nodes = children as! Nodes
        let keys = pieces.map(\.key)
        if keys != nodes.shown {
            backend.removeAllChildren(of: widget)
            for (index, key) in keys.enumerated() { backend.insert(nodes.nodes[key]!.widget.into(), into: widget, at: index) }
            nodes.shown = keys
            let kept = Set(keys)
            nodes.nodes = nodes.nodes.filter { kept.contains($0.key) }
        }
        for (index, key) in keys.enumerated() {
            _ = nodes.nodes[key]?.commit()
            let origin = nodes.origins[key] ?? .zero
            backend.setPosition(ofChildAt: index, in: widget, to: SIMD2(whole(origin.x), whole(origin.y)))
        }
        backend.setSize(of: widget, to: SIMD2(whole(layout.size.width), whole(layout.size.height)))
    }
}
