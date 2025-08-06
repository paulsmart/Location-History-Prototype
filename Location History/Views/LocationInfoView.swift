//
//  LocationInfoView.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import SwiftUI
import CoreLocation

struct LocationInfoView: View {
    let visit: LocationVisit
    @State private var expandedSections: Set<String> = []
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Primary Place Name
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(visit.placeName)
                        .font(.headline)
                    
                    // Street Address (if different from place name)
                    if let address = visit.address, 
                       address != visit.placeName && 
                       !address.contains(visit.placeName) {
                        Text(address)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                
                Spacer()
                
                // Confidence Badge
                ConfidenceBadge(
                    confidence: visit.confidence,
                    trackingMode: visit.trackingMode
                )
            }
            
            // Location Details Grid - Only render if not expanded
            if !expandedSections.contains("details") {
                LazyVGrid(columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ], spacing: 8) {
                // Coordinates
                LocationDetailCard(
                    title: "Coordinates",
                    systemImage: "location.circle",
                    content: {
                        Text(formatCoordinates(visit.coordinate))
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                )
                
                // Accuracy
                LocationDetailCard(
                    title: "Accuracy",
                    systemImage: "dot.radiowaves.left.and.right",
                    content: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("±\(Int(visit.horizontalAccuracy))m")
                                .font(.caption)
                                .fontWeight(.medium)
                            Text(accuracyDescription(visit.horizontalAccuracy))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                )
                
                // POI/Landmark (if available)
                if let category = visit.placeCategory {
                    LocationDetailCard(
                        title: "Type",
                        systemImage: iconForCategory(category),
                        content: {
                            Text(formatCategory(category))
                                .font(.caption)
                                .lineLimit(2)
                        }
                    )
                }
                
                // Resolution Method
                if let method = visit.placeResolutionMethod {
                    LocationDetailCard(
                        title: "Source",
                        systemImage: visit.isCloudResolved ? "cloud" : "location",
                        content: {
                            Text(method)
                                .font(.caption)
                        }
                    )
                }
            }
            }
            
            // Category and Tags
            if visit.category != nil || !visit.tags.isEmpty || visit.isFavorite {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Category & Tags", systemImage: "tag.fill")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        if visit.isFavorite {
                            Image(systemName: "star.fill")
                                .foregroundColor(.yellow)
                                .font(.caption)
                        }
                    }
                    
                    // Category
                    if let category = visit.category {
                        HStack {
                            Image(systemName: category.icon)
                                .foregroundColor(category.color)
                            Text(category.name)
                                .font(.subheadline)
                                .fontWeight(.medium)
                        }
                    }
                    
                    // Tags
                    if !visit.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(visit.tags, id: \.self) { tag in
                                    Text(tag)
                                        .font(.caption)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(Color(.systemGray5)))
                                }
                            }
                        }
                    }
                    
                    // Notes
                    if let notes = visit.notes {
                        Text(notes)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 4)
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(10)
            }
            
            // Time Information
            TimeInfoSection(visit: visit)
            
            // Additional Details (Expandable)
            if hasAdditionalDetails {
                DisclosureGroup(
                    isExpanded: Binding(
                        get: { expandedSections.contains("details") },
                        set: { isExpanded in
                            if isExpanded {
                                expandedSections.insert("details")
                            } else {
                                expandedSections.remove("details")
                            }
                        }
                    )
                ) {
                    AdditionalDetailsView(visit: visit)
                } label: {
                    Label("More Details", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            }
        }
    }
    
    private var hasAdditionalDetails: Bool {
        visit.altitude != nil || 
        visit.speed != nil || 
        visit.course != nil || 
        visit.batteryLevel != nil
    }
    
    private func formatCoordinates(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
    }
    
    private func accuracyDescription(_ accuracy: Double) -> String {
        switch accuracy {
        case 0..<5: return "Excellent"
        case 5..<10: return "Good"
        case 10..<25: return "Fair"
        case 25..<50: return "Poor"
        default: return "Low"
        }
    }
    
    private func formatCategory(_ category: String) -> String {
        category
            .replacingOccurrences(of: "MKPOICategory", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
    
    private func iconForCategory(_ category: String) -> String {
        switch category.lowercased() {
        case let cat where cat.contains("restaurant"): return "fork.knife"
        case let cat where cat.contains("cafe"): return "cup.and.saucer"
        case let cat where cat.contains("store"): return "cart"
        case let cat where cat.contains("park"): return "tree"
        case let cat where cat.contains("home") || cat.contains("residential"): return "house"
        case let cat where cat.contains("work") || cat.contains("office"): return "building.2"
        case let cat where cat.contains("transport"): return "tram"
        default: return "mappin"
        }
    }
}

// MARK: - Supporting Views

struct LocationDetailCard<Content: View>: View {
    let title: String
    let systemImage: String
    let content: () -> Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: systemImage)
                .font(.caption2)
                .foregroundColor(.secondary)
            
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
    }
}

struct ConfidenceBadge: View {
    let confidence: PlaceConfidence
    let trackingMode: String
    
    var body: some View {
        HStack(spacing: 4) {
            if trackingMode == "Manual" {
                Image(systemName: "hand.tap")
                Text("Manual")
            } else {
                Image(systemName: confidenceIcon)
                Text("\(Int(confidence.rawValue * 100))%")
            }
        }
        .font(.caption)
        .foregroundColor(badgeColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(badgeColor.opacity(0.15)))
    }
    
    private var confidenceIcon: String {
        switch confidence {
        case .high: return "checkmark.circle.fill"
        case .medium: return "exclamationmark.circle.fill"
        case .low: return "questionmark.circle.fill"
        }
    }
    
    private var badgeColor: Color {
        if trackingMode == "Manual" { return .blue }
        switch confidence {
        case .high: return .green
        case .medium: return .orange
        case .low: return .red
        }
    }
}

struct TimeInfoSection: View {
    let visit: LocationVisit
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Arrival Time
            HStack {
                Label(visit.arrivalDate.formatted(date: .abbreviated, time: .shortened), 
                      systemImage: "arrow.down.circle")
                    .font(.caption)
                    .foregroundColor(.green)
                
                Spacer()
            }
            
            // Departure Time or Current Status
            if let departure = visit.departureDate {
                HStack {
                    Label(departure.formatted(date: .abbreviated, time: .shortened), 
                          systemImage: "arrow.up.circle")
                        .font(.caption)
                        .foregroundColor(.red)
                    
                    Spacer()
                    
                    // Duration
                    if let duration = visit.duration {
                        Text(formatDuration(duration))
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.blue)
                    }
                }
            } else if visit.isActive {
                HStack {
                    Label("Currently here", systemImage: "location.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                    
                    Spacer()
                    
                    // Live duration
                    Text(formatDuration(Date().timeIntervalSince(visit.arrivalDate)))
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.green)
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes) min"
        }
    }
}

struct AdditionalDetailsView: View {
    let visit: LocationVisit
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let altitude = visit.altitude {
                HStack {
                    Label("Altitude", systemImage: "arrow.up.and.down")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(altitude))m")
                        .fontWeight(.medium)
                }
            }
            
            if let speed = visit.speed, speed > 0 {
                HStack {
                    Label("Speed", systemImage: "speedometer")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(speed * 3.6)) km/h")
                        .fontWeight(.medium)
                }
            }
            
            if let course = visit.course, course >= 0 {
                HStack {
                    Label("Direction", systemImage: "safari")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(compassDirection(course))
                        .fontWeight(.medium)
                }
            }
            
            if let battery = visit.batteryLevel {
                HStack {
                    Label("Battery", systemImage: batteryIcon(battery))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(battery * 100))%")
                        .fontWeight(.medium)
                }
            }
        }
        .font(.caption)
        .padding(.top, 4)
    }
    
    private func compassDirection(_ degrees: Double) -> String {
        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((degrees + 22.5) / 45.0) % 8
        return "\(directions[index]) (\(Int(degrees))°)"
    }
    
    private func batteryIcon(_ level: Float) -> String {
        switch level {
        case 0..<0.25: return "battery.25"
        case 0.25..<0.5: return "battery.50"
        case 0.5..<0.75: return "battery.75"
        default: return "battery.100"
        }
    }
}