//
//  GroupedLandmarkRow.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import CoreLocation

struct GroupedLandmarkRow: View {
    let place: GroupedPlace
    
    var body: some View {
        VStack(spacing: 12) {
            // Main place info
            HStack(spacing: 12) {
                // Distance indicator
                VStack {
                    Text(formatDistance(place.distance))
                        .font(.caption.bold())
                        .foregroundColor(.blue)
                    Text("away")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .frame(width: 50)
                
                // Place info
                VStack(alignment: .leading, spacing: 4) {
                    Text(place.primaryName)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    
                    if let category = place.category {
                        Text(formatCategory(category))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    // Show all name variations if multiple
                    if place.allNames.count > 1 {
                        Text("Also: \(place.allNames.filter { $0 != place.primaryName }.joined(separator: ", "))")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                // Confidence indicator
                HStack(spacing: 2) {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 6))
                        .foregroundColor(place.confidence.color)
                    Text(place.confidence.label)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            // Service indicators
            ServiceIndicatorGrid(place: place)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.systemGray6))
        )
    }
    
    private func formatDistance(_ distance: Double) -> String {
        if distance < 100 {
            return "\(Int(distance))m"
        } else if distance < 1000 {
            return "\(Int(distance/10)*10)m"
        } else {
            return String(format: "%.1fkm", distance/1000)
        }
    }
    
    private func formatCategory(_ category: String) -> String {
        category
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
}

struct ServiceIndicatorGrid: View {
    let place: GroupedPlace
    
    var body: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 8) {
            ForEach(GeocodingService.allCases, id: \.self) { service in
                ServiceIndicator(
                    service: service,
                    isFound: place.sourcesFound.contains(service),
                    originalPlace: place.placesBySource[service]
                )
            }
        }
    }
}

struct ServiceIndicator: View {
    let service: GeocodingService
    let isFound: Bool
    let originalPlace: UnifiedPlace?
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: service.icon)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: service.color) ?? Color.gray)
            
            Text(service.rawValue)
                .font(.caption2)
                .lineLimit(1)
            
            Spacer()
            
            Image(systemName: isFound ? "checkmark.circle.fill" : "xmark.circle")
                .font(.system(size: 14))
                .foregroundColor(isFound ? .green : .red.opacity(0.5))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isFound ? Color.green.opacity(0.1) : Color(.systemGray5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isFound ? Color.green.opacity(0.3) : Color.clear, lineWidth: 0.5)
        )
    }
}

#Preview {
    GroupedLandmarkRow(
        place: GroupedPlace(
            primaryName: "Starbucks",
            address: "123 Main St",
            category: "Coffee Shop",
            coordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            distance: 150,
            confidence: .high,
            sourcesFound: [.google, .foursquare, .openStreetMap],
            allNames: ["Starbucks", "Starbucks Coffee"],
            placesBySource: [:]
        )
    )
    .padding()
}