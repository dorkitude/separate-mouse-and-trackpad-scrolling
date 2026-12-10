import CoreGraphics
import Foundation

final class ScrollInterceptor {
    var reverseVertical: Bool = true
    var reverseHorizontal: Bool = false

    private(set) var isRunning: Bool = false
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    deinit {
        stop()
    }

    @discardableResult
    func start() -> Bool {
        if isRunning {
            return true
        }

        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let interceptor = Unmanaged<ScrollInterceptor>.fromOpaque(refcon).takeUnretainedValue()
                return interceptor.handle(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        isRunning = true
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isRunning = false
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        // Continuous scroll events (1) come from trackpads and touch gestures.
        // Non-continuous scroll events (0) come from discrete mouse scroll wheels.
        let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous)
        guard isContinuous == 0 else {
            return Unmanaged.passUnretained(event)
        }

        if reverseVertical {
            // Read all three vertical delta representations before mutating any of them,
            // because setting DeltaAxis1 recalculates the other fields internally.
            let lineDelta = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
            let pointDelta = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
            let fixedPtDelta = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)

            event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -lineDelta)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -fixedPtDelta)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: -pointDelta)
        }

        if reverseHorizontal {
            let lineDelta = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
            let pointDelta = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)
            let fixedPtDelta = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)

            event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: -lineDelta)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: -fixedPtDelta)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: -pointDelta)
        }

        return Unmanaged.passUnretained(event)
    }
}
