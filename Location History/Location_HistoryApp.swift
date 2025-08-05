//
//  Location_HistoryApp.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import SwiftData
import UIKit

@main
struct Location_HistoryApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            LocationVisit.self,
            Geofence.self,
            VisitCategory.self,
            CustomLocationName.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    init() {
        // Configure background tasks
        let placeResolver = CompositePlaceResolver(
            resolvers: [MapKitPlaceResolver(), ModernGeocoder()],
            useCloudServices: true
        )
        let batchGeocoder = BatchGeocoder(placeResolver: placeResolver)
        
        BackgroundTaskManager.shared.configure(
            modelContainer: sharedModelContainer,
            batchGeocoder: batchGeocoder
        )
    }
    
    var body: some Scene {
        WindowGroup {
            MainView()
        }
        .modelContainer(sharedModelContainer)
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // Schedule initial background tasks
        BackgroundTaskManager.shared.scheduleGeocodingTask()
        BackgroundTaskManager.shared.scheduleCleanupTask()
        return true
    }
}
