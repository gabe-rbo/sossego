import Foundation
import PortDraw
@_spi(Backends) import SwiftCrossUI
#if os(macOS)
import AppKit
#elseif os(Windows)
import WindowsFoundation
import WinUI
#endif

/// Uma view que decide quanto espaço oferece ao conteúdo, quanto ocupa e onde o põe.
struct Placed<Child: View>: View {
    var body: TupleView1<Child>
    let measure: (ProposedViewSize, (ProposedViewSize) -> ViewSize) -> ViewSize
    /// A partir do tamanho do conteúdo e do ocupado, o canto de cima do conteúdo.
    let place: (ViewSize, ViewSize) -> CGPoint
    /// Quem tem o maior valor fica na frente dos irmãos.
    let level: Double?
    /// Quem recebe o mouse que cair no conteúdo.
    let box: PointerBox?
    /// Gira só o que se vê, em graus, em volta de um ponto; o lugar ocupado não muda.
    let turn: (degrees: Double, anchor: UnitPoint)?
    /// O SwiftCrossUI corta a fração do tamanho de um texto; com a tela em 125% ou 150%, ele deixaria de caber por um fio.
    var isText = false

    init(
        _ child: Child, measure: @escaping (ProposedViewSize, (ProposedViewSize) -> ViewSize) -> ViewSize = { $1($0) },
        place: @escaping (ViewSize, ViewSize) -> CGPoint = { _, _ in .zero }, level: Double? = nil,
        box: PointerBox? = nil, turn: (degrees: Double, anchor: UnitPoint)? = nil
    ) {
        body = TupleView1(child)
        self.measure = measure
        self.place = place
        self.level = level
        self.box = box
        self.turn = turn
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
        #if os(Windows)
        if isText, let block = node(children).widget.into() as B.Widget as? WinUI.TextBlock {
            block.width += 1
            block.height += 1
        }
        #endif
        backend.setPosition(ofChildAt: 0, in: widget, to: SIMD2(whole(origin.x), whole(origin.y)))
        backend.setSize(of: widget, to: SIMD2(whole(layout.size.width), whole(layout.size.height)))
        #if os(Windows)
        if let box, box.reader == nil, let panel = widget as? WinUI.Panel {
            panel.background = PointerReader.clear
            box.reader = PointerReader(panel)
            box.reader?.handler = box.handler
        }
        #endif
        if let turn { rotate(widget, turn.degrees, around: turn.anchor, size: layout.size) }
        guard let level else { return }
        #if os(macOS)
        (widget as? AppKit.NSView)?.wantsLayer = true
        (widget as? AppKit.NSView)?.layer?.zPosition = level
        #elseif os(Windows)
        if let element = widget as? WinUI.UIElement { WinUI.Canvas.setZIndex(element, Int32(level)) }
        #endif
    }

    private func rotate(_ widget: Any, _ degrees: Double, around anchor: UnitPoint, size: ViewSize) {
        #if os(macOS)
        guard let view = widget as? AppKit.NSView else { return }
        view.wantsLayer = true
        view.layer?.masksToBounds = false
        // O SwiftCrossUI pode ainda não ter dado o tamanho; o ponto sai do que ele decidiu, com o y do AppKit.
        let point = CGPoint(x: size.width * anchor.x, y: size.height * (view.isFlipped ? anchor.y : 1 - anchor.y))
        let angle = (view.isFlipped ? degrees : -degrees) * .pi / 180
        view.layer?.setAffineTransform(
            CGAffineTransform(translationX: point.x, y: point.y).rotated(by: angle).translatedBy(x: -point.x, y: -point.y))
        #elseif os(Windows)
        guard let element = widget as? WinUI.UIElement else { return }
        let transform = CompositeTransform()
        transform.rotation = degrees
        element.renderTransformOrigin = Point(x: Float(anchor.x), y: Float(anchor.y))
        element.renderTransform = transform
        #endif
    }

    private func node(_ children: any ViewGraphNodeChildren) -> AnyViewGraphNode<Child> {
        (children as! TupleViewChildren1<Child>).child0
    }
}

extension View {
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View {
        Placed(self, place: { _, _ in CGPoint(x: x, y: y) })
    }

    public func offset(_ size: CGSize) -> some View { offset(x: size.width, y: size.height) }

    public func zIndex(_ level: Double) -> some View { Placed(self, level: level) }

    /// Como no SwiftUI, ocupa todo o espaço oferecido, com o centro do conteúdo em `point`.
    public func position(_ point: CGPoint) -> some View {
        Placed(self, measure: { proposal, child in
            let size = child(proposal)
            return ViewSize(proposal.width ?? size.width, proposal.height ?? size.height)
        }, place: { child, _ in CGPoint(x: point.x - child.width / 2, y: point.y - child.height / 2) })
    }

    public func position(x: CGFloat, y: CGFloat) -> some View { position(CGPoint(x: x, y: y)) }
}

extension View {
    public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View {
        Placed(self, turn: (angle.degrees, anchor))
    }

    /// Oferece ao conteúdo o espaço já aumentado e mantém o lugar que ele ocupava. Serve a desenhos e formas, que
    /// enchem o que recebem; um texto não muda de tamanho.
    public func scaleEffect(_ scale: CGFloat, anchor: UnitPoint = .center) -> some View {
        scaleEffect(x: scale, y: scale, anchor: anchor)
    }

    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View {
        Placed(self, measure: { proposal, child in
            let natural = child(proposal)
            guard x != 1 || y != 1 else { return natural }
            _ = child(ProposedViewSize(natural.width * abs(x), natural.height * abs(y)))
            return natural
        }, place: { child, frame in
            CGPoint(x: (frame.width - child.width) * anchor.x, y: (frame.height - child.height) * anchor.y)
        })
    }
}
