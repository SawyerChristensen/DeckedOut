//
//  FullFrameRate.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/24/26.
//

import QuartzCore

/// Asks for the display's 120Hz for as long as one animation takes.
///
/// `CADisableMinimumFrameDurationOnPhone` in the Info.plist only allows 120Hz. Whether an animation gets
/// it is up to the system, and SwiftUI has no way to ask on an animation's behalf. A display link can,
/// though, and the display has one rate for everything on it: so this runs a link that draws nothing and
/// only asks, beside the animation it's for.
///
/// It's a request. The system still turns it down in Low Power Mode, on a hot phone, and on a display that
/// can't go that fast. It costs power for as long as it's made, so it's for the few movements that cross
/// the whole screen, and ends itself when the time is up.
@MainActor
final class FullFrameRate {
    private var link: CADisplayLink?
    private var end: CFTimeInterval = 0

    /// Asked again while it's still asking, it goes on until the later of the two ends.
    func request(for duration: TimeInterval) {
        end = max(end, CACurrentMediaTime() + duration)
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        // Apple's own numbers for a high-impact animation ("Optimizing iPhone and iPad apps to support
        // ProMotion displays").
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common) //common, so a finger on the wheel doesn't pause it
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard link.targetTimestamp >= end else { return }
        link.invalidate() //lets go of this object too, which the link holds on to while it runs
        self.link = nil
    }
}
