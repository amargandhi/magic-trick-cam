//  AppLinks.swift
//  Links the paywall must show (App Store guideline 3.1.2).

import Foundation

nonisolated enum AppLinks {
    /// Apple's standard licence agreement. Replace it if you publish your own terms.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    /// TODO(owner): your own privacy policy before App Review. A GitHub page or a README section is enough.
    static let privacy = URL(string: "https://www.apple.com/legal/privacy/")!
}

nonisolated enum AppEnvironment {
    /// True inside the unit-test host, so the app's own PurchaseService stays out of the tests' way.
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}
