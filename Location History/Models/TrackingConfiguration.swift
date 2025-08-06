//
//  TrackingConfiguration.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation
import Combine

@Observable
class TrackingConfiguration: ObservableObject {
    var id = UUID()
    var name = "Default"
    
    // Location accuracy settings
    var desiredAccuracy: CLLocationAccuracy = kCLLocationAccuracyBest
    var distanceFilter: CLLocationDistance = 10.0 // meters
    var activityType: CLActivityType = .fitness // Better for continuous tracking
    var allowsBackgroundUpdates = true // Enable background tracking
    var pausesLocationUpdatesAutomatically = false
    var showsBackgroundLocationIndicator = true
    
    // Update modes
    var trackingMode: TrackingMode = .continuous
    var visitMonitoringEnabled = true
    var significantLocationChangesEnabled = false
    
    // Battery optimization
    var adaptivePowerMode = true
    var lowBatteryThreshold: Float = 0.2
    var criticalBatteryThreshold: Float = 0.1
    
    // Place resolution
    var useCloudPlaceResolution = true
    var placeResolutionRadius: Double = 100.0 // meters
    var minimumVisitDuration: TimeInterval = 180 // 3 minutes
    
    // Debug settings
    var debugLoggingEnabled = true
    var metricsCollectionEnabled = true
    
    // Custom Location Names
    var customLocationRadius: Double = 50.0 // meters
    
    // Computed properties
    var accuracyLabel: String {
        switch desiredAccuracy {
        case kCLLocationAccuracyBestForNavigation: return "Navigation"
        case kCLLocationAccuracyBest: return "Best"
        case kCLLocationAccuracyNearestTenMeters: return "10m"
        case kCLLocationAccuracyHundredMeters: return "100m"
        case kCLLocationAccuracyKilometer: return "1km"
        case kCLLocationAccuracyThreeKilometers: return "3km"
        default: return "Custom"
        }
    }
    
    // Presets
    static let highAccuracy = TrackingConfiguration().apply {
        $0.name = "High Accuracy"
        $0.desiredAccuracy = kCLLocationAccuracyBest
        $0.distanceFilter = 5.0
        $0.trackingMode = .continuous
        $0.adaptivePowerMode = false
    }
    
    static let balanced = TrackingConfiguration().apply {
        $0.name = "Balanced"
        $0.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        $0.distanceFilter = 25.0
        $0.trackingMode = .adaptive
        $0.adaptivePowerMode = true
    }
    
    static let batterySaver = TrackingConfiguration().apply {
        $0.name = "Battery Saver"
        $0.desiredAccuracy = kCLLocationAccuracyHundredMeters
        $0.distanceFilter = 100.0
        $0.trackingMode = .visitsOnly
        $0.adaptivePowerMode = true
        $0.significantLocationChangesEnabled = true
    }
    
    static let journaling = TrackingConfiguration().apply {
        $0.name = "Journaling"
        $0.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        $0.distanceFilter = 50.0
        $0.trackingMode = .adaptive
        $0.adaptivePowerMode = true
        $0.visitMonitoringEnabled = true
        $0.significantLocationChangesEnabled = true
        $0.minimumVisitDuration = 300 // 5 minutes
        $0.placeResolutionRadius = 75.0
        $0.customLocationRadius = 150.0 // Group related locations
        $0.showsBackgroundLocationIndicator = false // Less intrusive
        $0.useCloudPlaceResolution = true // Better place names
        $0.activityType = .other // Better for mixed use
        $0.lowBatteryThreshold = 0.15 // More conservative
        $0.criticalBatteryThreshold = 0.05
    }
}

enum TrackingMode: String, CaseIterable {
    case continuous = "Continuous"
    case adaptive = "Adaptive"
    case visitsOnly = "Visits Only"
    case manual = "Manual"
    
    var description: String {
        switch self {
        case .continuous: return "Always track location changes"
        case .adaptive: return "Track based on motion and battery"
        case .visitsOnly: return "Only track when stationary"
        case .manual: return "User-triggered updates only"
        }
    }
}

// Helper for fluent configuration
extension TrackingConfiguration {
    func apply(_ configure: (TrackingConfiguration) -> Void) -> TrackingConfiguration {
        configure(self)
        return self
    }
}