//
//  UnifiedLandmarkRow.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import CoreLocation

struct UnifiedLandmarkRow: View {
    let place: UnifiedPlace
    
    var body: some View {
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
                HStack {
                    Text(place.name)
                        .font(.subheadline)
                        .lineLimit(1)
                    
                    // Service badge
                    ServiceBadge(service: place.source)
                }
                
                HStack(spacing: 8) {
                    if let category = place.category {
                        Text(formatCategory(category))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    // Confidence indicator
                    HStack(spacing: 2) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 6))
                            .foregroundColor(place.confidence.color)
                        Text(place.confidence.label)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    
                    // Rating if available
                    if let rating = place.rating {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 8))
                                .foregroundColor(.yellow)
                            Text(String(format: "%.1f", rating))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // Additional details
                if let address = place.address {
                    Text(address)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Direction arrow
            Image(systemName: "location.north.line")
                .font(.caption)
                .foregroundColor(.secondary)
                .rotationEffect(.degrees(Double.random(in: 0...360))) // In real app, calculate bearing
        }
        .padding(.vertical, 8)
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

struct ServiceBadge: View {
    let service: GeocodingService
    
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: service.icon)
                .font(.system(size: 10))
            Text(service.rawValue)
                .font(.system(size: 9, weight: .medium))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(Color(hex: service.color)?.opacity(0.2) ?? Color.gray.opacity(0.2))
        )
        .overlay(
            Capsule()
                .stroke(Color(hex: service.color) ?? Color.gray, lineWidth: 0.5)
        )
        .foregroundColor(Color(hex: service.color) ?? Color.gray)
    }
}

// MARK: - Service Filter View
struct ServiceFilterView: View {
    @Binding var selectedServices: Set<GeocodingService>
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                Section("Available Services") {
                    ForEach(GeocodingService.allCases, id: \.self) { service in
                        HStack {
                            Image(systemName: service.icon)
                                .foregroundColor(Color(hex: service.color) ?? Color.gray)
                                .frame(width: 30)
                            
                            Text(service.rawValue)
                            
                            Spacer()
                            
                            if selectedServices.contains(service) {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selectedServices.contains(service) {
                                selectedServices.remove(service)
                            } else {
                                selectedServices.insert(service)
                            }
                        }
                    }
                }
                
                Section {
                    Button("Select All") {
                        selectedServices = Set(GeocodingService.allCases)
                    }
                    
                    Button("Clear All") {
                        selectedServices.removeAll()
                    }
                    .foregroundColor(.red)
                }
            }
            .navigationTitle("Geocoding Services")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// Color extension already exists in VisitCategory.swift