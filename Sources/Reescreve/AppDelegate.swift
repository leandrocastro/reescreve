import AppKit
import ApplicationServices
import OSLog
import ReescreveCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let log = Logger(subsystem: "dev.reescreve.Reescreve", category: "app")
    private static let accessibilitySettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    private let rewriter = FieldRewriter(keyboard: SystemKeyboard())
    private let prompts = PromptStore()
    private let startSound = NSSound(data: Tone.wave(of: Settings.startSound))
    private let doneSound = NSSound(data: Tone.wave(of: Settings.doneSound))
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var typingMonitor: Any?
    private var doubleSpace = DoubleSpaceDetector()
    /// The wait after a double space, which the next key or click ends.
    private var pauseAfterDoubleSpace: Task<Void, Never>?
    private var rewriting: Task<Void, Never>?
    /// In the clock of `NSEvent.timestamp`.
    private var rewritingSince: TimeInterval = 0
    private var lastError: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Never shown, but without it ⌘V does nothing in the API key field.
        NSApp.mainMenu = Self.editMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = self
        showIcon(.idle)

        hotKey = HotKey(keyCode: Settings.hotKeyCode, modifiers: Settings.hotKeyModifiers) { [weak self] in
            self?.rewriteField()
        }
        if hotKey == nil {
            report("O atalho \(Settings.hotKeyLabel) já está em uso por outro app.")
        } else {
            Self.log.info("Hot key registered")
        }
        if !AXIsProcessTrusted() { promptForAccessibility() }
        watchTyping()
        openAtLoginByDefault()
    }

    // MARK: - Rewriting

    @objc private func rewriteField() {
        guard AXIsProcessTrusted() else { return promptForAccessibility() }
        guard let apiKey = Keychain.readAPIKey() else { return askForAPIKey() }
        startRewriting(with: apiKey)
    }

    private func startRewriting(with apiKey: String) {
        guard rewriting == nil else { return }
        rewritingSince = ProcessInfo.processInfo.systemUptime
        rewriting = Task {
            do {
                showIcon(.working)
                startSound?.play()
                try await rewriter.run { [prompts] text in
                    try await AnthropicClient(apiKey: apiKey, model: Settings.model)
                        .rewrite(text, instructions: prompts.load())
                } whenPasted: {
                    doneSound?.play()
                }
                lastError = nil
            } catch {
                // The user moved on: there is nothing to tell them.
                if !Task.isCancelled, !(error is CancellationError) {
                    report(error.localizedDescription)
                    NSSound.beep()
                }
            }
            showIcon(lastError == nil ? .idle : .failed)
            rewriting = nil
        }
    }

    // MARK: - Typing

    /// Sees the keys and clicks that go to other apps. Without the Accessibility
    /// grant no key arrives, so the monitor waits for the grant.
    private func watchTyping() {
        Task {
            while !AXIsProcessTrusted() { try? await Task.sleep(for: .seconds(2)) }
            let events: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown]
            typingMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
                MainActor.assumeIsolated { self?.userActed(event) }
            }
            Self.log.info("Typing monitor started")
        }
    }

    private func userActed(_ event: NSEvent) {
        let key = event.type == .keyDown
            ? TypedKey(
                keyCode: event.keyCode, characters: event.characters,
                modifiers: event.modifierFlags, isRepeat: event.isARepeat)
            : .other
        // Whatever comes next ends the wait; one more space starts it again below.
        pauseAfterDoubleSpace?.cancel()
        // The text or the focus has changed since it was copied: the answer would
        // land on something else. The shortcut's own key press is older than the task.
        if key != .keystroke, event.timestamp > rewritingSince { rewriting?.cancel() }

        guard doubleSpace.completes(with: key, at: event.timestamp), Settings.rewritesOnDoubleSpace,
              let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              !Settings.doubleSpaceIgnoredApps.contains(where: app.hasPrefix)
        else { return }
        pauseAfterDoubleSpace = Task {
            try? await Task.sleep(for: Settings.doubleSpacePause)
            // Asking for the key here would interrupt whoever is typing.
            if !Task.isCancelled, let apiKey = Keychain.readAPIKey() { startRewriting(with: apiKey) }
        }
    }

    private func report(_ message: String) {
        Self.log.error("\(message, privacy: .public)")
        lastError = message
        showIcon(.failed)
    }

    // MARK: - Menu

    private enum Icon: String {
        case idle = "wand.and.stars"
        case working = "hourglass"
        case failed = "exclamationmark.triangle"
    }

    private func showIcon(_ icon: Icon) {
        statusItem.button?.image = NSImage(systemSymbolName: icon.rawValue, accessibilityDescription: "Reescreve")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let lastError {
            menu.addItem(withTitle: lastError, action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }
        if !AXIsProcessTrusted() {
            menu.addItem(item("Liberar Acessibilidade…", #selector(openAccessibilitySettings)))
            menu.addItem(.separator())
        }
        menu.addItem(item("Reescrever o texto do campo (\(Settings.hotKeyLabel))", #selector(rewriteField)))
        let doubleSpaceItem = item("Reescrever ao digitar dois espaços", #selector(toggleDoubleSpace))
        doubleSpaceItem.state = Settings.rewritesOnDoubleSpace ? .on : .off
        menu.addItem(doubleSpaceItem)
        menu.addItem(.separator())
        menu.addItem(item("Editar prompt…", #selector(editPrompt)))
        menu.addItem(item("Definir chave da API…", #selector(askForAPIKey)))
        let loginItem = item("Abrir ao iniciar sessão", #selector(toggleLoginItem))
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Sair", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        return main
    }

    // MARK: - Setup

    private func promptForAccessibility() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(prompt)
    }

    @objc private func openAccessibilitySettings() {
        NSWorkspace.shared.open(Self.accessibilitySettings)
    }

    @objc private func askForAPIKey() {
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = "sk-ant-…"
        let alert = NSAlert()
        alert.messageText = "Chave da API da Anthropic"
        alert.informativeText = "Fica guardada nas Chaves do macOS. Crie uma em platform.claude.com, em API Keys."
        alert.accessoryView = field
        alert.addButton(withTitle: "Salvar")
        alert.addButton(withTitle: "Cancelar")
        alert.window.initialFirstResponder = field

        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        if Keychain.saveAPIKey(key) {
            lastError = nil
            showIcon(.idle)
        } else {
            report("Não foi possível guardar a chave nas Chaves do macOS.")
        }
    }

    @objc private func editPrompt() {
        do {
            try prompts.createIfMissing()
            NSWorkspace.shared.open(prompts.fileURL)
        } catch {
            report(error.localizedDescription)
        }
    }

    @objc private func toggleDoubleSpace() {
        Settings.rewritesOnDoubleSpace.toggle()
    }

    /// Closed, the app is of no use, so the first launch from the Applications
    /// folder turns this on. From then on the menu decides.
    private func openAtLoginByDefault() {
        guard !Settings.didTurnOnOpenAtLogin, Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        Settings.didTurnOnOpenAtLogin = true
        if SMAppService.mainApp.status != .enabled { toggleLoginItem() }
    }

    @objc private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            report(error.localizedDescription)
        }
    }
}
