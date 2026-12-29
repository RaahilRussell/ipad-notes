import NotesCore
import SwiftUI
import UIKit

/// Moves the pages up slowly after writing near the bottom, so the next line is never at the edge of the screen.
@MainActor final class Glide {
    /// The pen has to be up this long, so it never happens between the strokes of a word.
    static let pause = 0.9
    private var link: CADisplayLink?, step: ((Double) -> Void)?, began = 0.0, time = 0.6
    var isOn: Bool { link != nil }

    /// How far down to go, for ink that ends at `y` on a screen this high. Nil if there is still room.
    static func distance(from y: CGFloat, height: CGFloat) -> CGFloat? { y > height * 0.78 && y < height * 1.2 ? y - height * 0.42 : nil }

    func go(_ s: UIScrollView, to y: CGFloat, done: @escaping () -> Void = {}) {
        stop()
        let from = s.contentOffset.y
        guard abs(y - from) > 8 else { return }
        if UIAccessibility.isReduceMotionEnabled { s.contentOffset.y = y; done(); return }
        began = CACurrentMediaTime()
        step = { [weak self, weak s] t in
            guard let s else { self?.stop(); return }
            s.contentOffset.y = from + (y - from) * CGFloat(t * t * (3 - 2 * t))
            if t >= 1 { self?.stop(); done() }
        }
        let l = CADisplayLink(target: Beat { [weak self] in self?.beat() }, selector: #selector(Beat.tick))
        l.add(to: .main, forMode: .common)
        link = l
    }
    /// At once, because the pen has come down.
    func stop() { link?.invalidate(); link = nil; step = nil }
    private func beat() { step?(min(1, (CACurrentMediaTime() - began) / time)) }

    /// A display link holds on to its target.
    private final class Beat: NSObject {
        let f: () -> Void
        init(_ f: @escaping () -> Void) { self.f = f }
        @objc func tick() { f() }
    }
}

/// A handle at the side that the Pencil or a finger drags to scroll. It leaves no ink, because it takes the touch itself.
final class ScrollHandle: UIView {
    private weak var scroll: UIScrollView?
    private var watches: [NSKeyValueObservation] = [], grabbed: CGFloat?, landed: CGFloat = 0
    /// It is being dragged, and until that ends a palm on the page must neither scroll nor write.
    private var isHolding = false {
        didSet {
            guard isHolding != oldValue, let s = scroll else { return }
            s.isUserInteractionEnabled = !isHolding
            s.panGestureRecognizer.isEnabled = !isHolding
        }
    }
    private let thumb = UIView()
    /// Beside the bars at the top and the page number at the bottom.
    var room = UIEdgeInsets(top: 72, left: 0, bottom: 88, right: 0) { didSet { if room != oldValue { setNeedsLayout() } } }
    var isOnLeft = false { didSet { if isOnLeft != oldValue { setNeedsLayout() } } }
    var began: (() -> Void)?, ended: (() -> Void)?
    var isDragging: Bool { grabbed != nil }
    private static let long: CGFloat = 60

    override init(frame: CGRect) {
        super.init(frame: frame)
        thumb.backgroundColor = UIColor(Theme.small)
        thumb.layer.cornerRadius = 4
        thumb.isUserInteractionEnabled = false
        addSubview(thumb)
        isAccessibilityElement = true
        accessibilityLabel = "Scroll Handle"
        accessibilityIdentifier = "Scroll Handle"
        accessibilityTraits = .adjustable
    }
    required init?(coder: NSCoder) { nil }

    func follow(_ s: UIScrollView?) {
        guard s !== scroll else { return }
        isHolding = false
        scroll = s
        watches = s.map { s in [s.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.setNeedsLayout() } }, s.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.setNeedsLayout() } }] } ?? []
        setNeedsLayout()
    }
    private var least: CGFloat { -(scroll?.contentInset.top ?? 0) }
    private var range: CGFloat { scroll.map { $0.contentSize.height + $0.contentInset.bottom - $0.bounds.height - least } ?? 0 }
    private var track: CGFloat { bounds.height - room.top - room.bottom - Self.long }

    override func layoutSubviews() {
        super.layoutSubviews()
        isHidden = range < 60 || track < 60
        guard !isHidden, let s = scroll else { return }
        let t = min(max((s.contentOffset.y - least) / range, 0), 1), w: CGFloat = isDragging ? 10 : 7
        thumb.frame = CGRect(x: isOnLeft ? 5 : bounds.width - w - 5, y: room.top + track * t, width: w, height: Self.long)
        thumb.alpha = isDragging ? 0.95 : 0.5
        accessibilityValue = "\(Int((t * 100).rounded()))%"
    }
    /// Only the handle takes touches. The rest of the edge can be written on.
    private var grip: CGRect { CGRect(x: isOnLeft ? 0 : bounds.width - 34, y: thumb.frame.minY - 14, width: 34, height: thumb.frame.height + 28) }
    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool {
        guard !isHidden, grip.contains(p) else { return false }
        // Several fingers that land at once are a tap or a pinch on the page, so none of them is for the handle.
        let all = event?.allTouches ?? []
        return all.contains { $0.type == .pencil } || !all.contains { $0.phase == .began && $0.view != nil && $0.view !== self }
    }
    /// Three fingers on the page redo. If one of them was here, the system would show its own editing bar over the buttons.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }
    override var accessibilityFrame: CGRect { get { window.map { convert(grip, to: $0.screen.coordinateSpace) } ?? grip } set {} }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, grabbed == nil else { return }
        layoutIfNeeded()
        scroll?.setContentOffset(scroll?.contentOffset ?? .zero, animated: false)
        landed = t.location(in: self).y
        grabbed = landed - thumb.frame.minY
        if t.type == .pencil { isHolding = true }
        began?()
        setNeedsLayout()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let g = grabbed, let t = touches.first, track > 0 else { return }
        if !isHolding {
            // A finger that only taps, perhaps with others on the page, moves nothing.
            guard abs(t.location(in: self).y - landed) > 4 else { return }
            isHolding = true
        }
        move(to: (t.location(in: self).y - g - room.top) / track)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { letGo() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { letGo() }
    private func letGo() { grabbed = nil; isHolding = false; setNeedsLayout(); ended?() }
    override func didMoveToWindow() { super.didMoveToWindow(); if window == nil, isDragging { letGo() } }
    private func move(to t: CGFloat) { scroll?.contentOffset.y = least + range * min(max(t, 0), 1) }
    private func page(_ by: CGFloat) {
        guard let s = scroll, range > 0 else { return }
        began?(); move(to: (s.contentOffset.y - least + by * s.bounds.height * 0.8) / range); ended?()
    }
    override func accessibilityIncrement() { page(1) }
    override func accessibilityDecrement() { page(-1) }
}

/// The handle beside a single page. Pages under one another have their own.
struct PageHandle: UIViewRepresentable {
    let app: AppState, page: PageID, topRoom: CGFloat, isOnLeft: Bool
    func makeUIView(context: Context) -> ScrollHandle { ScrollHandle() }
    func updateUIView(_ v: ScrollHandle, context: Context) {
        v.room.top = topRoom
        v.isOnLeft = isOnLeft
        v.began = { [app] in app.canvas.canvas?.glide.stop() }
        // The canvas may be made after this.
        DispatchQueue.main.async { [weak v] in v?.follow(app.canvas.canvas) }
    }
}
