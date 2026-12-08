import AppKit

@main
@MainActor
enum Reescreve {
    static func main() {
        let app = NSApplication.shared
        // The application only holds its delegate weakly; `run` never returns.
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
