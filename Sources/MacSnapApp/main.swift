import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = MenuBarApp()
app.delegate = delegate
app.run()
