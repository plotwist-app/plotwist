//
//  PlotwistApp.swift
//  Plotwist
//
//  Created by Luiz Henrique Delfino on 10/01/26.
//

import SwiftUI

@main
struct PlotwistApp: App {
    @Environment(\.scenePhase) private var scenePhase
    
    init() {
        AppFont.register()
        Env.debugPrintAll()
        SubscriptionService.shared.setup()
    }
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .font(.app(.body))
                .tracking(AppFont.tracking)
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                AnalyticsService.shared.track(.appOpen)
            }
        }
    }
}
