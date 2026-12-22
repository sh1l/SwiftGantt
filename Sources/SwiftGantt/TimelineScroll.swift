import SwiftUI

// UIKit owns pan, bounce and deceleration. The hosting view stays viewport-sized
// so a multi-year plan only draws the visible portion of its calendar.
struct TimelineScroll<Chart: View>: UIViewControllerRepresentable {
  @Binding var offset: CGPoint
  let topInset: CGFloat
  let zoom: CGFloat
  let extent: CGSize
  let resizing: (CGPoint) -> Bool
  let begin: (CGPoint, Bool) -> Bool
  let change: (CGFloat, CGFloat) -> Void
  let finish: (CGPoint?, Bool) -> Void
  let scroll: () -> Void
  let magnify: (CGFloat?, UnitPoint) -> Void
  let visibleFrame: CGRect
  let chart: Chart

  func makeUIViewController(context: Context) -> Controller { Controller(self) }
  func updateUIViewController(_ controller: Controller, context: Context) { controller.apply(self) }

  final class Controller: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    private let scroller = UIScrollView()
    private let host: UIHostingController<Chart>
    private var model: TimelineScroll
    private var updating = false
    private var start = CGPoint.zero
    private var editingTask = false
    private var anchor = UnitPoint.center
    private lazy var pinch = UIPinchGestureRecognizer(
      target: self, action: #selector(zoomChart(_:)))
    private lazy var resize = UIPanGestureRecognizer(target: self, action: #selector(edit(_:)))
    private lazy var hold = UILongPressGestureRecognizer(target: self, action: #selector(edit(_:)))

    init(_ model: TimelineScroll) {
      self.model = model
      host = UIHostingController(rootView: model.chart)
      super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
      view = UIView()
      view.isMultipleTouchEnabled = true
      scroller.frame = view.bounds
      scroller.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(scroller)
      scroller.delegate = self
      scroller.isMultipleTouchEnabled = true
      host.view.isMultipleTouchEnabled = true
      scroller.contentInsetAdjustmentBehavior = .never
      if #available(iOS 26, *) { scroller.bottomEdgeEffect.isHidden = true }
      scroller.alwaysBounceHorizontal = true
      scroller.panGestureRecognizer.maximumNumberOfTouches = 1
      scroller.panGestureRecognizer.allowedScrollTypesMask = .all
      scroller.scrollsToTop = false
      addChild(host)
      host.safeAreaRegions = []
      scroller.addSubview(host.view)
      host.didMove(toParent: self)
      resize.maximumNumberOfTouches = 1
      resize.delegate = self
      hold.minimumPressDuration = 0.35
      hold.allowableMovement = 7
      hold.delegate = self
      pinch.delegate = self
      view.addGestureRecognizer(pinch)
      scroller.addGestureRecognizer(resize)
      view.addGestureRecognizer(hold)
      scroller.panGestureRecognizer.require(toFail: resize)
      scroller.panGestureRecognizer.require(toFail: hold)
    }

    override func viewDidLayoutSubviews() {
      super.viewDidLayoutSubviews()
      host.view.frame = scroller.bounds
    }

    func apply(_ next: TimelineScroll) {
      loadViewIfNeeded()
      updating = true
      defer { updating = false }
      model = next
      scroller.accessibilityIdentifier = "workTimeline"
      scroller.accessibilityFrame = next.visibleFrame
      if scroller.contentSize != next.extent { scroller.contentSize = next.extent }
      let target = CGPoint(x: next.offset.x * next.zoom, y: next.offset.y * next.zoom)
      if abs(target.x - scroller.contentOffset.x) > 0.5
        || abs(target.y - scroller.contentOffset.y) > 0.5
      {
        if #available(iOS 17.4, *), scroller.isDecelerating { scroller.stopScrollingAndZooming() }
        scroller.setContentOffset(target, animated: false)
      }
      host.view.frame = scroller.bounds
      host.rootView = next.chart
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { model.scroll() }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
      host.view.frame = scrollView.bounds
      guard !updating else { return }
      model.offset = CGPoint(
        x: scrollView.contentOffset.x / model.zoom,
        y: scrollView.contentOffset.y / model.zoom)
    }

    private func point(_ gesture: UIGestureRecognizer) -> CGPoint {
      let p = gesture.location(in: host.view)
      return CGPoint(x: p.x / model.zoom, y: (p.y - model.topInset) / model.zoom)
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
      if gesture === pinch { return true }
      if gesture === resize {
        let velocity = resize.velocity(in: host.view)
        return abs(velocity.x) > abs(velocity.y) && model.resizing(start)
      }
      return true
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
      if gesture === pinch { return true }
      if gesture === hold {
        let p = touch.location(in: host.view)
        return !model.resizing(CGPoint(x: p.x / model.zoom, y: (p.y - model.topInset) / model.zoom))
      }
      if gesture === resize {
        let p = touch.location(in: host.view)
        start = CGPoint(x: p.x / model.zoom, y: (p.y - model.topInset) / model.zoom)
        return model.resizing(start)
      }
      return true
    }

    func gestureRecognizer(
      _ gesture: UIGestureRecognizer,
      shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {

      // SwiftUI installs button recognizers on the hosting view. Let the hold win alongside them.
      if gesture === hold { return other.view?.isDescendant(of: host.view) == true }
      return gesture === pinch && other === scroller.panGestureRecognizer
    }

    @objc private func zoomChart(_ gesture: UIPinchGestureRecognizer) {
      if gesture.state == .began {
        scroller.panGestureRecognizer.isEnabled = false
        let p = gesture.location(in: host.view)
        anchor = UnitPoint(
          x: p.x / max(1, host.view.bounds.width),
          y: (p.y - model.topInset) / max(1, host.view.bounds.height - model.topInset))
        scroller.setContentOffset(scroller.contentOffset, animated: false)
      }
      let active = gesture.state == .began || gesture.state == .changed
      if !active { scroller.panGestureRecognizer.isEnabled = true }
      model.magnify(active ? gesture.scale : nil, anchor)
    }

    @objc private func edit(_ gesture: UIGestureRecognizer) {
      let p = point(gesture)
      switch gesture.state {
      case .began:
        if gesture === hold { start = p }
        editingTask = model.begin(start, gesture === resize)
        if editingTask {
          UIImpactFeedbackGenerator(style: .medium).impactOccurred()
          model.change(p.x - start.x, p.y)
        }
      case .changed:
        if editingTask { model.change(p.x - start.x, p.y) }
      case .ended, .cancelled, .failed:
        if editingTask && gesture.state == .ended { model.change(p.x - start.x, p.y) }
        let empty = !editingTask && gesture === hold && hypot(p.x - start.x, p.y - start.y) < 6
        model.finish(empty ? start : nil, gesture.state != .ended)
        editingTask = false
      default: break
      }
    }
  }
}
