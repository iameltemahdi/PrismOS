import AppKit

// A throwaway, non-activating app for the Launch Services integration test.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { app.terminate(nil) }
app.run()
