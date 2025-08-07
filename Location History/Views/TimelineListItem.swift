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
        visit.placeName.lowercased().contains("home")
    }
    
    private var showSuggestionPills: Bool {
        (visit.confidence == .low || visit.confidence == .medium) && !visit.hasCustomName
    }
    
    private var placeNameDisplay: String {
        if visit.confidence == .low && !visit.hasCustomName {
            return "Visited \(visit.placeName)?"
        } else {
            return visit.placeName
        }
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
                // Icon
                ZStack {
                    Circle()
                        .fill(isHome ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
                        .frame(width: 40, height: 40)
                    
                    Image(systemName: isHome ? "house.fill" : "mappin.circle.fill")
                        .font(.system(size: isHome ? 18 : 20))
                        .foregroundColor(isHome ? .blue : .gray)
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
                    
                    // Address if available and not home
                    if !isHome, let address = visit.address {
                        Text(address)
                            .font(.system(size: 14))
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