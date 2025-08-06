//
//  LocationDeduplicator.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation

class LocationDeduplicator {
    // Thresholds for considering locations as "same"
    private let distanceThreshold: CLLocationDistance
    private let timeThreshold: TimeInterval
    private let mergeTimeWindow: TimeInterval
    private let accuracyImprovement: Double = 0.8 // 20% better accuracy
    
    private var lastRecordedLocation: CLLocation?
    private var lastRecordedVisit: LocationVisit?
    
    init(configuration: TrackingConfiguration = TrackingConfiguration.journaling) {
        // Use configuration values for journaling-optimized deduplication
        self.distanceThreshold = configuration.customLocationRadius / 2 // Use half the custom radius
        self.timeThreshold = 600 // 10 minutes for journaling
        self.mergeTimeWindow = 1800 // 30 minutes merge window for journaling
    }
    
    func shouldRecordLocation(_ newLocation: CLLocation) -> Bool {
        guard let lastLocation = lastRecordedLocation else {
            lastRecordedLocation = newLocation
            return true
        }
        
        // Always record if accuracy is significantly better
        if newLocation.horizontalAccuracy < lastLocation.horizontalAccuracy * accuracyImprovement {
            lastRecordedLocation = newLocation
            return true
        }
        
        // Check distance moved
        let distance = newLocation.distance(from: lastLocation)
        let timeDiff = newLocation.timestamp.timeIntervalSince(lastLocation.timestamp)
        
        // Record if moved enough OR enough time passed
        if distance > distanceThreshold || timeDiff > timeThreshold {
            lastRecordedLocation = newLocation
            return true
        }
        
        return false
    }
    
    func shouldRecordVisit(_ newVisit: LocationVisit) -> Bool {
        guard let lastVisit = lastRecordedVisit else {
            lastRecordedVisit = newVisit
            return true
        }
        
        // Check if it's the same place
        let lastCoord = CLLocation(latitude: lastVisit.latitude, longitude: lastVisit.longitude)
        let newCoord = CLLocation(latitude: newVisit.latitude, longitude: newVisit.longitude)
        let distance = newCoord.distance(from: lastCoord)
        
        // If very close and recent, might be duplicate
        if distance < distanceThreshold {
            let timeSinceLastVisit = newVisit.arrivalDate.timeIntervalSince(lastVisit.departureDate ?? lastVisit.arrivalDate)
            
            // If we left and came back quickly, merge into one visit
            if timeSinceLastVisit < mergeTimeWindow {
                // Extend the previous visit instead
                lastVisit.departureDate = newVisit.departureDate ?? Date()
                return false
            }
        }
        
        lastRecordedVisit = newVisit
        return true
    }
    
    // Merge nearby visits that should be one
    func mergeNearbyVisits(_ visits: [LocationVisit]) -> [LocationVisit] {
        guard visits.count > 1 else { return visits }
        
        var mergedVisits: [LocationVisit] = []
        var currentVisit = visits[0]
        
        for i in 1..<visits.count {
            let nextVisit = visits[i]
            
            let currentCoord = CLLocation(latitude: currentVisit.latitude, longitude: currentVisit.longitude)
            let nextCoord = CLLocation(latitude: nextVisit.latitude, longitude: nextVisit.longitude)
            let distance = nextCoord.distance(from: currentCoord)
            
            // Check if should merge
            let timeBetween = nextVisit.arrivalDate.timeIntervalSince(currentVisit.departureDate ?? currentVisit.arrivalDate)
            
            if distance < distanceThreshold && timeBetween < mergeTimeWindow {
                // Merge visits
                currentVisit.departureDate = nextVisit.departureDate ?? nextVisit.arrivalDate
                
                // Keep better place name
                if currentVisit.confidence.rawValue < nextVisit.confidence.rawValue {
                    currentVisit.placeName = nextVisit.placeName
                    currentVisit.confidence = nextVisit.confidence
                    currentVisit.address = nextVisit.address
                }
            } else {
                // Different visit, save current and move to next
                mergedVisits.append(currentVisit)
                currentVisit = nextVisit
            }
        }
        
        // Don't forget the last visit
        mergedVisits.append(currentVisit)
        
        return mergedVisits
    }
}