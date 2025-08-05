//
//  CustomLocationName.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import SwiftData
import CoreLocation
import Combine

@Model
final class CustomLocationName {
    var id: UUID
    var name: String
    var latitude: Double
    var longitude: Double
    var radius: Double // meters
    var createdAt: Date
    var updatedAt: Date
    
    // Optional fields
    var notes: String?
    var category: VisitCategory?
    var isPrimary: Bool // Use this name over geocoded names
    
    init(name: String, latitude: Double, longitude: Double, radius: Double = 50.0) {
        self.id = UUID()
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.radius = radius
        self.createdAt = Date()
        self.updatedAt = Date()
        self.isPrimary = true
    }
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    // Check if a location matches this custom name
    func matches(coordinate: CLLocationCoordinate2D) -> Bool {
        let location1 = CLLocation(latitude: latitude, longitude: longitude)
        let location2 = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return location1.distance(from: location2) <= radius
    }
}

// MARK: - Location Name Manager
@MainActor
class LocationNameManager {
    private var modelContext: ModelContext?
    var configuration: TrackingConfiguration?
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }
    
    // Find custom name for a coordinate
    func customName(for coordinate: CLLocationCoordinate2D) -> CustomLocationName? {
        guard let modelContext = modelContext else { return nil }
        
        let descriptor = FetchDescriptor<CustomLocationName>()
        
        do {
            let allNames = try modelContext.fetch(descriptor)
            
            // Find the closest matching location
            return allNames
                .filter { $0.matches(coordinate: coordinate) }
                .sorted { name1, name2 in
                    let loc1 = CLLocation(latitude: name1.latitude, longitude: name1.longitude)
                    let loc2 = CLLocation(latitude: name2.latitude, longitude: name2.longitude)
                    let target = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    return loc1.distance(from: target) < loc2.distance(from: target)
                }
                .first
        } catch {
            print("Failed to fetch custom names: \(error)")
            return nil
        }
    }
    
    // Add or update custom name
    func setCustomName(_ name: String, for coordinate: CLLocationCoordinate2D, radius: Double? = nil) {
        guard let modelContext = modelContext else { return }
        let effectiveRadius = radius ?? configuration?.customLocationRadius ?? 50.0
        
        // Check if we already have a custom name for this location
        if let existing = customName(for: coordinate) {
            existing.name = name
            existing.updatedAt = Date()
        } else {
            // Create new custom name
            let customName = CustomLocationName(
                name: name,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                radius: effectiveRadius
            )
            modelContext.insert(customName)
        }
        
        do {
            try modelContext.save()
            
            // Update all visits at this location
            updateVisitsWithCustomName(name, at: coordinate, radius: effectiveRadius)
        } catch {
            print("Failed to save custom name: \(error)")
        }
    }
    
    // Update all visits that match this location
    private func updateVisitsWithCustomName(_ name: String, at coordinate: CLLocationCoordinate2D, radius: Double) {
        guard let modelContext = modelContext else { return }
        
        let descriptor = FetchDescriptor<LocationVisit>()
        
        do {
            let visits = try modelContext.fetch(descriptor)
            
            for visit in visits {
                let visitLocation = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
                let targetLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                
                if visitLocation.distance(from: targetLocation) <= radius {
                    // Store original place name if not already stored
                    if visit.originalPlaceName == nil {
                        visit.originalPlaceName = visit.placeName
                    }
                    visit.placeName = name
                    visit.hasCustomName = true
                }
            }
            
            try modelContext.save()
        } catch {
            print("Failed to update visits: \(error)")
        }
    }
    
    // Get all custom location names
    func allCustomNames() -> [CustomLocationName] {
        guard let modelContext = modelContext else { return [] }
        
        let descriptor = FetchDescriptor<CustomLocationName>(
            sortBy: [SortDescriptor(\.name)]
        )
        
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            print("Failed to fetch custom names: \(error)")
            return []
        }
    }
    
    // Delete custom name and revert visits
    func deleteCustomName(_ customName: CustomLocationName) {
        guard let modelContext = modelContext else { return }
        
        // Revert visits to original names
        revertVisitsAtLocation(customName.coordinate, radius: customName.radius)
        
        // Delete the custom name
        modelContext.delete(customName)
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to delete custom name: \(error)")
        }
    }
    
    private func revertVisitsAtLocation(_ coordinate: CLLocationCoordinate2D, radius: Double) {
        guard let modelContext = modelContext else { return }
        
        let descriptor = FetchDescriptor<LocationVisit>()
        
        do {
            let visits = try modelContext.fetch(descriptor)
            
            for visit in visits {
                let visitLocation = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
                let targetLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                
                if visitLocation.distance(from: targetLocation) <= radius && visit.hasCustomName {
                    // Revert to original name
                    if let originalName = visit.originalPlaceName {
                        visit.placeName = originalName
                    }
                    visit.hasCustomName = false
                }
            }
            
            try modelContext.save()
        } catch {
            print("Failed to revert visits: \(error)")
        }
    }
}