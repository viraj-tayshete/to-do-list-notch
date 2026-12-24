import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(DemoMode.scene == nil ? .regular : .accessory)
    app.run()
}
