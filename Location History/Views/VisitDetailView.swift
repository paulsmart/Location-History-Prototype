//
//  VisitDetailView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import MapKit

struct VisitDetailView: View {
    let visit: LocationVisit
    let configuration: TrackingConfiguration
    @Environment(\.dismiss) private var dismiss
    @State private var region: MKCoordinateRegion
    @State private var showingEditView = false
    
    init(visit: LocationVisit, configuration: TrackingConfiguration) {
        self.visit = visit
        self.configuration = configuration
        self._region = State(initialValue: MKCoordinateRegion(
            center: visit.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Map
                    Map(position: .constant(.region(region))) {
                        Annotation(visit.placeName, coordinate: visit.coordinate) {
                            VisitMarker(visit: visit, isSelected: true)
                        }
                    }
                    .frame(height: 250)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                    
                    // Use comprehensive location info
                    LocationInfoView(visit: visit)
                        .padding(.horizontal)
                    
                    // Nearby Landmarks
                    NearbyLandmarksView(coordinate: visit.coordinate)
                        .padding(.vertical)
                    
                    // Copy Coordinates Button
                    Button(action: copyCoordinates) {
                        Label("Copy Coordinates", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .navigationTitle("Visit Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Edit") {
                        showingEditView = true
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingEditView) {
                VisitDetailEditView(visit: visit, configuration: configuration, onDelete: {
                    // On delete, dismiss this detail view
                    dismiss()
                })
            }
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
        case let cat where cat.contains("fitness"): return "figure.walk"
        case let cat where cat.contains("transport"): return "tram"
        case let cat where cat.contains("hotel"): return "bed.double"
        case let cat where cat.contains("hospital"): return "cross"
        case let cat where cat.contains("school"): return "graduationcap"
        default: return "mappin"
        }
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes) minutes"
        }
    }
    
    private func copyCoordinates() {
        UIPasteboard.general.string = "\(visit.latitude), \(visit.longitude)"
    }
}

// MARK: - Detail Item
struct DetailItem: View {
    let title: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.callout)
                .fontWeight(.medium)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
    }
}