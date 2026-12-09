import AppKit

/// Shared state for deterministic UI-test launches.
enum UITestRuntime {
  static let launchFlag = "--uitest-mode"

  static var isEnabled: Bool {
    ProcessInfo.processInfo.arguments.contains(launchFlag)
  }
}

/// Pure AppKit application entry point.
@MainActor
private func runApp() {
  let app = NSApplication.shared
  let environment = AppEnvironment.live()
  if !UITestRuntime.isEnabled {
    environment.crashReporter.install()
  }

  let delegate = AppDelegate(environment: environment)
  app.delegate = delegate
  withExtendedLifetime(delegate) {
    app.run()
  }
}

runApp()
