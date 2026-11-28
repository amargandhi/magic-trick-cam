//  LaunchScreen.swift
//  Launch arguments for scripts, screenshots and demo takes. Debug builds only.
//
//      -screen <name>       open a screen directly (see the names below)
//      -demo                start a demo take from a clean state: fresh onboarding, nothing selected
//      -debugOverlay        show debug details on screen (the paywall's plan source); never in a demo take
//      -onboardingStep <n>  animate the onboarding forward to page n after it appears (a runtime smoke test
//                           for animated token colours)
//
//      ./scripts/run.sh -screen paywall
//      ./scripts/check.sh paywall
//
//  In Xcode: Product > Scheme > Edit Scheme > Run > Arguments, tick the argument you want.
//
//  Adding a screen is one line in the screen's own file, no shared edits:
//
//      extension LaunchScreen { static let streaks: LaunchScreen = "streaks" }
//      ...  .renderSignal(.streaks)        // on the screen's root view
//
//  Then `./scripts/check.sh streaks` waits for that screen to draw before taking the screenshot.
//  (Opening it on launch is up to the screen: read `LaunchScreen.requested == .streaks`.)

import Foundation
import SwiftUI

nonisolated struct LaunchScreen: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }
    init(stringLiteral value: String) { rawValue = value }

    static let onboarding: LaunchScreen = "onboarding"
    static let home: LaunchScreen = "home"
    static let detail: LaunchScreen = "detail"
    static let locked: LaunchScreen = "locked"
    static let paywall: LaunchScreen = "paywall"
    /// The purchase-success state of the paywall (only reachable while Pro is active).
    static let success: LaunchScreen = "success"
    /// Reserved for tomorrow's screens, so parallel agents don't all edit this file.
    static let gallery: LaunchScreen = "gallery"
    static let today: LaunchScreen = "today"

    static var requested: LaunchScreen? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "screen").map(LaunchScreen.init(rawValue:))
        #else
        nil
        #endif
    }
}

nonisolated enum LaunchOptions {
    /// `-demo` on the command line or ticked in the scheme.
    static var isDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        false
        #endif
    }

    /// `-debugOverlay`: debug details on screen, such as where the paywall's plans came from. Off by
    /// default, so demo takes and screenshots for judging never show them.
    static var showsDebugOverlay: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-debugOverlay")
        #else
        false
        #endif
    }

    /// `-onboardingStep <n>`: the onboarding page to animate to after it appears.
    static var onboardingStep: Int? {
        #if DEBUG
        let step = UserDefaults.standard.integer(forKey: "onboardingStep")
        return step > 0 ? step : nil
        #else
        nil
        #endif
    }

    /// Runs in `MagicTrickCamApp.init`, before any view reads stored state, so the first frame is already right.
    static func applyBeforeFirstFrame() {
        #if DEBUG
        let defaults = UserDefaults.standard
        if isDemo, let domain = Bundle.main.bundleIdentifier {
            // Clean take: forget everything the app stored (onboarding, choices).
            // Add any other app storage you introduce here.
            defaults.removePersistentDomain(forName: domain)
        }
        if let screen = LaunchScreen.requested {
            defaults.set(screen != .onboarding, forKey: StorageKey.onboardingCompleted)
        }
        #endif
    }
}

/// Keys for values the app keeps in UserDefaults (`@AppStorage`).
nonisolated enum StorageKey {
    static let onboardingCompleted = "onboarding.completed"
}

/// Debug only. Tells `scripts/check.sh` that the requested screen has drawn by writing
/// "<screen> <token>" to `Library/Caches/rendered-screen` in the app's data container. The token comes
/// from check.sh (`-renderToken`), so a marker written by another copy's build never counts.
nonisolated enum RenderSignal {
    static let fileName = "rendered-screen"

    static func mark(_ screen: LaunchScreen) {
        #if DEBUG
        guard LaunchScreen.requested == screen else { return }
        let token = UserDefaults.standard.string(forKey: "renderToken") ?? ""
        let url = URL.cachesDirectory.appending(path: fileName)
        try? Data("\(screen.rawValue) \(token)".utf8).write(to: url, options: .atomic)
        #endif
    }
}

extension View {
    /// Debug only: reports to `scripts/check.sh` that this screen has drawn. One line per screen.
    func renderSignal(_ screen: LaunchScreen) -> some View {
        onAppear { RenderSignal.mark(screen) }
    }
}
