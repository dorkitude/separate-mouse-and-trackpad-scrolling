import AppKit
import ApplicationServices
import ServiceManagement

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum PrefKey {
        static let enabled = "enabled"
        static let reverseVertical = "reverseVertical"
        static let reverseHorizontal = "reverseHorizontal"
        static let showMenuBarIcon = "showMenuBarIcon"
        static let suppressHideIconAlert = "suppressHideIconAlert"
        static let hasPromptedAccessibility = "hasPromptedAccessibility"
    }

    private let interceptor = ScrollInterceptor()
    private let defaults = UserDefaults.standard

    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu!
    private var statusMenuItem: NSMenuItem!
    private var accessibilityMenuItem: NSMenuItem!
    private var naturalWarningMenuItem: NSMenuItem!
    private var enabledMenuItem: NSMenuItem!
    private var reverseVerticalMenuItem: NSMenuItem!
    private var reverseHorizontalMenuItem: NSMenuItem!
    private var launchAtLoginMenuItem: NSMenuItem!

    private var permissionPollTimer: Timer?

    private var isEnabled: Bool {
        get { defaults.bool(forKey: PrefKey.enabled) }
        set { defaults.set(newValue, forKey: PrefKey.enabled) }
    }

    private var reverseVertical: Bool {
        get { defaults.bool(forKey: PrefKey.reverseVertical) }
        set { defaults.set(newValue, forKey: PrefKey.reverseVertical) }
    }

    private var reverseHorizontal: Bool {
        get { defaults.bool(forKey: PrefKey.reverseHorizontal) }
        set { defaults.set(newValue, forKey: PrefKey.reverseHorizontal) }
    }

    private var showMenuBarIcon: Bool {
        get { defaults.bool(forKey: PrefKey.showMenuBarIcon) }
        set { defaults.set(newValue, forKey: PrefKey.showMenuBarIcon) }
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [
            PrefKey.enabled: true,
            PrefKey.reverseVertical: true,
            PrefKey.reverseHorizontal: false,
            PrefKey.showMenuBarIcon: true,
            PrefKey.suppressHideIconAlert: false,
            PrefKey.hasPromptedAccessibility: false,
        ])

        if CommandLine.arguments.contains("--show-menu-bar-icon") {
            showMenuBarIcon = true
        }

        interceptor.reverseVertical = reverseVertical
        interceptor.reverseHorizontal = reverseHorizontal

        setupStatusMenu()
        syncStatusItemVisibility()
        startOrAwaitAccessibility()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshUI),
            name: UserDefaults.didChangeNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionPollTimer?.invalidate()
        interceptor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !showMenuBarIcon || statusItem == nil {
            showMenuBarIcon = true
            syncStatusItemVisibility()
            refreshUI()
        }
        return false
    }

    // MARK: - Status Bar Menu

    private func setupStatusMenu() {
        let menu = NSMenu()
        menu.delegate = self

        statusMenuItem = NSMenuItem(title: "Status", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        accessibilityMenuItem = NSMenuItem(
            title: "Grant Accessibility Permission…",
            action: #selector(requestAccessibilityPermission),
            keyEquivalent: ""
        )
        accessibilityMenuItem.target = self
        menu.addItem(accessibilityMenuItem)

        naturalWarningMenuItem = NSMenuItem(
            title: "Tip: Turn On macOS Natural Scrolling…",
            action: #selector(openTrackpadSettings),
            keyEquivalent: ""
        )
        naturalWarningMenuItem.target = self
        menu.addItem(naturalWarningMenuItem)

        menu.addItem(.separator())

        enabledMenuItem = NSMenuItem(
            title: "Enabled",
            action: #selector(toggleEnabled),
            keyEquivalent: ""
        )
        enabledMenuItem.target = self
        menu.addItem(enabledMenuItem)

        reverseVerticalMenuItem = NSMenuItem(
            title: "Reverse Mouse Wheel (Vertical)",
            action: #selector(toggleReverseVertical),
            keyEquivalent: ""
        )
        reverseVerticalMenuItem.target = self
        menu.addItem(reverseVerticalMenuItem)

        reverseHorizontalMenuItem = NSMenuItem(
            title: "Reverse Mouse Wheel (Horizontal)",
            action: #selector(toggleReverseHorizontal),
            keyEquivalent: ""
        )
        reverseHorizontalMenuItem.target = self
        menu.addItem(reverseHorizontalMenuItem)

        menu.addItem(.separator())

        launchAtLoginMenuItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchAtLoginMenuItem.target = self
        menu.addItem(launchAtLoginMenuItem)

        let hideIconItem = NSMenuItem(
            title: "Hide Menu Bar Icon…",
            action: #selector(hideMenuBarIcon),
            keyEquivalent: ""
        )
        hideIconItem.target = self
        menu.addItem(hideIconItem)

        let trackpadItem = NSMenuItem(
            title: "Open Trackpad Settings…",
            action: #selector(openTrackpadSettings),
            keyEquivalent: ""
        )
        trackpadItem.target = self
        menu.addItem(trackpadItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Separate Scroll",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusMenu = menu
        refreshUI()
    }

    private func syncStatusItemVisibility() {
        if showMenuBarIcon {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                item.menu = statusMenu
                statusItem = item
            }
            updateStatusIcon()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    // MARK: - Accessibility & Interceptor Lifecycle

    private func startOrAwaitAccessibility() {
        if AXIsProcessTrusted() {
            permissionPollTimer?.invalidate()
            permissionPollTimer = nil
            syncInterceptorState()
            refreshUI()
            return
        }

        if !defaults.bool(forKey: PrefKey.hasPromptedAccessibility) {
            defaults.set(true, forKey: PrefKey.hasPromptedAccessibility)
            promptForAccessibility()
        }

        if permissionPollTimer == nil {
            permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                guard let self else { return }
                if AXIsProcessTrusted() {
                    self.permissionPollTimer?.invalidate()
                    self.permissionPollTimer = nil
                    self.syncInterceptorState()
                    self.refreshUI()
                }
            }
        }
        refreshUI()
    }

    private func syncInterceptorState() {
        interceptor.reverseVertical = reverseVertical
        interceptor.reverseHorizontal = reverseHorizontal

        if isEnabled && AXIsProcessTrusted() {
            _ = interceptor.start()
        } else {
            interceptor.stop()
        }
    }

    private func promptForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private func isSystemNaturalScrollingEnabled() -> Bool {
        // Default on macOS is true when key is absent.
        if let value = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.swipescrolldirection"] as? Bool {
            return value
        }
        if let num = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.swipescrolldirection"] as? NSNumber {
            return num.boolValue
        }
        return true
    }

    // MARK: - UI Updates

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let active = interceptor.isRunning && isEnabled
        let symbolName = active ? "computermouse.fill" : "computermouse"
        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Separate Scroll") {
            image.isTemplate = true
            button.image = image
        } else {
            button.title = active ? "↕" : "○"
        }
        button.appearsDisabled = !active
    }

    @objc private func refreshUI() {
        let trusted = AXIsProcessTrusted()
        if trusted && isEnabled && !interceptor.isRunning {
            _ = interceptor.start()
        }

        if !trusted {
            statusMenuItem.title = "Accessibility Permission Required"
        } else if !isEnabled {
            statusMenuItem.title = "Paused"
        } else if interceptor.isRunning {
            statusMenuItem.title = "Active — Mouse Wheel Reversed"
        } else {
            statusMenuItem.title = "Unable to Start Event Tap"
        }

        accessibilityMenuItem.isHidden = trusted
        naturalWarningMenuItem.isHidden = isSystemNaturalScrollingEnabled()

        enabledMenuItem.state = isEnabled ? .on : .off
        reverseVerticalMenuItem.state = reverseVertical ? .on : .off
        reverseHorizontalMenuItem.state = reverseHorizontal ? .on : .off
        launchAtLoginMenuItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off

        syncStatusItemVisibility()
        updateStatusIcon()
    }

    // MARK: - Actions

    @objc private func toggleEnabled() {
        isEnabled.toggle()
        syncInterceptorState()
        refreshUI()
    }

    @objc private func toggleReverseVertical() {
        reverseVertical.toggle()
        syncInterceptorState()
        refreshUI()
    }

    @objc private func toggleReverseHorizontal() {
        reverseHorizontal.toggle()
        syncInterceptorState()
        refreshUI()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could Not Update Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nMake sure SeparateScroll.app is installed in /Applications."
            alert.alertStyle = .warning
            alert.runModal()
        }
        refreshUI()
    }

    @objc private func hideMenuBarIcon() {
        if !defaults.bool(forKey: PrefKey.suppressHideIconAlert) {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Hide Menu Bar Icon?"
            alert.informativeText = "Separate Scroll will keep running in the background. To bring the menu bar icon back anytime, just open SeparateScroll.app from Spotlight or /Applications."
            alert.alertStyle = .informational
            alert.showsSuppressionButton = true
            alert.addButton(withTitle: "Hide Icon")
            alert.addButton(withTitle: "Cancel")

            let response = alert.runModal()
            if response != .alertFirstButtonReturn {
                return
            }
            if alert.suppressionButton?.state == .on {
                defaults.set(true, forKey: PrefKey.suppressHideIconAlert)
            }
        }

        showMenuBarIcon = false
        syncStatusItemVisibility()
    }

    @objc private func requestAccessibilityPermission() {
        promptForAccessibility()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        startOrAwaitAccessibility()
    }

    @objc private func openTrackpadSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        refreshUI()
    }
}
