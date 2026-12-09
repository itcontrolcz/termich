import AppKit

/// Coalesce wheel input into a single bounded pending update, never a queue of
/// synthetic keystrokes. macOS supplies local momentum; this adds no animation.
final class WheelScrolling {
    private var timer: Timer?
    private var pending: ScrollRequest?
    private var remainder: CGFloat = 0
    private var direction = 0
    private var lastDelivery: TimeInterval = -.infinity
    private var lastApplicationMode: Bool?
    private var lastPageNavigation: Bool?
    private var suppressMomentum = true
    private var interval: TimeInterval = 1 / 60
    private let apply: (ScrollRequest) -> Void

    init(apply: @escaping (ScrollRequest) -> Void) { self.apply = apply }
    deinit { timer?.invalidate() }

    func cancel() {
        discardPending()
        remainder = 0
        direction = 0
        suppressMomentum = true
    }
    private func discardPending() {
        timer?.invalidate()
        timer = nil
        pending = nil
    }
    private func deliver() {
        timer?.invalidate()
        timer = nil
        guard let request = pending else { return }
        pending = nil
        lastDelivery = ProcessInfo.processInfo.systemUptime
        apply(request)
    }
    func receive(delta: CGFloat, precise: Bool, phase: NSEvent.Phase = [], momentum: NSEvent.Phase = [],
                 application: Bool, pageNavigation: Bool = false, lineHeight: CGFloat, rows: Int, x: Double = 0.5, y: Double = 0.5) {
        if phase.contains(.began) || lastApplicationMode != application || lastPageNavigation != pageNavigation {
            discardPending()
            remainder = 0
            direction = 0
            lastDelivery = -.infinity
            if phase.contains(.began) { suppressMomentum = false }
        }
        lastApplicationMode = application
        lastPageNavigation = pageNavigation
        interval = pageNavigation ? 0.12 : 1 / 60
        if phase.contains(.cancelled) { cancel(); return }
        if !momentum.isEmpty {
            // A remote editor cannot cancel mouse/page bytes already queued over SSH.
            if application || suppressMomentum { discardPending(); return }
            if momentum.contains(.ended) || momentum.contains(.cancelled) { discardPending(); remainder = 0; return }
        }
        if phase.contains(.ended) {
            deliver()
            remainder = 0
            return
        }
        guard delta.isFinite, delta != 0 else { return }
        if momentum.isEmpty { suppressMomentum = false }
        let nextDirection = delta > 0 ? 1 : -1
        if nextDirection != direction {
            // A reversal must act immediately instead of consuming an old backlog.
            discardPending()
            remainder = 0
            lastDelivery = -.infinity
        }
        direction = nextDirection
        let amount: Int
        if precise {
            // Mouse protocols carry wheel steps, not pixels. Using a full text
            // row per step makes high-resolution trackpads crawl in MC when it
            // is configured to move one row per wheel event. Keep local text
            // scrolling in pixels, and use six points per application wheel step.
            let step = application && !pageNavigation ? CGFloat(6) : max(10, lineHeight)
            remainder = min(max(remainder + delta / step, -10_000), 10_000)
            let whole = Int(remainder)
            guard whole != 0 else { return }
            remainder -= CGFloat(whole)
            amount = -whole
        } else {
            amount = -nextDirection * min(3, max(1, Int(min(abs(delta.rounded()), 3))))
        }
        let limit = pageNavigation ? 1 : (application ? 8 : max(1, min(50, rows / 2)))
        let combined = (pending?.amount ?? 0) + amount
        pending = ScrollRequest(amount: min(max(combined, -limit), limit), fromWheel: true, x: x, y: y, isMomentum: !momentum.isEmpty)
        let elapsed = ProcessInfo.processInfo.systemUptime - lastDelivery
        if elapsed >= interval { deliver() }
        else if timer == nil {
            let update = Timer(timeInterval: interval - elapsed, repeats: false) { [weak self] _ in self?.deliver() }
            timer = update
            RunLoop.main.add(update, forMode: .common)
        }
    }
}
