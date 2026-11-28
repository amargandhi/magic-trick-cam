//  MagicTrickCamWatchApp.swift
//  The Watch side: a workout session keeps the sensors running, and PhoneLink streams them to the iPhone.

import SwiftUI

@main
struct MagicTrickCamWatchApp: App {
    @State private var sensors = SensorSession()

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environment(sensors)
        }
    }
}
