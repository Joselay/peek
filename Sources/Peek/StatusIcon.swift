import AppKit

enum StatusIcon {
    static func make() -> NSImage? {
        let image = NSImage(size: NSSize(width: 16, height: 16))
        image.lockFocus()
        NSColor.black.setFill()

        let barWidth: CGFloat = 2.4
        let gap: CGFloat = 2.2
        let baseline: CGFloat = 3
        let heights: [CGFloat] = [5, 8, 11, 7]

        for (index, height) in heights.enumerated() {
            let x = 2 + CGFloat(index) * (barWidth + gap)
            let rect = NSRect(x: x, y: baseline, width: barWidth, height: height)
            NSBezierPath(roundedRect: rect, xRadius: 1.2, yRadius: 1.2).fill()
        }

        image.unlockFocus()
        image.size = NSSize(width: 16, height: 16)
        image.isTemplate = true
        return image
    }
}
