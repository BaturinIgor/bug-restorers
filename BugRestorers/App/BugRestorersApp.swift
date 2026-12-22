//
//  BugRestorersApp.swift
//  App
//
//  Entry point. Firebase is configured by GameCore's AppBootstrap (only when the Firebase
//  packages and GoogleService-Info.plist are present); ads start after the consent screen.
//

import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppBootstrap.configureFirebase()
        return true
    }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        .portrait
    }
}

@main
struct BugRestorersApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var perf = Perf.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.decorPaused, perf.decorOff)
                .environment(\.decorFPSScale, perf.fpsScale)
        }
    }
}
