import AppKit

final class UsageMenuItemView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let percentLabel = NSTextField(labelWithString: "")
    private let resetLabel = NSTextField(labelWithString: "")
    private let progressIndicator = NSProgressIndicator()

    init(title: String, percent: Int, resetText: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 58))

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        titleLabel.textColor = .labelColor

        percentLabel.stringValue = "\(percent)% left"
        percentLabel.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        percentLabel.alignment = .right
        percentLabel.textColor = .labelColor

        resetLabel.stringValue = resetText
        resetLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        resetLabel.textColor = .secondaryLabelColor
        resetLabel.lineBreakMode = .byTruncatingTail

        progressIndicator.isIndeterminate = false
        progressIndicator.minValue = 0
        progressIndicator.maxValue = 100
        progressIndicator.doubleValue = Double(percent)
        progressIndicator.controlSize = .small
        progressIndicator.style = .bar

        for view in [titleLabel, percentLabel, progressIndicator, resetLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),

            percentLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 12),
            percentLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            percentLabel.firstBaselineAnchor.constraint(equalTo: titleLabel.firstBaselineAnchor),
            percentLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 38),

            progressIndicator.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            progressIndicator.trailingAnchor.constraint(equalTo: percentLabel.trailingAnchor),
            progressIndicator.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            progressIndicator.heightAnchor.constraint(equalToConstant: 6),

            resetLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            resetLabel.trailingAnchor.constraint(equalTo: percentLabel.trailingAnchor),
            resetLabel.topAnchor.constraint(equalTo: progressIndicator.bottomAnchor, constant: 6)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
