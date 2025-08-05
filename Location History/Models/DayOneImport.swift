//
//  DayOneImport.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import CoreLocation
import SwiftData
import Combine

// MARK: - Day One Data Models
struct DayOneActivityItem: Codable {
    let uuid: String
    let timestamp: String
    let arrivalDate: String
    let departureDate: String?
    let horizontalAccuracy: Double
    let location: DayOneLocation
}

struct DayOneLocation: Codable {
    let latitude: Double
    let longitude: Double
    let placeName: String
    let localityName: String?
    let administrativeArea: String?
    let country: String?
    let timeZoneName: String?
    let region: DayOneRegion?
}

struct DayOneRegion: Codable {
    let center: DayOneCoordinate
    let identifier: String?
    let radius: Double
}

struct DayOneCoordinate: Codable {
    let latitude: Double
    let longitude: Double
}

// MARK: - Day One Importer
class DayOneImporter: ObservableObject {
    @Published var isImporting = false
    @Published var importProgress: Double = 0.0
    @Published var importedCount = 0
    @Published var skippedCount = 0
    @Published var errorCount = 0
    @Published var currentStatus = ""
    @Published var lastError: String?
    
    func importFromFile(at url: URL, into modelContext: ModelContext) async throws -> ImportResult {
        isImporting = true
        importProgress = 0.0
        importedCount = 0
        skippedCount = 0
        errorCount = 0
        lastError = nil
        currentStatus = "Reading file..."
        
        defer {
            isImporting = false
        }
        
        let activities: [DayOneActivityItem]
        
        do {
            // Read and parse the file
            print("Reading data from URL: \(url)")
            let data = try Data(contentsOf: url)
            print("Data size: \(data.count) bytes")
            
            let decoder = JSONDecoder()
            
            // Parse the array of activities
            print("Attempting to decode JSON...")
            activities = try decoder.decode([DayOneActivityItem].self, from: data)
            currentStatus = "Found \(activities.count) activities to import"
            print("Successfully decoded \(activities.count) activities")
        } catch DecodingError.keyNotFound(let key, let context) {
            throw ImportError.decodingError("Missing key '\(key.stringValue)' at: \(context.debugDescription)")
        } catch DecodingError.typeMismatch(let type, let context) {
            throw ImportError.decodingError("Type mismatch for type '\(type)' at: \(context.debugDescription)")
        } catch DecodingError.valueNotFound(let type, let context) {
            throw ImportError.decodingError("Value not found for type '\(type)' at: \(context.debugDescription)")
        } catch DecodingError.dataCorrupted(let context) {
            throw ImportError.decodingError("Data corrupted at: \(context.debugDescription)")
        } catch {
            throw ImportError.decodingError("Failed to decode: \(error.localizedDescription)")
        }
        
        // Process each activity
        let dateFormatter = ISO8601DateFormatter()
        let totalItems = Double(activities.count)
        
        for (index, activity) in activities.enumerated() {
            autoreleasepool {
                do {
                    // Update progress
                    importProgress = Double(index) / totalItems
                    currentStatus = "Importing \(index + 1) of \(activities.count)"
                    
                    // Check if this visit already exists (by UUID or similar time/location)
                    let existingVisit = checkForExistingVisit(
                        uuid: activity.uuid,
                        coordinate: CLLocationCoordinate2D(
                            latitude: activity.location.latitude,
                            longitude: activity.location.longitude
                        ),
                        arrivalDate: dateFormatter.date(from: activity.arrivalDate) ?? Date(),
                        in: modelContext
                    )
                    
                    if existingVisit != nil {
                        skippedCount += 1
                        return
                    }
                    
                    // Create new visit
                    let visit = LocationVisit(
                        latitude: activity.location.latitude,
                        longitude: activity.location.longitude,
                        horizontalAccuracy: activity.horizontalAccuracy,
                        arrivalDate: dateFormatter.date(from: activity.arrivalDate) ?? Date()
                    )
                    
                    // Set departure date if available
                    if let departureString = activity.departureDate {
                        visit.departureDate = dateFormatter.date(from: departureString)
                    }
                    
                    // Set place information
                    visit.placeName = activity.location.placeName
                    visit.dayOneUUID = activity.uuid
                    
                    // Build address from components
                    var addressComponents: [String] = []
                    if let locality = activity.location.localityName {
                        addressComponents.append(locality)
                    }
                    if let admin = activity.location.administrativeArea {
                        addressComponents.append(admin)
                    }
                    if let country = activity.location.country {
                        addressComponents.append(country)
                    }
                    if !addressComponents.isEmpty {
                        visit.address = addressComponents.joined(separator: ", ")
                    }
                    
                    // Set metadata
                    visit.confidence = .high // Day One data is typically high confidence
                    visit.isImported = true
                    visit.importSource = "Day One"
                    visit.importDate = Date()
                    
                    // Insert into context
                    modelContext.insert(visit)
                    importedCount += 1
                    
                    // Save periodically to avoid memory issues
                    if importedCount % 100 == 0 {
                        try modelContext.save()
                    }
                    
                } catch {
                    errorCount += 1
                    lastError = error.localizedDescription
                    print("Failed to import activity \(activity.uuid): \(error)")
                }
            }
        }
        
        // Final save
        try modelContext.save()
        
        importProgress = 1.0
        currentStatus = "Import complete"
        
        return ImportResult(
            totalItems: activities.count,
            imported: importedCount,
            skipped: skippedCount,
            errors: errorCount
        )
    }
    
    private func checkForExistingVisit(
        uuid: String,
        coordinate: CLLocationCoordinate2D,
        arrivalDate: Date,
        in modelContext: ModelContext
    ) -> LocationVisit? {
        // First check by Day One UUID
        let descriptor = FetchDescriptor<LocationVisit>(
            predicate: #Predicate { visit in
                visit.dayOneUUID == uuid
            }
        )
        
        if let existingVisit = try? modelContext.fetch(descriptor).first {
            return existingVisit
        }
        
        // Check for duplicate by time and location (within 5 minutes and 100m)
        let timeRange = arrivalDate.addingTimeInterval(-300)...arrivalDate.addingTimeInterval(300)
        let nearbyDescriptor = FetchDescriptor<LocationVisit>(
            predicate: #Predicate { visit in
                visit.arrivalDate >= timeRange.lowerBound &&
                visit.arrivalDate <= timeRange.upperBound
            }
        )
        
        if let nearbyVisits = try? modelContext.fetch(nearbyDescriptor) {
            for visit in nearbyVisits {
                let visitLocation = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
                let importLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                
                if visitLocation.distance(from: importLocation) < 100 {
                    return visit
                }
            }
        }
        
        return nil
    }
}

// MARK: - Import Result
struct ImportResult {
    let totalItems: Int
    let imported: Int
    let skipped: Int
    let errors: Int
    
    var summary: String {
        """
        Import Complete:
        • Total items: \(totalItems)
        • Imported: \(imported)
        • Skipped (duplicates): \(skipped)
        • Errors: \(errors)
        """
    }
}