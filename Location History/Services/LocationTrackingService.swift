//
//  LocationTrackingService.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation
import Combine
import SwiftData
import UIKit

@Observable
@MainActor
class LocationTrackingService: NSObject, ObservableObject {
    // Published properties for UI updates
    var isTracking = false
    var currentLocation: CLLocation?
    var currentAccuracy: CLLocationAccuracy = 0
    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var activeVisit: LocationVisit?
    var recentLocations: [CLLocation] = []
    var currentActivity: ActivityType = .unknown
    
    // Tracking metrics
    var totalUpdatesReceived = 0
    var lastUpdateTime: Date?
    var batteryImpact: BatteryImpact = .low
    
    // Configuration
    var configuration: TrackingConfiguration
    
    // Core Location
    private let locationManager = CLLocationManager()
    private var visitManager: CLLocationManager?
    
    // Place resolution
    private let placeResolver: PlaceResolving
    private let batchGeocoder: BatchGeocoder
    
    // Data persistence
    private var modelContext: ModelContext?
    
    // Battery monitoring
    private let batteryMonitor = BatteryMonitor()
    
    // Deduplication
    private let deduplicator: LocationDeduplicator
    
    // Activity Recognition
    private let activityManager: ActivityRecognitionManager
    
    // Custom Location Names
    private let locationNameManager: LocationNameManager
    
    // Analytics
    private var sessionStartTime: Date?
    private var updateFrequencyTimer: Timer?
    
    init(configuration: TrackingConfiguration = TrackingConfiguration.journaling) {
        self.configuration = configuration
        
        let compositeResolver = CompositePlaceResolver(
            resolvers: [
                ResidentialAddressResolver(),  // Try residential addresses first
                EnhancedPlaceResolver(),       // Comprehensive POI resolver
                MapKitPlaceResolver(),         // POI-only resolver
                ModernGeocoder()               // Final fallback
            ],
            useCloudServices: configuration.useCloudPlaceResolution
        )
        
        self.placeResolver = compositeResolver
        self.batchGeocoder = BatchGeocoder(placeResolver: compositeResolver)
        self.deduplicator = LocationDeduplicator(configuration: configuration)
        self.activityManager = ActivityRecognitionManager()
        self.locationNameManager = LocationNameManager()
        
        super.init()
        setupLocationManager()
        setupActivityRecognition()
        
        // Automatically start tracking when initialized
        requestLocationPermissionsAndStartTracking()
    }
    
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = configuration.desiredAccuracy
        locationManager.distanceFilter = configuration.distanceFilter
        locationManager.activityType = configuration.activityType
        
        // Only set background updates if the app has the capability
        // This requires "Location updates" background mode in Info.plist
        if configuration.allowsBackgroundUpdates {
            // Wrap in availability check to prevent crashes
            let backgroundModes = Bundle.main.infoDictionary?["UIBackgroundModes"] as? [String] ?? []
            if backgroundModes.contains("location") {
                locationManager.allowsBackgroundLocationUpdates = true
            } else {
                print("Warning: Background location updates requested but not enabled in Info.plist")
                configuration.allowsBackgroundUpdates = false
            }
        }
        
        locationManager.pausesLocationUpdatesAutomatically = configuration.pausesLocationUpdatesAutomatically
        locationManager.showsBackgroundLocationIndicator = configuration.showsBackgroundLocationIndicator
        
        // Setup visit monitoring if enabled
        if configuration.visitMonitoringEnabled {
            visitManager = CLLocationManager()
            visitManager?.delegate = self
        }
    }
    
    private func setupActivityRecognition() {
        // Set up activity recognition callback
        activityManager.onActivityChanged = { [weak self] activity, confidence in
            guard let self = self else { return }
            
            // Update current activity
            self.currentActivity = activity
            
            // Only adapt if adaptive power mode is enabled
            guard self.configuration.adaptivePowerMode else { return }
            
            // Get recommended settings for the activity
            let (accuracy, distanceFilter) = self.activityManager.recommendedSettings(for: activity)
            
            // Apply adaptive settings
            self.applyAdaptiveSettings(accuracy: accuracy, distanceFilter: distanceFilter)
            
            // Log the change
            print("Activity changed to \(activity.rawValue) with \(confidence.description) confidence")
            print("Adjusted accuracy: \(accuracy), distance filter: \(distanceFilter)")
        }
    }
    
    private func applyAdaptiveSettings(accuracy: CLLocationAccuracy, distanceFilter: CLLocationDistance) {
        // Only adjust if significantly different
        let accuracyChanged = abs(locationManager.desiredAccuracy - accuracy) > 0.1
        let filterChanged = abs(locationManager.distanceFilter - distanceFilter) > 5
        
        if accuracyChanged || filterChanged {
            locationManager.desiredAccuracy = accuracy
            locationManager.distanceFilter = distanceFilter
            
            // Update configuration to reflect current settings
            configuration.desiredAccuracy = accuracy
            configuration.distanceFilter = distanceFilter
        }
    }
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
        locationNameManager.setModelContext(context)
        locationNameManager.configuration = configuration
    }
    
    private func requestLocationPermissionsAndStartTracking() {
        // Check current authorization status
        authorizationStatus = locationManager.authorizationStatus
        
        switch authorizationStatus {
        case .notDetermined:
            // Request permission - will start tracking in delegate callback
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            // Already authorized, start tracking immediately
            if CLLocationManager.locationServicesEnabled() {
                startTracking()
            }
        case .denied, .restricted:
            print("Location access denied. Please enable in Settings.")
        @unknown default:
            break
        }
    }
    
    func startTracking() {
        // Check current authorization status first
        switch authorizationStatus {
        case .notDetermined:
            // Request permission - will handle in delegate callback
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            // Already authorized, start tracking
            if CLLocationManager.locationServicesEnabled() {
                beginLocationUpdates()
            } else {
                print("Location services are not enabled")
            }
        default:
            print("Location authorization denied")
        }
    }
    
    func stopTracking() {
        locationManager.stopUpdatingLocation()
        locationManager.stopMonitoringSignificantLocationChanges()
        visitManager?.stopMonitoringVisits()
        activityManager.stopMonitoring()
        
        isTracking = false
        sessionStartTime = nil
        updateFrequencyTimer?.invalidate()
        
        // End active visit if any
        if let visit = activeVisit {
            visit.departureDate = Date()
            activeVisit = nil
        }
    }
    
    private func beginLocationUpdates() {
        isTracking = true
        sessionStartTime = Date()
        
        // Start activity monitoring if permission is available
        // Note: Motion permission will be requested on first use
        if configuration.adaptivePowerMode {
            activityManager.startMonitoring()
        }
        
        // Track session start
        AnalyticsManager.shared.track(.sessionStarted(config: configuration.name))
        
        switch configuration.trackingMode {
        case .continuous:
            locationManager.startUpdatingLocation()
        case .adaptive:
            startAdaptiveTracking()
        case .visitsOnly:
            visitManager?.startMonitoringVisits()
        case .manual:
            // User will trigger updates manually
            break
        }
        
        if configuration.significantLocationChangesEnabled {
            locationManager.startMonitoringSignificantLocationChanges()
        }
        
        // Start update frequency monitoring
        updateFrequencyTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Task { @MainActor in
                self.calculateUpdateFrequency()
            }
        }
    }
    
    private func startAdaptiveTracking() {
        // Start with continuous tracking
        locationManager.startUpdatingLocation()
        
        // Monitor battery and motion to adapt
        batteryMonitor.startMonitoring { [weak self] level, state in
            self?.adaptTrackingToBattery(level: level, state: state)
        }
    }
    
    private func adaptTrackingToBattery(level: Float, state: BatteryState) {
        guard configuration.adaptivePowerMode else { return }
        
        if level < configuration.criticalBatteryThreshold {
            // Switch to visits only
            locationManager.stopUpdatingLocation()
            visitManager?.startMonitoringVisits()
            batteryImpact = .critical
        } else if level < configuration.lowBatteryThreshold {
            // Reduce accuracy
            locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            locationManager.distanceFilter = 50.0
            batteryImpact = .high
        } else {
            // Normal operation
            locationManager.desiredAccuracy = configuration.desiredAccuracy
            locationManager.distanceFilter = configuration.distanceFilter
            batteryImpact = .low
        }
    }
    
    private func calculateUpdateFrequency() {
        let recentCount = recentLocations.filter { 
            Date().timeIntervalSince($0.timestamp) < 60 
        }.count
        
        // Adjust based on frequency
        if recentCount > 60 && configuration.adaptivePowerMode {
            // Too frequent, increase distance filter
            locationManager.distanceFilter = min(configuration.distanceFilter * 1.5, 100)
        } else if recentCount < 10 && configuration.adaptivePowerMode {
            // Too infrequent, decrease distance filter
            locationManager.distanceFilter = max(configuration.distanceFilter * 0.8, 5)
        }
    }
    
    // Manual update trigger
    func requestLocationUpdate() {
        locationManager.requestLocation()
    }
    
    // Manual location logging
    func logCurrentLocation() async {
        guard let location = currentLocation else {
            print("No current location available")
            return
        }
        
        // Create a visit at the current location
        let visit = LocationVisit(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            horizontalAccuracy: location.horizontalAccuracy,
            arrivalDate: Date(),
            placeName: "Manual Location"
        )
        
        // Mark it as completed immediately with 0 duration
        visit.departureDate = Date()
        
        // Resolve place name using batch geocoder (with caching)
        print("Resolving place for coordinate: \(location.coordinate.latitude), \(location.coordinate.longitude)")
        if let place = try? await batchGeocoder.resolvePlace(for: location.coordinate) {
            visit.placeName = place.name
            visit.placeCategory = place.category
            visit.confidence = place.confidence
            visit.address = place.address
            visit.placeResolutionMethod = place.resolutionMethod
            visit.isCloudResolved = place.isCloudResolved
            print("Place resolved: \(place.name), Address: \(place.address ?? "No address")")
        } else {
            // Fallback to coordinate-based name
            visit.placeName = String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
            visit.confidence = .low
            print("Place resolution failed, using coordinates")
        }
        
        // Save metadata
        visit.trackingMode = "Manual"
        visit.batteryLevel = UIDevice.current.batteryLevel
        visit.altitude = location.altitude
        visit.speed = location.speed
        visit.course = location.course
        
        // Save to database
        modelContext?.insert(visit)
        try? modelContext?.save()
        
        print("Manually logged location: \(visit.placeName)")
    }
    
    // Visit detection helpers
    private func detectVisit(from locations: [CLLocation]) async {
        guard locations.count >= 3 else { return }
        
        // Simple visit detection: if user stays within radius for minimum duration
        let firstLocation = locations.first!
        let lastLocation = locations.last!
        let timeSpan = lastLocation.timestamp.timeIntervalSince(firstLocation.timestamp)
        
        guard timeSpan >= configuration.minimumVisitDuration else { return }
        
        // Check if all locations are within visit radius
        let center = calculateCenter(of: locations)
        let allWithinRadius = locations.allSatisfy { location in
            location.distance(from: CLLocation(latitude: center.latitude, longitude: center.longitude)) <= configuration.placeResolutionRadius
        }
        
        if allWithinRadius {
            // Create or update visit
            await createOrUpdateVisit(at: center, from: locations)
        }
    }
    
    private func calculateCenter(of locations: [CLLocation]) -> CLLocationCoordinate2D {
        let totalLat = locations.reduce(0.0) { $0 + $1.coordinate.latitude }
        let totalLon = locations.reduce(0.0) { $0 + $1.coordinate.longitude }
        return CLLocationCoordinate2D(
            latitude: totalLat / Double(locations.count),
            longitude: totalLon / Double(locations.count)
        )
    }
    
    private func createOrUpdateVisit(at coordinate: CLLocationCoordinate2D, from locations: [CLLocation]) async {
        // End previous visit if exists
        if let currentVisit = activeVisit {
            currentVisit.departureDate = locations.first!.timestamp
            activeVisit = nil
        }
        
        // Avoid creating duplicate visits for the same location
        let recentThreshold = Date().addingTimeInterval(-300) // 5 minutes
        let lat = coordinate.latitude
        let lon = coordinate.longitude
        let tolerance = 0.0001
        
        if let lastVisit = try? modelContext?.fetch(
            FetchDescriptor<LocationVisit>(
                predicate: #Predicate { visit in
                    visit.arrivalDate > recentThreshold &&
                    visit.latitude > (lat - tolerance) &&
                    visit.latitude < (lat + tolerance) &&
                    visit.longitude > (lon - tolerance) &&
                    visit.longitude < (lon + tolerance)
                },
                sortBy: [SortDescriptor(\.arrivalDate, order: .reverse)]
            )
        ).first {
            // Update existing visit instead of creating new one
            return
        }
        
        // Create new visit
        let visit = LocationVisit(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            horizontalAccuracy: locations.map(\.horizontalAccuracy).min() ?? 0,
            arrivalDate: locations.first!.timestamp
        )
        
        // Check for custom name first
        if let customName = locationNameManager.customName(for: coordinate) {
            visit.placeName = customName.name
            visit.hasCustomName = true
            
            // Still resolve the place for additional info but store as original
            if let place = try? await placeResolver.resolvePlace(for: coordinate) {
                visit.originalPlaceName = place.name
                visit.placeCategory = place.category
                visit.confidence = place.confidence
                visit.address = place.address
                visit.placeResolutionMethod = place.resolutionMethod
                visit.isCloudResolved = place.isCloudResolved
            }
        } else {
            // Resolve place name normally
            if let place = try? await placeResolver.resolvePlace(for: coordinate) {
                visit.placeName = place.name
                visit.placeCategory = place.category
                visit.confidence = place.confidence
                visit.address = place.address
                visit.placeResolutionMethod = place.resolutionMethod
                visit.isCloudResolved = place.isCloudResolved
            }
        }
        
        // Save additional metadata
        visit.trackingMode = configuration.trackingMode.rawValue
        visit.batteryLevel = UIDevice.current.batteryLevel
        
        // Save activity information
        visit.activityType = currentActivity.rawValue
        visit.activityConfidence = activityManager.confidence.description
        
        activeVisit = visit
        modelContext?.insert(visit)
        
        // Save context
        try? modelContext?.save()
    }
}

// MARK: - CLLocationManagerDelegate
extension LocationTrackingService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            authorizationStatus = manager.authorizationStatus
            
            switch authorizationStatus {
            case .authorizedAlways, .authorizedWhenInUse:
                // Automatically start tracking when permission is granted
                if !isTracking {
                    startTracking()
                }
            case .denied, .restricted:
                print("Location access denied. Please enable in Settings.")
            case .notDetermined:
                // Will request permission
                break
            @unknown default:
                break
            }
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        
        Task { @MainActor in
            // Apply deduplication
            guard deduplicator.shouldRecordLocation(location) else {
                if configuration.debugLoggingEnabled {
                    print("Location update skipped (too close/recent): \(location.coordinate.latitude), \(location.coordinate.longitude)")
                }
                AnalyticsManager.shared.track(.locationUpdateSkipped(reason: "deduplication"))
                return
            }
            
            currentLocation = location
            currentAccuracy = location.horizontalAccuracy
            lastUpdateTime = Date()
            totalUpdatesReceived += 1
            
            // Keep recent locations for analysis
            recentLocations.append(location)
            if recentLocations.count > 100 {
                recentLocations.removeFirst(recentLocations.count - 100)
            }
            
            // Detect visits in adaptive mode
            if configuration.trackingMode == .adaptive {
                await detectVisit(from: Array(recentLocations.suffix(10)))
            }
            
            // Log for debugging
            if configuration.debugLoggingEnabled {
                print("Location update: \(location.coordinate.latitude), \(location.coordinate.longitude) ±\(location.horizontalAccuracy)m")
            }
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        // Handle visit detection from CLVisit
        Task { @MainActor in
            let coordinate = visit.coordinate
            let visit = LocationVisit(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                horizontalAccuracy: visit.horizontalAccuracy,
                arrivalDate: visit.arrivalDate
            )
            
            if let place = try? await placeResolver.resolvePlace(for: coordinate) {
                visit.placeName = place.name
                visit.placeCategory = place.category
                visit.confidence = place.confidence
                visit.address = place.address
            }
            
            visit.departureDate = visit.departureDate
            modelContext?.insert(visit)
            try? modelContext?.save()
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location manager error: \(error)")
    }
}

// MARK: - Supporting Types
enum BatteryImpact {
    case low, medium, high, critical
    
    var label: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .critical: return "Critical"
        }
    }
    
    var estimatedDrain: Double {
        switch self {
        case .low: return 2.0
        case .medium: return 3.5
        case .high: return 5.0
        case .critical: return 7.0
        }
    }
}