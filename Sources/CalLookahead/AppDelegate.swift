import AppKit
import Combine
import SwiftUI
import CalLookaheadCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let viewModel = CalendarViewModel()
    private let chromeState = PopoverChromeState()
    private var statusItem: NSStatusItem!
    private var panel: CalendarPanel!
    private var hostingView: NSHostingView<CalendarPopoverShell>!
    private var cachedPanelSize: NSSize = .zero
    private var isMenuOpen = false
    private var lastAutoCloseTime: CFAbsoluteTime = 0

    private var cancellables: Set<AnyCancellable> = []
    private var midnightTimer: Timer?
    private var keyEventMonitor: Any?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var notificationTokens: [NSObjectProtocol] = []
    private var workspaceTokens: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        if terminateIfDuplicateInstance() {
            return
        }

        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPanel()
        bindSettings()
        observeSystemChanges()
        scheduleMidnightRefresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        midnightTimer?.invalidate()
        midnightTimer = nil
        removeEventMonitors()
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
        notificationTokens.removeAll()
        for token in workspaceTokens {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
        workspaceTokens.removeAll()
    }

    private func terminateIfDuplicateInstance() -> Bool {
        guard Bundle.main.bundleURL.pathExtension == "app",
              let bundleID = Bundle.main.bundleIdentifier else {
            return false
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if running.contains(where: { $0 != NSRunningApplication.current }) {
            NSApp.terminate(nil)
            return true
        }
        return false
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }

        button.target = self
        button.action = #selector(statusItemClicked(_:))
        // Trigger immediately on mouse-down for instant, zero-latency menu bar feel.
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        button.toolTip = "Cal Lookahead — Click to view 3-month calendar"

        updateStatusItemIcon()
    }

    private func updateStatusItemIcon() {
        guard let button = statusItem.button else { return }
        let icon = MenuBarIconRenderer.renderIcon(
            for: viewModel.today,
            format: viewModel.settings.menuBarFormat,
            style: viewModel.settings.menuBarStyle
        )
        button.image = icon
        button.imagePosition = .imageOnly
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePanel()
            return
        }

        if event.type == .rightMouseDown || event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            closePanel()
            showPreferencesMenu(anchoredTo: sender)
        } else {
            togglePanel()
        }
    }

    // MARK: - Persistent Pre-Warmed Panel (Instant Open)

    private func setupPanel() {
        let shell = CalendarPopoverShell(
            viewModel: viewModel,
            chrome: chromeState,
            onOpenGearMenu: { [weak self] anchorView in
                self?.showPreferencesMenu(anchoredTo: anchorView)
            }
        )

        hostingView = NSHostingView(rootView: shell)
        panel = CalendarPanel()
        panel.contentView = hostingView

        // Pre-warm SwiftUI view hierarchy and layout once at launch so first click is instantaneous.
        syncPanelSizeAndPosition(reposition: false)
    }

    private func syncPanelSizeAndPosition(reposition: Bool, forceRelayout: Bool = true) {
        if forceRelayout || cachedPanelSize.width < 100 {
            hostingView.layoutSubtreeIfNeeded()
            let fitting = hostingView.fittingSize
            if fitting.width > 100 && fitting.height > 100 {
                cachedPanelSize = fitting
            }
        }
        let size = cachedPanelSize
        guard size.width > 100 && size.height > 100 else { return }

        if reposition, let button = statusItem.button, let buttonWindow = button.window {
            let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
            let screenFrame = (buttonWindow.screen ?? NSScreen.main)?.visibleFrame
                ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

            let idealX = round(buttonRect.midX - size.width * 0.5)
            let minX = screenFrame.minX + 6
            let maxX = max(minX, screenFrame.maxX - size.width - 6)
            let x = max(minX, min(maxX, idealX))

            let idealY = round(buttonRect.minY - size.height - 2)
            let y = max(screenFrame.minY + 6, idealY)

            let arrowX = buttonRect.midX - x
            if chromeState.arrowCenterX != arrowX {
                chromeState.arrowCenterX = arrowX
            }

            let targetFrame = NSRect(x: x, y: y, width: size.width, height: size.height)
            if panel.frame != targetFrame {
                panel.setFrame(targetFrame, display: false)
            }
        } else {
            panel.setContentSize(size)
        }
    }

    private func togglePanel() {
        if panel.isVisible {
            closePanel(fromAutoDismiss: false)
            return
        }

        // Belt-and-suspenders guard: if an outside-click or resign-active observer already closed
        // the panel moments ago on this exact same click, don't immediately reopen it.
        if CFAbsoluteTimeGetCurrent() - lastAutoCloseTime < 0.20 {
            lastAutoCloseTime = 0
            return
        }

        openPanel()
    }

    private func openPanel() {
        lastAutoCloseTime = 0
        let monthBefore = viewModel.labeledMonth
        if !viewModel.settings.isPinned {
            viewModel.jumpToToday()
        } else {
            viewModel.refreshTodayIfNeeded()
        }

        let needsRelayout = (viewModel.labeledMonth != monthBefore)
        syncPanelSizeAndPosition(reposition: true, forceRelayout: needsRelayout)

        // Activate accessory app so keyboard navigation (Esc, arrows, Vim keys, Space) routes
        // reliably to our panel without changing the foreground app's menu bar or showing a Dock icon.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        syncStatusButtonHighlight(true)
        installEventMonitors()
    }

    private func closePanel(fromAutoDismiss: Bool = false) {
        if fromAutoDismiss {
            lastAutoCloseTime = CFAbsoluteTimeGetCurrent()
        } else {
            lastAutoCloseTime = 0
        }

        if panel.isVisible {
            panel.orderOut(nil)
        }
        syncStatusButtonHighlight(false)
        removeEventMonitors()

        // When unpinned, pre-reset back to Today while hidden so the next open is already
        // laid out at the exact row height with zero 1-frame jump.
        if !viewModel.settings.isPinned {
            viewModel.jumpToToday()
        }
    }

    private func syncStatusButtonHighlight(_ highlighted: Bool) {
        // Defer highlight change out of NSStatusBarButton's mouseDown tracking cycle so it never fights clicks.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.statusItem.button?.highlight(highlighted && self.panel.isVisible)
        }
    }

    // MARK: - Keyboard Navigation & Outside Click Handling

    private func installEventMonitors() {
        removeEventMonitors()

        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible, !self.isMenuOpen else { return event }
            if self.handleKeyDown(event) {
                return nil
            }
            return event
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.panel.isVisible, !self.viewModel.settings.isPinned, !self.isMenuOpen else { return }
            let mouseLoc = NSEvent.mouseLocation
            // Ignore clicks on our status bar item or inside our panel; statusItemClicked handles toggling.
            if self.panel.frame.contains(mouseLoc) || self.isPointInStatusItem(mouseLoc) {
                return
            }
            self.closePanel(fromAutoDismiss: true)
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.panel.isVisible, !self.viewModel.settings.isPinned, !self.isMenuOpen else { return event }
            let eventWindow = event.window
            let statusWindow = self.statusItem.button?.window
            let isOwnStatusBarWindow = eventWindow != nil && (
                eventWindow == statusWindow || NSStringFromClass(type(of: eventWindow!)).contains("StatusBar")
            )
            if eventWindow != self.panel && !isOwnStatusBarWindow && !self.isPointInStatusItem(NSEvent.mouseLocation) {
                self.closePanel(fromAutoDismiss: true)
            }
            return event
        }
    }

    private func isPointInStatusItem(_ screenPoint: NSPoint) -> Bool {
        guard let button = statusItem.button, let buttonWindow = button.window else { return false }
        // Check the full NSStatusBarWindow frame (not just inner button.bounds) so clicks near the
        // top/bottom/edges of a tall/notched menu bar are always recognized as status-item clicks.
        let windowRect = buttonWindow.frame.insetBy(dx: -4, dy: -8)
        if windowRect.contains(screenPoint) {
            return true
        }
        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        return buttonRect.insetBy(dx: -4, dy: -8).contains(screenPoint)
    }

    private func removeEventMonitors() {
        if let keyEventMonitor {
            NSEvent.removeMonitor(keyEventMonitor)
            self.keyEventMonitor = nil
        }
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "q" {
            NSApp.terminate(nil)
            return true
        }

        if event.keyCode == 53 { // Escape
            closePanel()
            return true
        }

        let shift = event.modifierFlags.contains(.shift)

        switch event.keyCode {
        case 123: // Left Arrow
            if shift { viewModel.previousMonth() } else { viewModel.moveSelection(days: -1) }
            return true
        case 124: // Right Arrow
            if shift { viewModel.nextMonth() } else { viewModel.moveSelection(days: 1) }
            return true
        case 126: // Up Arrow
            viewModel.moveSelection(days: -7)
            return true
        case 125: // Down Arrow
            viewModel.moveSelection(days: 7)
            return true
        case 116: // Page Up
            viewModel.previousMonth()
            return true
        case 121: // Page Down
            viewModel.nextMonth()
            return true
        case 49: // Space
            viewModel.jumpToToday()
            return true
        default:
            break
        }

        guard !event.modifierFlags.contains(.command),
              !event.modifierFlags.contains(.control),
              let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return false
        }

        switch chars {
        case "h":
            viewModel.moveSelection(days: -1)
            return true
        case "l":
            viewModel.moveSelection(days: 1)
            return true
        case "k":
            viewModel.moveSelection(days: -7)
            return true
        case "j":
            viewModel.moveSelection(days: 7)
            return true
        case "[":
            viewModel.previousMonth()
            return true
        case "]":
            viewModel.nextMonth()
            return true
        case "t":
            viewModel.jumpToToday()
            return true
        default:
            return false
        }
    }

    // MARK: - Settings Binding & Midnight Refresh

    private func bindSettings() {
        let settings = viewModel.settings

        Publishers.CombineLatest(settings.$menuBarFormat, settings.$menuBarStyle)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.updateStatusItemIcon()
            }
            .store(in: &cancellables)

        viewModel.$today
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItemIcon()
            }
            .store(in: &cancellables)

        // Resize & re-anchor smoothly whenever layout, week numbers, week start, or month row count changes.
        Publishers.CombineLatest4(
            settings.$layoutStyle,
            settings.$showWeekNumbers,
            settings.$firstWeekday,
            viewModel.$labeledMonth
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _, _, _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.syncPanelSizeAndPosition(reposition: self.panel.isVisible)
                if self.panel.isVisible {
                    self.panel.invalidateShadow()
                }
            }
        }
        .store(in: &cancellables)
    }

    private func observeSystemChanges() {
        let nc = NotificationCenter.default

        notificationTokens.append(nc.addObserver(
            forName: .NSCalendarDayChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemDateChange()
            }
        })

        notificationTokens.append(nc.addObserver(
            forName: .NSSystemTimeZoneDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleTimeZoneOrLocaleChange()
            }
        })

        notificationTokens.append(nc.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleTimeZoneOrLocaleChange()
            }
        })

        notificationTokens.append(nc.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self,
                      self.panel.isVisible,
                      !self.viewModel.settings.isPinned,
                      !self.isMenuOpen,
                      !self.isPointInStatusItem(NSEvent.mouseLocation) else { return }
                self.closePanel(fromAutoDismiss: true)
            }
        })

        workspaceTokens.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemDateChange()
            }
        })
    }

    private func handleSystemDateChange() {
        viewModel.refreshTodayIfNeeded()
        updateStatusItemIcon()
        scheduleMidnightRefresh()
    }

    private func handleTimeZoneOrLocaleChange() {
        viewModel.handleTimeZoneOrLocaleChange()
        updateStatusItemIcon()
        scheduleMidnightRefresh()
    }

    private func scheduleMidnightRefresh() {
        midnightTimer?.invalidate()
        let cal = Calendar.gregorianLocal
        let now = Date()
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) else {
            return
        }
        let interval = max(5.0, tomorrow.timeIntervalSince(now) + 1.0)
        midnightTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemDateChange()
            }
        }
    }

    // MARK: - Native Preferences Menu (Gear Icon & Right-Click)

    private func showPreferencesMenu(anchoredTo view: NSView) {
        let menu = NSMenu()
        let settings = viewModel.settings

        let layoutHeader = NSMenuItem(title: "Calendar Layout", action: nil, keyEquivalent: "")
        layoutHeader.isEnabled = false
        menu.addItem(layoutHeader)

        for style in CalendarLayoutStyle.allCases {
            let item = NSMenuItem(title: style.title, action: #selector(selectLayoutStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = (settings.layoutStyle == style) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let highlightWeekends = NSMenuItem(
            title: "Highlight Weekends (Sat / Sun)",
            action: #selector(toggleHighlightWeekends),
            keyEquivalent: ""
        )
        highlightWeekends.target = self
        highlightWeekends.state = settings.highlightWeekends ? .on : .off
        menu.addItem(highlightWeekends)

        let outlineExtra = NSMenuItem(
            title: "Outline Additional Months",
            action: #selector(toggleOutlineLookaheadMonths),
            keyEquivalent: ""
        )
        outlineExtra.target = self
        outlineExtra.state = settings.outlineLookaheadMonths ? .on : .off
        menu.addItem(outlineExtra)

        let weekNums = NSMenuItem(
            title: "Show Week Numbers",
            action: #selector(toggleWeekNumbers),
            keyEquivalent: ""
        )
        weekNums.target = self
        weekNums.state = settings.showWeekNumbers ? .on : .off
        menu.addItem(weekNums)

        let firstDayItem = NSMenuItem(title: "First Day of Week", action: nil, keyEquivalent: "")
        let firstDayMenu = NSMenu()
        for day in FirstWeekday.allCases {
            let item = NSMenuItem(title: day.title, action: #selector(selectFirstWeekday(_:)), keyEquivalent: "")
            item.target = self
            item.tag = day.rawValue
            item.state = (settings.firstWeekday == day) ? .on : .off
            firstDayMenu.addItem(item)
        }
        firstDayItem.submenu = firstDayMenu
        menu.addItem(firstDayItem)

        menu.addItem(.separator())

        let formatItem = NSMenuItem(title: "Menu Bar Format", action: nil, keyEquivalent: "")
        let formatMenu = NSMenu()
        for fmt in MenuBarFormat.allCases {
            let liveSample = fmt.format(date: viewModel.today)
            let title = fmt == .dateOnly ? "\(liveSample) (Date Only)" : liveSample
            let item = NSMenuItem(title: title, action: #selector(selectMenuBarFormat(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = fmt.rawValue
            item.state = (settings.menuBarFormat == fmt) ? .on : .off
            formatMenu.addItem(item)
        }
        formatItem.submenu = formatMenu
        menu.addItem(formatItem)

        let styleItem = NSMenuItem(title: "Menu Bar Style", action: nil, keyEquivalent: "")
        let styleMenu = NSMenu()
        for st in MenuBarStyle.allCases {
            let item = NSMenuItem(title: st.title, action: #selector(selectMenuBarStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = st.rawValue
            item.state = (settings.menuBarStyle == st) ? .on : .off
            styleMenu.addItem(item)
        }
        styleItem.submenu = styleMenu
        menu.addItem(styleItem)

        menu.addItem(.separator())

        let launchItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchItem.target = self
        launchItem.isEnabled = LaunchAtLoginManager.isSupportedInCurrentContext
        launchItem.state = LaunchAtLoginManager.isEnabled ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Cal Lookahead", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        // Guard outside-click and resign-active handlers while the modal NSMenu is open.
        isMenuOpen = true
        defer { isMenuOpen = false }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.height + 4), in: view)
    }

    @objc private func selectLayoutStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = CalendarLayoutStyle(rawValue: raw) else { return }
        viewModel.settings.layoutStyle = style
    }

    @objc private func toggleHighlightWeekends() {
        viewModel.settings.highlightWeekends.toggle()
    }

    @objc private func toggleOutlineLookaheadMonths() {
        viewModel.settings.outlineLookaheadMonths.toggle()
    }

    @objc private func toggleWeekNumbers() {
        viewModel.settings.showWeekNumbers.toggle()
    }

    @objc private func selectFirstWeekday(_ sender: NSMenuItem) {
        guard let day = FirstWeekday(rawValue: sender.tag) else { return }
        viewModel.settings.firstWeekday = day
    }

    @objc private func selectMenuBarFormat(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let fmt = MenuBarFormat(rawValue: raw) else { return }
        viewModel.settings.menuBarFormat = fmt
    }

    @objc private func selectMenuBarStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = MenuBarStyle(rawValue: raw) else { return }
        viewModel.settings.menuBarStyle = style
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLoginManager.toggle()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
