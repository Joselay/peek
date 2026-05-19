import AppKit
import PeekCore

private enum PeekState {
    case loading(previous: UsageSnapshot?)
    case loaded(UsageSnapshot)
    case failed(message: String, previous: UsageSnapshot?)
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let client = AppServerClient()
    private let officialUsageURL = URL(string: "https://chatgpt.com/codex/settings/usage")!
    private var state: PeekState = .loading(previous: nil)
    private var fallbackRefreshTimer: Timer?
    private var isRefreshing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        menu.autoenablesItems = false
        statusItem.menu = menu
        configureStatusButton()
        render()
        startClient()

        fallbackRefreshTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else {
            return
        }

        button.image = StatusIcon.make()
        button.imagePosition = .imageLeading
        button.imageScaling = .scaleProportionallyDown
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        button.title = ""
        button.toolTip = "Peek"
    }

    func applicationWillTerminate(_ notification: Notification) {
        fallbackRefreshTimer?.invalidate()
        client.stop()
    }

    @objc private func refreshMenuItemSelected() {
        refresh()
    }

    @objc private func openOfficialUsageSelected() {
        NSWorkspace.shared.open(officialUsageURL)
    }

    @objc private func quitMenuItemSelected() {
        NSApp.terminate(nil)
    }

    private func refresh() {
        guard !isRefreshing else {
            return
        }

        isRefreshing = true
        let previous = currentSnapshot
        state = .loading(previous: previous)
        render()

        do {
            try client.refresh()
        } catch {
            isRefreshing = false
            state = .failed(message: error.localizedDescription, previous: previous)
            render()
        }
    }

    private func startClient() {
        isRefreshing = true
        state = .loading(previous: currentSnapshot)
        render()

        do {
            try client.start(
                onSnapshot: { [weak self] snapshot in
                    DispatchQueue.main.async {
                        guard let self else {
                            return
                        }
                        self.isRefreshing = false
                        self.state = .loaded(snapshot)
                        self.render()
                    }
                },
                onError: { [weak self] error in
                    DispatchQueue.main.async {
                        guard let self else {
                            return
                        }
                        let previous = self.currentSnapshot
                        self.isRefreshing = false
                        self.state = .failed(message: error.localizedDescription, previous: previous)
                        self.render()
                    }
                }
            )
        } catch {
            let previous = currentSnapshot
            isRefreshing = false
            state = .failed(message: error.localizedDescription, previous: previous)
            render()
        }
    }

    private func restartClient() {
        client.stop()
        startClient()
    }

    @objc private func reconnectMenuItemSelected() {
        restartClient()
    }

    private var currentSnapshot: UsageSnapshot? {
        switch state {
        case .loading(let previous), .failed(_, let previous):
            previous
        case .loaded(let snapshot):
            snapshot
        }
    }

    private func render() {
        menu.removeAllItems()

        switch state {
        case .loading(let previous):
            addUsageItems(snapshot: previous)
            addDisabledItem("Refreshing usage...")
        case .loaded(let snapshot):
            addUsageItems(snapshot: snapshot)
        case .failed(let message, let previous):
            addUsageItems(snapshot: previous)
            addDisabledItem("Error: \(message)")
        }

        menu.addItem(.separator())
        let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(refreshMenuItemSelected), keyEquivalent: "r")
        refreshItem.target = self
        refreshItem.isEnabled = !isRefreshing
        menu.addItem(refreshItem)

        let reconnectItem = NSMenuItem(title: "Reconnect", action: #selector(reconnectMenuItemSelected), keyEquivalent: "")
        reconnectItem.target = self
        reconnectItem.isEnabled = true
        menu.addItem(reconnectItem)

        let officialUsageItem = NSMenuItem(
            title: "Open Official Usage",
            action: #selector(openOfficialUsageSelected),
            keyEquivalent: ""
        )
        officialUsageItem.target = self
        officialUsageItem.isEnabled = true
        menu.addItem(officialUsageItem)

        let quitItem = NSMenuItem(title: "Quit Peek", action: #selector(quitMenuItemSelected), keyEquivalent: "q")
        quitItem.target = self
        quitItem.isEnabled = true
        menu.addItem(quitItem)
    }

    private func addUsageItems(snapshot: UsageSnapshot?) {
        guard let snapshot else {
            addDisabledItem("No usage snapshot yet")
            return
        }

        let primary = snapshot.primary
        guard let primaryBucket = primary.primary else {
            addDisabledItem("Primary usage unavailable")
            menu.addItem(.separator())
            addDisabledItem("Plan: \(primary.planType?.isEmpty == false ? primary.planType! : "unknown")")
            return
        }

        let primaryLabel = UsageFormatting.windowLabel(minutes: primaryBucket.windowDurationMins)
        let primaryLeft = UsageFormatting.remainingPercent(usedPercent: primaryBucket.usedPercent)

        addUsageCard(
            title: "\(primaryLabel) limit",
            percent: primaryLeft,
            resetEpoch: primaryBucket.resetsAt
        )

        if let weekly = primary.secondary {
            addUsageCard(
                title: "Weekly limit",
                percent: UsageFormatting.remainingPercent(usedPercent: weekly.usedPercent),
                resetEpoch: weekly.resetsAt
            )
        } else {
            addDisabledItem("Weekly usage unavailable")
        }

        menu.addItem(.separator())
        addDisabledItem("Plan: \(primary.planType?.isEmpty == false ? primary.planType! : "unknown")")
    }

    private func addDisabledItem(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func addUsageCard(title: String, percent: Int, resetEpoch: Int64?) {
        let item = NSMenuItem()
        item.isEnabled = false
        item.view = UsageMenuItemView(
            title: title,
            percent: percent,
            resetText: "Resets \(UsageFormatting.resetText(epoch: resetEpoch))"
        )
        menu.addItem(item)
    }
}

private let app = NSApplication.shared
private let delegate = AppDelegate()
app.delegate = delegate
app.run()
