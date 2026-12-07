import AppKit

/// A tiny Drobo front panel for the menu bar: chassis, five drive slots, and a light per bay.
enum MenuBarIcon {
    static func image(status: DroboStatus?, report: HealthReport?, live: Bool, alwaysColor: Bool, flashPhase: Bool = false) -> NSImage {
        let lights: [BayLight] = status?.bays.map(\.light) ?? Array(repeating: .off, count: 5)
        let hasProblem = (report?.level ?? .ok) >= .warning
        let useColor = live && status != nil && (alwaysColor || hasProblem)

        let size = NSSize(width: 19, height: 16)
        let image = NSImage(size: size, flipped: true) { rect in
            let ink = useColor ? NSColor.labelColor : NSColor.black

            let chassis = NSBezierPath(roundedRect: rect.insetBy(dx: 0.9, dy: 0.9), xRadius: 2.6, yRadius: 2.6)
            chassis.lineWidth = 1.3
            if !live || status == nil {
                chassis.setLineDash([1.6, 1.4], count: 2, phase: 0)
            }
            ink.setStroke()
            chassis.stroke()

            let rows = max(lights.count, 1)
            let top: CGFloat = 3.3
            let spacing = (rect.height - top * 2) / CGFloat(max(rows - 1, 1))
            for (index, light) in lights.enumerated() {
                let y = top + CGFloat(index) * spacing

                let slot = NSBezierPath()
                slot.move(to: NSPoint(x: 3.4, y: y))
                slot.line(to: NSPoint(x: 11.6, y: y))
                slot.lineWidth = 1.1
                slot.lineCapStyle = .round
                ink.withAlphaComponent(0.55).setStroke()
                slot.stroke()

                let led = NSBezierPath(ovalIn: NSRect(x: 13.6, y: y - 1.15, width: 2.3, height: 2.3))
                let (primary, secondary) = light.colors
                if useColor {
                    let color = (light.isFlashing && flashPhase) ? (secondary ?? primary) : primary
                    if light == .off {
                        ink.withAlphaComponent(0.25).setFill()
                    } else {
                        color.setFill()
                    }
                    led.fill()
                } else if light == .off || !live {
                    ink.withAlphaComponent(0.35).setStroke()
                    led.lineWidth = 0.8
                    led.stroke()
                } else {
                    ink.setFill()
                    led.fill()
                }
            }
            return true
        }
        image.isTemplate = !useColor
        image.accessibilityDescription = report?.headline ?? "Drobo status"
        return image
    }
}
