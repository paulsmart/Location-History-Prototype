//
//  JournalDenseListRow.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import CoreLocation

struct JournalDenseListRow: View {
    let visit: LocationVisit
    @State private var showingSuggestions = false
    @State private var nearbyPlaces: [String] = []
    @State private var isLoadingPlaces = false
    
    // Determine what to display based on confidence
    private var displayMode: DisplayMode {
        if !visit.placeName.isEmpty {
            let placeName = visit.placeName
            switch visit.confidence {
            case .high:
                return .confident(place: placeName)
            case .medium:
                return .uncertain(place: placeName, address: visit.address)
            case .low:
                if let address = visit.address, !address.isEmpty {
                    return .suggestions(address: address)
                } else {
                    return .addressOnly(visit.address ?? "Unknown Location")
                }
            }
        } else {
            return .addressOnly(visit.address ?? "Unknown Location")
        }
    }
    
    private enum DisplayMode {
        case confident(place: String)
        case uncertain(place: String, address: String?)
        case suggestions(address: String)
        case addressOnly(String)
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Time column (fixed width)
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatTime(visit.arrivalDate))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primary)
                
                if let duration = visit.duration, duration > 60 {
                    Text(formatDuration(duration))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 65, alignment: .trailing)
            
            // Category icon
            let icon = PlaceCategoryIcon.icon(for: visit.placeName, category: visit.placeCategory)
            Image(systemName: icon.icon)
                .font(.system(size: 16))
                .foregroundColor(icon.color)
                .frame(width: 20)
            
            // Location information
            VStack(alignment: .leading, spacing: 4) {
                switch displayMode {
                case .confident(let place):
                    Text(place)
                        .font(.system(size: 16))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                case .uncertain(let place, let address):
                    HStack(spacing: 4) {
                        Text(place)
                            .font(.system(size: 16))
                            .foregroundColor(.primary)
                        Text("(?)")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    if let address = address {
                        Text(address)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                case .suggestions(let address):
                    Text(address)
                        .font(.system(size: 15))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    // Show suggestion chips if we have nearby places
                    if showingSuggestions {
                        if isLoadingPlaces {
                            HStack {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text("Finding nearby places...")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        } else if !nearbyPlaces.isEmpty {
                            PlaceSuggestionChips(
                                visit: visit,
                                suggestions: nearbyPlaces
                            )
                        }
                    }
                    
                case .addressOnly(let address):
                    Text(address)
                        .font(.system(size: 16))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
                
                // User memory if exists
                if let memory = visit.userMemory, !memory.isEmpty {
                    Text(memory)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .italic()
                }
            }
            
            Spacer()
            
            // Chevron for navigation
            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(.secondary.opacity(0.3))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onAppear {
            // Show suggestions for low confidence places
            if case .suggestions = displayMode {
                showingSuggestions = true
                Task {
                    await loadNearbyPlaces()
                }
            }
        }
    }
    
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        
        if hours > 0 {
            let remainingMinutes = minutes % 60
            if remainingMinutes == 0 {
                return "\(hours) hr"
            } else {
                return "\(hours)h \(remainingMinutes)m"
            }
        } else {
            return "\(minutes) min"
        }
    }
    
    private func loadNearbyPlaces() async {
        isLoadingPlaces = true
        
        // Use MultiServiceGeocoder to get nearby places
        let geocoder = MultiServiceGeocoder()
        let places = await geocoder.searchNearbyAll(
            coordinate: visit.coordinate,
            radius: 100 // 100 meters radius
        )
        
        // Extract unique place names, prioritizing high confidence matches
        var uniqueNames = Set<String>()
        var orderedNames: [String] = []
        
        // Sort by confidence and distance
        let sortedPlaces = places.sorted { 
            if $0.confidence != $1.confidence {
                return $0.confidence.rawValue > $1.confidence.rawValue
            }
            return $0.distance < $1.distance
        }
        
        for place in sortedPlaces {
            // Skip if it's the same as current place name or address
            if place.name == visit.placeName || place.name == visit.address {
                continue
            }
            
            // Add unique names
            if !uniqueNames.contains(place.name) {
                uniqueNames.insert(place.name)
                orderedNames.append(place.name)
            }
            
            // Limit to 3 suggestions
            if orderedNames.count >= 3 {
                break
            }
        }
        
        await MainActor.run {
            nearbyPlaces = orderedNames
            isLoadingPlaces = false
        }
    }
}

// Time gap indicator between visits
struct TimeGapIndicator: View {
    let duration: TimeInterval
    
    var body: some View {
        if duration > 1800 { // Show for gaps > 30 minutes
            HStack {
                Spacer()
                
                HStack(spacing: 8) {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: 0.5)
                        .frame(maxWidth: 50)
                    
                    Text(formatGapDuration(duration))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: 0.5)
                        .frame(maxWidth: 50)
                }
                
                Spacer()
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
        }
    }
    
    private func formatGapDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration / 3600)
        let minutes = Int((duration.truncatingRemainder(dividingBy: 3600)) / 60)
        
        if hours > 0 {
            if minutes > 0 {
                return "\(hours) hr \(minutes) min"
            } else {
                return "\(hours) hour\(hours == 1 ? "" : "s")"
            }
        } else {
            return "\(minutes) minutes"
        }
    }
}