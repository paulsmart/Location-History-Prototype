//
//  TimelineListItem.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import CoreLocation

struct TimelineListItem: View {
    let visit: LocationVisit
    var isActive: Bool = false
    let onMenuTap: () -> Void
    let onConfirmPlace: () -> Void
    let onEditPlace: () -> Void
    
    @State private var showingPlacePicker = false
    @State private var showingUpdateAllAlert = false
    @State private var pendingPlaceName: String?
    @Environment(\.modelContext) private var modelContext
    
    private var isHome: Bool {
        visit.placeName.lowercased() == "home"
    }
    
    private var isWork: Bool {
        visit.placeName.lowercased() == "work"
    }
    
    private var isCustomPlace: Bool {
        // Home, Work, or other user-defined nicknames
        visit.hasCustomName || isHome || isWork
    }
    
    private var placeIcon: (icon: String, color: Color) {
        PlaceCategoryIcon.icon(for: visit.placeName, category: visit.placeCategory)
    }
    
    private var showSuggestionPills: Bool {
        (visit.confidence == .low || visit.confidence == .medium) && !visit.hasCustomName
    }
    
    private var placeNameDisplay: String {
        // Google Maps Timeline format rules:
        // 1. If it's a street address (starts with number), show just the street part
        // 2. If it's a POI name, show the name
        // 3. If it's Home/Work, show that
        // 4. Add "?" suffix only for low-confidence POI names (not addresses)
        
        let isStreetAddress = visit.placeName.first?.isNumber ?? false
        
        if isStreetAddress {
            // For street addresses, just show the street part (no city/state)
            // E.g., "123 Main St" instead of "123 Main St, Provo, UT 84604"
            if let streetOnly = visit.placeName.components(separatedBy: ",").first {
                return streetOnly.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return visit.placeName
        } else if visit.confidence == .low && !visit.hasCustomName {
            // Low confidence POI name - add question mark
            return "\(visit.placeName)?"
        } else {
            // High confidence POI or custom name - show as is
            return visit.placeName
        }
    }
    
    private var addressDisplay: String? {
        // Address line formatting rules:
        // 1. Street address as name - show FULL address below
        // 2. POI with address - show FULL address below  
        // 3. Custom places (Home/Work) - show FULL address below
        // 4. No address available - show nothing
        
        // Always show full address if available
        return visit.address
    }
    
    private var timeDisplay: String {
        if isActive {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Arrived at \(formatter.string(from: visit.arrivalDate))"
        } else if let departure = visit.departureDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "\(formatter.string(from: visit.arrivalDate)) – \(formatter.string(from: departure))"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Left at \(formatter.string(from: visit.arrivalDate))"
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                // Icon with category-specific symbol
                ZStack {
                    Circle()
                        .fill(placeIcon.color.opacity(0.15))
                        .frame(width: 40, height: 40)
                    
                    Image(systemName: placeIcon.icon)
                        .font(.system(size: 18))
                        .foregroundColor(placeIcon.color)
                }
                
                // Content
                VStack(alignment: .leading, spacing: 4) {
                    // Place name with edit button
                    HStack(spacing: 8) {
                        Text(placeNameDisplay)
                            .font(.system(size: 16))
                            .foregroundColor(.primary)
                        
                        // Edit button for all visits
                        Button(action: { 
                            print("📝 Edit button tapped for visit: \(visit.placeName)")
                            showingPlacePicker = true 
                        }) {
                            Image(systemName: "pencil")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                                .padding(4)
                                .background(Circle().fill(Color(.systemGray6)))
                        }
                    }
                    
                    // Address display (follows Google Maps format)
                    if let address = addressDisplay {
                        Text(address)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    // Time range
                    Text(timeDisplay)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Menu button
                Button(action: onMenuTap) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            // Suggestion pills for low/medium confidence
            if showSuggestionPills {
                PlaceSuggestionPills(
                    visit: visit,
                    onConfirm: {
                        confirmCurrentPlace()
                    },
                    onSelectPlace: { placeName in
                        selectPlace(placeName)
                    },
                    onShowMore: {
                        showingPlacePicker = true
                    }
                )
                .padding(.bottom, 8)
            }
        }
        .contentShape(Rectangle())
        .sheet(isPresented: $showingPlacePicker) {
            PlacePickerSheet(visit: visit)
        }
        .alert("Update All Visits?", isPresented: $showingUpdateAllAlert) {
            Button("This Visit Only") {
                applyPlaceSelection(updateAll: false)
            }
            Button("All Visits Here") {
                applyPlaceSelection(updateAll: true)
            }
            Button("Cancel", role: .cancel) {
                pendingPlaceName = nil
            }
        } message: {
            Text("Would you like to update the name for all visits to this location, or just this one?")
        }
    }
    
    private func confirmCurrentPlace() {
        visit.confidence = .high
        do {
            try modelContext.save()
        } catch {
            print("Failed to confirm place: \(error)")
        }
    }
    
    private func selectPlace(_ placeName: String) {
        pendingPlaceName = placeName
        showingUpdateAllAlert = true
    }
    
    private func applyPlaceSelection(updateAll: Bool) {
        guard let placeName = pendingPlaceName else { return }
        
        if updateAll {
            // Use LocationNameManager to update all visits at this location
            let nameManager = LocationNameManager()
            nameManager.setModelContext(modelContext)
            nameManager.configuration = TrackingConfiguration()
            
            // Set custom name for the location which will update all visits
            nameManager.setCustomName(placeName, for: visit.coordinate, radius: 100)
            
            // Also update confidence for this visit
            visit.confidence = .high
        } else {
            // Update only this visit
            visit.placeName = placeName
            visit.confidence = .high
            
            // Check if this is a nickname
            let customNames = try? modelContext.fetch(FetchDescriptor<CustomLocationName>())
            if let customNames = customNames {
                for custom in customNames {
                    if custom.name == placeName {
                        visit.hasCustomName = true
                        break
                    }
                }
            }
        }
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to select place: \(error)")
        }
    }
}