//
//  GeofenceManager.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import CoreLocation
import SwiftData
import UserNotifications
import Combine

class GeofenceManager: NSObject, ObservableObject {
    private let locationManager = CLLocationManager()
    private var modelContext: ModelContext?
    
    // Current state
    var monitoredRegions: Set<CLRegion> {
        locationManager.monitoredRegions
    }
    
    @Published var isMonitoring = false
    private var entryTimestamps: [String: Date] = [:] // Track entry times for dwell time
    
    override init() {
        super.init()
        locationManager.delegate = self
        requestNotificationPermissions()
    }
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }
    
    // MARK: - Geofence Management
    
    func startMonitoring(geofence: Geofence) {
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            print("Geofencing not available on this device")
            return
        }
        
        guard locationManager.authorizationStatus == .authorizedAlways else {
            print("Need 'Always' location permission for geofencing")
            return
        }
        
        // iOS limits to 20 regions
        if monitoredRegions.count >= 20 {
            print("Maximum number of geofences reached")
            return
        }
        
        let region = geofence.clCircularRegion
        locationManager.startMonitoring(for: region)
        
        // Request initial state
        locationManager.requestState(for: region)
        
        isMonitoring = true
        print("Started monitoring geofence: \(geofence.name)")
    }
    
    func stopMonitoring(geofence: Geofence) {
        if let region = monitoredRegions.first(where: { $0.identifier == geofence.id.uuidString }) {
            locationManager.stopMonitoring(for: region)
            print("Stopped monitoring geofence: \(geofence.name)")
        }
    }
    
    func stopAllMonitoring() {
        for region in monitoredRegions {
            locationManager.stopMonitoring(for: region)
        }
        isMonitoring = false
    }
    
    func refreshGeofences() {
        guard let modelContext = modelContext else { return }
        
        // Stop monitoring all current regions
        stopAllMonitoring()
        
        // Fetch active geofences
        let descriptor = FetchDescriptor<Geofence>(
            predicate: #Predicate { $0.isActive == true }
        )
        
        do {
            let geofences = try modelContext.fetch(descriptor)
            
            // Start monitoring active geofences (up to 20)
            for geofence in geofences.prefix(20) {
                startMonitoring(geofence: geofence)
            }
        } catch {
            print("Failed to fetch geofences: \(error)")
        }
    }
    
    // MARK: - Quick Setup
    
    func setupHomeGeofence(at coordinate: CLLocationCoordinate2D) {
        guard let modelContext = modelContext else { return }
        
        let home = Geofence.home(at: coordinate)
        modelContext.insert(home)
        
        do {
            try modelContext.save()
            startMonitoring(geofence: home)
        } catch {
            print("Failed to save home geofence: \(error)")
        }
    }
    
    func setupWorkGeofence(at coordinate: CLLocationCoordinate2D) {
        guard let modelContext = modelContext else { return }
        
        let work = Geofence.work(at: coordinate)
        modelContext.insert(work)
        
        do {
            try modelContext.save()
            startMonitoring(geofence: work)
        } catch {
            print("Failed to save work geofence: \(error)")
        }
    }
    
    func detectSignificantLocations(from visits: [LocationVisit]) -> [(location: CLLocationCoordinate2D, visits: Int, name: String)] {
        // Group visits by proximity
        let threshold = 100.0 // meters
        var clusters: [(center: CLLocationCoordinate2D, visits: [LocationVisit])] = []
        
        for visit in visits {
            let visitLocation = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
            var addedToCluster = false
            
            for i in 0..<clusters.count {
                let clusterLocation = CLLocation(
                    latitude: clusters[i].center.latitude,
                    longitude: clusters[i].center.longitude
                )
                
                if visitLocation.distance(from: clusterLocation) <= threshold {
                    clusters[i].visits.append(visit)
                    // Update cluster center
                    let allLats = clusters[i].visits.map { $0.latitude } + [visit.latitude]
                    let allLons = clusters[i].visits.map { $0.longitude } + [visit.longitude]
                    clusters[i].center = CLLocationCoordinate2D(
                        latitude: allLats.reduce(0, +) / Double(allLats.count),
                        longitude: allLons.reduce(0, +) / Double(allLons.count)
                    )
                    addedToCluster = true
                    break
                }
            }
            
            if !addedToCluster {
                clusters.append((visit.coordinate, [visit]))
            }
        }
        
        // Sort by visit count and return top locations
        return clusters
            .filter { $0.visits.count >= 5 } // At least 5 visits
            .sorted { $0.visits.count > $1.visits.count }
            .prefix(10)
            .map { cluster in
                let mostCommonPlace = cluster.visits
                    .map { $0.placeName }
                    .reduce(into: [:]) { counts, place in counts[place, default: 0] += 1 }
                    .max { $0.value < $1.value }?.key ?? "Location"
                
                return (cluster.center, cluster.visits.count, mostCommonPlace)
            }
    }
    
    // MARK: - Notifications
    
    private func requestNotificationPermissions() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                print("Notification permissions granted")
            }
        }
    }
    
    private func sendNotification(title: String, body: String, geofenceId: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = "GEOFENCE"
        content.userInfo = ["geofenceId": geofenceId]
        
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil // Immediate delivery
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Failed to send notification: \(error)")
            }
        }
    }
}

// MARK: - CLLocationManagerDelegate
extension GeofenceManager: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard let _ = region as? CLCircularRegion,
              let modelContext = modelContext else { return }
        
        // Record entry time for dwell time calculation
        entryTimestamps[region.identifier] = Date()
        
        // Find the geofence
        let regionId = region.identifier
        let descriptor = FetchDescriptor<Geofence>(
            predicate: #Predicate { geofence in
                geofence.id.uuidString == regionId
            }
        )
        
        do {
            if let geofence = try modelContext.fetch(descriptor).first {
                print("Entered geofence: \(geofence.name)")
                
                // Check dwell time requirement
                DispatchQueue.main.asyncAfter(deadline: .now() + geofence.minimumDwellTime) { [weak self] in
                    // Verify still in region
                    if self?.entryTimestamps[region.identifier] != nil {
                        // Update geofence stats
                        geofence.lastTriggered = Date()
                        geofence.triggerCount += 1
                        try? modelContext.save()
                        
                        // Send notification if enabled
                        if geofence.notifyOnEntry {
                            let message = geofence.entryMessage ?? "Entered \(geofence.name)"
                            self?.sendNotification(
                                title: "Location Alert",
                                body: message,
                                geofenceId: geofence.id.uuidString
                            )
                        }
                        
                        // Track analytics
                        AnalyticsManager.shared.track(.geofenceTriggered(
                            name: geofence.name,
                            event: "entry"
                        ))
                    }
                }
            }
        } catch {
            print("Failed to fetch geofence: \(error)")
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard let _ = region as? CLCircularRegion,
              let modelContext = modelContext else { return }
        
        // Clear entry timestamp
        entryTimestamps.removeValue(forKey: region.identifier)
        
        // Find the geofence
        let regionId = region.identifier
        let descriptor = FetchDescriptor<Geofence>(
            predicate: #Predicate { geofence in
                geofence.id.uuidString == regionId
            }
        )
        
        do {
            if let geofence = try modelContext.fetch(descriptor).first {
                print("Exited geofence: \(geofence.name)")
                
                // Update geofence stats
                geofence.lastTriggered = Date()
                try? modelContext.save()
                
                // Send notification if enabled
                if geofence.notifyOnExit {
                    let message = geofence.exitMessage ?? "Left \(geofence.name)"
                    sendNotification(
                        title: "Location Alert",
                        body: message,
                        geofenceId: geofence.id.uuidString
                    )
                }
                
                // Track analytics
                AnalyticsManager.shared.track(.geofenceTriggered(
                    name: geofence.name,
                    event: "exit"
                ))
            }
        } catch {
            print("Failed to fetch geofence: \(error)")
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        switch state {
        case .inside:
            print("Currently inside region: \(region.identifier)")
            // Don't trigger entry notification for initial state
        case .outside:
            print("Currently outside region: \(region.identifier)")
        case .unknown:
            print("Unknown state for region: \(region.identifier)")
        }
    }
    
    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        print("Monitoring failed for region: \(region?.identifier ?? "unknown") - \(error)")
    }
}