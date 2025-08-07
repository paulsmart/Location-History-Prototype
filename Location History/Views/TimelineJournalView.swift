//
//  TimelineJournalView.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import MapKit
import CoreLocation

struct TimelineJournalView: View {
    let visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    @State private var selectedVisit: LocationVisit?
    @State private var showingEditSheet = false
    @State private var editingVisit: LocationVisit?
    @Environment(\.modelContext) private var modelContext
    @AppStorage("showTravelSegments") private var showTravelSegments = true
    
    // Calculate timeline items (visits + transport segments)
    private var timelineItems: [TimelineItem] {
        var items: [TimelineItem] = []
        
        for (index, visit) in visits.enumerated() {
            // Add the visit
            items.append(.visit(visit))
            
            // Add transport segment if enabled and there's a next visit
            if showTravelSegments && index < visits.count - 1 {
                let nextVisit = visits[index + 1]
                if let departureDate = visit.departureDate {
                    let transport = createTransportSegment(
                        from: visit,
                        to: nextVisit,
                        departureTime: departureDate,
                        arrivalTime: nextVisit.arrivalDate
                    )
                    items.append(.transport(transport))
                }
            }
        }
        
        return items
    }
    
    // Calculate summary statistics
    private var summaryStats: (distance: Double, visitCount: Int) {
        var totalDistance: Double = 0
        
        // Only calculate distance if there are at least 2 visits
        if visits.count > 1 {
            for i in 0..<visits.count - 1 {
                let location1 = CLLocation(latitude: visits[i].latitude, longitude: visits[i].longitude)
                let location2 = CLLocation(latitude: visits[i + 1].latitude, longitude: visits[i + 1].longitude)
                totalDistance += location1.distance(from: location2)
            }
        }
        
        return (totalDistance, visits.count)
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Map section
                TimelineMapSnapshot(visits: visits)
                    .frame(height: 240)
                
                // Summary stats bar
                HStack(spacing: 20) {
                    // Distance walked
                    HStack(spacing: 6) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 14))
                        Text(formatDistance(summaryStats.distance))
                            .font(.system(size: 14))
                    }
                    
                    // Visit count
                    HStack(spacing: 6) {
                        Image(systemName: "mappin")
                            .font(.system(size: 14))
                        Text("\(summaryStats.visitCount) visits")
                            .font(.system(size: 14))
                    }
                    
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.systemGray6))
                
                // Timeline list
                LazyVStack(spacing: 0) {
                    // Active visit if tracking
                    if let activeVisit = trackingService.activeVisit,
                       visits.isEmpty || activeVisit.id != visits.first?.id {
                        TimelineListItem(
                            visit: activeVisit,
                            isActive: true,
                            onMenuTap: { handleMenuTap(for: activeVisit) },
                            onConfirmPlace: { confirmPlace(activeVisit) },
                            onEditPlace: { editPlace(activeVisit) }
                        )
                        
                        Divider()
                            .padding(.leading, 60)
                    }
                    
                    // Timeline items
                    ForEach(timelineItems) { item in
                        switch item {
                        case .visit(let visit):
                            TimelineListItem(
                                visit: visit,
                                isActive: visit.id == trackingService.activeVisit?.id,
                                onMenuTap: { handleMenuTap(for: visit) },
                                onConfirmPlace: { confirmPlace(visit) },
                                onEditPlace: { editPlace(visit) }
                            )
                            
                        case .transport(let transport):
                            TimelineTransportRow(transport: transport)
                        }
                        
                        // Only show divider between items if not a transport row
                        // or if travel segments are hidden
                        if !showTravelSegments || item.isVisit {
                            Divider()
                                .padding(.leading, 60)
                        }
                    }
                }
            }
        }
        .sheet(item: $editingVisit) { visit in
            TimelineEditSheet(
                visit: visit,
                onCreateJournalEntry: { createJournalEntry(for: visit) },
                onDelete: { deleteVisit(visit) }
            )
        }
    }
    
    // MARK: - Helper Methods
    
    private func createTransportSegment(from: LocationVisit, to: LocationVisit, departureTime: Date, arrivalTime: Date) -> TransportSegment {
        let fromLocation = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let toLocation = CLLocation(latitude: to.latitude, longitude: to.longitude)
        let distance = fromLocation.distance(from: toLocation)
        let duration = arrivalTime.timeIntervalSince(departureTime)
        
        // Determine transport mode based on speed
        let speed = distance / duration // meters per second
        let mode: TransportMode
        
        if speed < 1.5 { // < 5.4 km/h
            mode = .walking
        } else if speed < 5.5 { // < 20 km/h
            mode = .transit
        } else {
            mode = .driving
        }
        
        return TransportSegment(
            id: UUID(),
            mode: mode,
            distance: distance,
            duration: duration,
            startTime: departureTime,
            endTime: arrivalTime
        )
    }
    
    private func formatDistance(_ meters: Double) -> String {
        if meters < 1000 {
            return String(format: "%.0f m", meters)
        } else {
            let km = meters / 1000
            return String(format: "%.1f km", km)
        }
    }
    
    private func handleMenuTap(for visit: LocationVisit) {
        editingVisit = visit
        showingEditSheet = true
    }
    
    private func confirmPlace(_ visit: LocationVisit) {
        visit.confidence = .high
        visit.hasCustomName = true
        do {
            try modelContext.save()
        } catch {
            print("Failed to save confidence update: \(error)")
        }
    }
    
    private func editPlace(_ visit: LocationVisit) {
        editingVisit = visit
        showingEditSheet = true
    }
    
    private func createJournalEntry(for visit: LocationVisit) {
        // This would navigate to journal entry creation
        // For now, just close the sheet
        editingVisit = nil
    }
    
    private func deleteVisit(_ visit: LocationVisit) {
        modelContext.delete(visit)
        do {
            try modelContext.save()
        } catch {
            print("Failed to delete visit: \(error)")
        }
        editingVisit = nil
    }
}

// MARK: - Supporting Types

enum TimelineItem: Identifiable {
    case visit(LocationVisit)
    case transport(TransportSegment)
    
    var id: UUID {
        switch self {
        case .visit(let visit):
            return visit.id
        case .transport(let segment):
            return segment.id
        }
    }
    
    var isVisit: Bool {
        switch self {
        case .visit:
            return true
        case .transport:
            return false
        }
    }
}

struct TransportSegment: Identifiable {
    let id: UUID
    let mode: TransportMode
    let distance: Double
    let duration: TimeInterval
    let startTime: Date
    let endTime: Date
}

enum TransportMode {
    case walking
    case driving
    case transit
    
    var icon: String {
        switch self {
        case .walking:
            return "figure.walk"
        case .driving:
            return "car.fill"
        case .transit:
            return "bus.fill"
        }
    }
    
    var label: String {
        switch self {
        case .walking:
            return "Walking"
        case .driving:
            return "Driving"
        case .transit:
            return "Transit"
        }
    }
}