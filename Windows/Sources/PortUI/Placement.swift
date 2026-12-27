import Foundation
import PortDraw
@_spi(Backends) import SwiftCrossUI

/// Uma view que decide quanto espaço oferece ao conteúdo, quanto ocupa e onde o põe.
struct Placed<Child: View>: View {
    var body: TupleView1<Child>
    let measure: (ProposedViewSize, (ProposedViewSize) -> ViewSize) -> ViewSize
    /// A partir do tamanho do conteúdo e do ocupado, o canto de cima do conteúdo.
    let place: (ViewSize, ViewSize) -> CGPoint

    init(
        _ child: Child, measure: @escaping (ProposedViewSize, (ProposedViewSize) -> ViewSize) -> ViewSize = { $1($0) },
        place: @escaping (ViewSize, ViewSize) -> CGPoint
    ) {
        body = TupleView1(child)
        self.measure = measure
        self.place = place
    }

    func layoutableChildren<B: BaseAppBackend>(backend: B, children: any ViewGraphNodeChildren) -> [LayoutSystem.LayoutableChild] { [] }

    func asWidget<B: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: B) -> B.Widget {
        let container = backend.createContainer()
        backend.insert(node(children).widget.into(), into: container, at: 0)
        return container
    }

    func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        var result: ViewLayoutResult?
        let size = measure(proposedSize) { proposal in
            let layout = node(children).computeLayout(with: body.view0, proposedSize: proposal, environment: environment)
            result = layout
            return layout.size
        }
        return ViewLayoutResult(size: size, childResults: result.map { [$0] } ?? [])
    }

    func commit<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: B
    ) {
        let origin = place(node(children).commit().size, layout.size)
        backend.setPosition(ofChildAt: 0, in: widget, to: SIMD2(Int(origin.x.rounded()), Int(origin.y.rounded())))
        backend.setSize(of: widget, to: SIMD2(Int(layout.size.width.rounded()), Int(layout.size.height.rounded())))
    }

    private func node(_ children: any ViewGraphNodeChildren) -> AnyViewGraphNode<Child> {
        (children as! TupleViewChildren1<Child>).child0
    }
}

extension View {
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View {
        Placed(self) { _, _ in CGPoint(x: x, y: y) }
    }

    public func offset(_ size: CGSize) -> some View { offset(x: size.width, y: size.height) }

    /// Como no SwiftUI, ocupa todo o espaço oferecido, com o centro do conteúdo em `point`.
    public func position(_ point: CGPoint) -> some View {
        Placed(self, measure: { proposal, child in
            let size = child(proposal)
            return ViewSize(proposal.width ?? size.width, proposal.height ?? size.height)
        }, place: { child, _ in CGPoint(x: point.x - child.width / 2, y: point.y - child.height / 2) })
    }

    public func position(x: CGFloat, y: CGFloat) -> some View { position(CGPoint(x: x, y: y)) }
}
