//
//  DataMigrationService.swift
//  Location History
//
//  Created by Assistant on 12/19/24.
//

import SwiftUI
import SwiftData
import CoreLocation
import Combine

@MainActor
class DataMigrationService: ObservableObject {
    @Published var isProcessing = false
    @Published var progress: Double = 0
    @Published var statusMessage = ""
    @Published var resultsMessage = ""
    
    private var modelContext: ModelContext?
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }
    
    func performComprehensiveMigration() async {
        guard let modelContext = modelContext else {
            resultsMessage = "Error: No model context available"
            return
        }
        
        isProcessing = true
        progress = 0
        statusMessage = "Starting comprehensive data update..."
        resultsMessage = ""
        
        var totalUpdated = 0
        var totalProcessed = 0
        
        // Fetch all visits
        let descriptor = FetchDescriptor<LocationVisit>(
            sortBy: [SortDescriptor(\.arrivalDate, order: .reverse)]
        )
        
        guard let allVisits = try? modelContext.fetch(descriptor) else {
            resultsMessage = "Error: Could not fetch visits"
            isProcessing = false
            return
        }
        
        let totalVisits = allVisits.count
        statusMessage = "Processing \(totalVisits) visits..."
        
        for (index, visit) in allVisits.enumerated() {
            totalProcessed += 1
            progress = Double(index) / Double(totalVisits)
            
            var wasUpdated = false
            
            // 1. Fix "Set as Home" and "Set as Work" names
            if visit.placeName == "Set as Home" {
                visit.placeName = "Home"
                wasUpdated = true
            } else if visit.placeName == "Set as Work" {
                visit.placeName = "Work"
                wasUpdated = true
            }
            
            // 2. Fix addresses with "United States" or incomplete addresses
            if let address = visit.address {
                // Remove "United States" from addresses
                if address.contains("United States") {
                    visit.address = address
                        .replacingOccurrences(of: ", United States", with: "")
                        .replacingOccurrences(of: "United States", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    wasUpdated = true
                }
                
                // Check if address is incomplete (no street number)
                let hasStreetAddress = address.first?.isNumber ?? false || 
                                      address.contains(" St") || 
                                      address.contains(" Ave") || 
                                      address.contains(" Rd") ||
                                      address.contains(" Ln") || 
                                      address.contains(" Dr") ||
                                      address.contains(" Way") || 
                                      address.contains(" Blvd")
                
                if !hasStreetAddress && address.count < 20 {
                    // Re-resolve address
                    statusMessage = "Re-resolving address for \(visit.placeName)..."
                    if let newAddress = await resolveAddress(for: visit.coordinate) {
                        visit.address = newAddress
                        wasUpdated = true
                    }
                }
            } else {
                // No address at all - try to get one
                statusMessage = "Adding missing address for \(visit.placeName)..."
                if let newAddress = await resolveAddress(for: visit.coordinate) {
                    visit.address = newAddress
                    wasUpdated = true
                }
            }
            
            // 3. Re-resolve place names that are just street addresses
            let isStreetAddress = visit.placeName.first?.isNumber ?? false
            if isStreetAddress && !visit.hasCustomName {
                statusMessage = "Re-resolving place name for \(visit.placeName)..."
                
                let resolver = EnhancedPlaceResolver()
                if let resolvedPlace = try? await resolver.resolvePlace(for: visit.coordinate) {
                    // Only update if we found a POI name (not another address)
                    if !(resolvedPlace.name.first?.isNumber ?? false) && resolvedPlace.confidence == .high {
                        visit.placeName = resolvedPlace.name
                        visit.confidence = resolvedPlace.confidence
                        if let category = resolvedPlace.category {
                            visit.placeCategory = category
                        }
                        wasUpdated = true
                    }
                }
            }
            
            // 4. Add missing categories for known places
            if visit.placeCategory == nil || visit.placeCategory?.isEmpty == true {
                if let category = detectCategory(for: visit.placeName) {
                    visit.placeCategory = category
                    wasUpdated = true
                }
            }
            
            if wasUpdated {
                totalUpdated += 1
            }
            
            // Update status every 10 visits
            if index % 10 == 0 {
                statusMessage = "Processing visit \(index + 1) of \(totalVisits)..."
            }
        }
        
        // Save all changes
        statusMessage = "Saving changes..."
        do {
            try modelContext.save()
            resultsMessage = """
                ✅ Migration Complete!
                
                Processed: \(totalProcessed) visits
                Updated: \(totalUpdated) visits
                
                Applied fixes:
                • Converted "Set as Home/Work" to proper names
                • Removed "United States" from addresses
                • Re-resolved incomplete addresses
                • Updated street addresses to POI names
                • Added missing place categories
                """
        } catch {
            resultsMessage = "❌ Error saving changes: \(error.localizedDescription)"
        }
        
        progress = 1.0
        statusMessage = "Complete!"
        isProcessing = false
        
        // Reset the automatic migration flags so they don't interfere
        UserDefaults.standard.set(true, forKey: "hasReResolvedAddresses")
        UserDefaults.standard.set(true, forKey: "hasFixedIncompleteAddresses")
        UserDefaults.standard.set(true, forKey: "hasCleanedPlaceNames")
    }
    
    private func resolveAddress(for coordinate: CLLocationCoordinate2D) async -> String? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            if let placemark = placemarks.first {
                return formatAddress(from: placemark)
            }
        } catch {
            print("Failed to geocode: \(error)")
        }
        
        return nil
    }
    
    private func formatAddress(from placemark: CLPlacemark) -> String {
        var components: [String] = []
        
        // Street address
        if let number = placemark.subThoroughfare,
           let street = placemark.thoroughfare {
            components.append("\(number) \(street)")
        } else if let street = placemark.thoroughfare {
            components.append(street)
        }
        
        // City
        if let city = placemark.locality {
            components.append(city)
        }
        
        // State and ZIP
        var stateZip: [String] = []
        if let state = placemark.administrativeArea {
            stateZip.append(state)
        }
        if let zip = placemark.postalCode {
            stateZip.append(zip)
        }
        if !stateZip.isEmpty {
            components.append(stateZip.joined(separator: " "))
        }
        
        return components.joined(separator: ", ")
    }
    
    private func detectCategory(for placeName: String) -> String? {
        let nameLower = placeName.lowercased()
        
        // Common place types
        if nameLower.contains("restaurant") { return "restaurant" }
        if nameLower.contains("coffee") || nameLower.contains("cafe") { return "cafe" }
        if nameLower.contains("starbucks") { return "coffee_shop" }
        if nameLower.contains("church") { return "place_of_worship" }
        if nameLower.contains("temple") { return "place_of_worship" }
        if nameLower.contains("school") { return "school" }
        if nameLower.contains("hospital") { return "hospital" }
        if nameLower.contains("bank") { return "bank" }
        if nameLower.contains("hotel") { return "lodging" }
        if nameLower.contains("gym") || nameLower.contains("fitness") { return "gym" }
        if nameLower.contains("store") || nameLower.contains("market") { return "store" }
        if nameLower.contains("park") { return "park" }
        if nameLower.contains("gas") { return "gas_station" }
        if nameLower.contains("pharmacy") { return "pharmacy" }
        
        return nil
    }
    
    // Reset all migration flags for testing
    func resetMigrationFlags() {
        UserDefaults.standard.removeObject(forKey: "hasReResolvedAddresses")
        UserDefaults.standard.removeObject(forKey: "hasFixedIncompleteAddresses") 
        UserDefaults.standard.removeObject(forKey: "hasCleanedPlaceNames")
        resultsMessage = "Migration flags reset. Automatic migrations will run on next app launch."
    }
}