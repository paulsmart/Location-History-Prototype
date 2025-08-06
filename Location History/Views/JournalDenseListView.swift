//
//  JournalDenseListView.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import Combine
import CoreLocation

// Represents a cluster of nearby visits
struct VisitCluster: Identifiable {
    let id = UUID()
    let visits: [LocationVisit]
    
    var primaryVisit: LocationVisit {
        // Return the longest visit or the first one
        visits.max(by: { ($0.duration ?? 0) < ($1.duration ?? 0) }) ?? visits[0]
    }
    
    var clusterDescription: String {
        if visits.count == 1 {
            return primaryVisit.placeName
        } else {
            let uniquePlaces = Set(visits.map { $0.placeName })
            if uniquePlaces.count == 1 {
                return "\(primaryVisit.placeName) (\(visits.count) stops)"
            } else {
                let placeList = uniquePlaces.prefix(2).joined(separator: ", ")
                let more = uniquePlaces.count > 2 ? " +\(uniquePlaces.count - 2)" : ""
                return "\(placeList)\(more) (\(visits.count) stops)"
            }
        }
    }
    
    var totalDuration: TimeInterval {
        guard visits.count > 1 else {
            return visits.first?.duration ?? 0
        }
        
        let firstArrival = visits.first!.arrivalDate
        let lastDeparture = visits.last!.departureDate ?? visits.last!.arrivalDate
        return lastDeparture.timeIntervalSince(firstArrival)
    }
}

struct JournalDenseListView: View {
    let visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    @State private var selectedVisit: LocationVisit?
    @State private var showingFullDayRecap = false
    @State private var showingQuickNote = false
    @State private var quickNoteVisit: LocationVisit?
    @State private var quickNoteText = ""
    @State private var hiddenVisitIds: Set<UUID> = []
    @Environment(\.modelContext) private var modelContext
    
    // Filter visible visits (exclude hidden ones)
    private var visibleVisits: [LocationVisit] {
        visits.filter { !hiddenVisitIds.contains($0.id) }
    }
    
    // Cluster nearby/short visits
    private var clusteredVisits: [VisitCluster] {
        var clusters: [VisitCluster] = []
        var pendingCluster: [LocationVisit] = []
        var lastVisit: LocationVisit?
        
        for visit in visibleVisits {
            if let last = lastVisit {
                // Check if this visit should be clustered with the previous one
                let timeBetween: TimeInterval
                if let lastDeparture = last.departureDate {
                    timeBetween = visit.arrivalDate.timeIntervalSince(lastDeparture)
                } else {
                    timeBetween = visit.arrivalDate.timeIntervalSince(last.arrivalDate)
                }
                
                let distance = CLLocation(
                    latitude: last.latitude,
                    longitude: last.longitude
                ).distance(from: CLLocation(
                    latitude: visit.latitude,
                    longitude: visit.longitude
                ))
                
                let shouldCluster = (
                    timeBetween < 600 && // Less than 10 minutes between visits
                    distance < 200 && // Less than 200 meters apart
                    (visit.duration ?? 0) < 600 // Short visit (less than 10 minutes)
                )
                
                if shouldCluster {
                    if pendingCluster.isEmpty {
                        pendingCluster.append(last)
                    }
                    pendingCluster.append(visit)
                } else {
                    // Finish current cluster if any
                    if !pendingCluster.isEmpty {
                        clusters.append(VisitCluster(visits: pendingCluster))
                        pendingCluster = []
                    } else if let last = lastVisit {
                        clusters.append(VisitCluster(visits: [last]))
                    }
                }
            }
            
            lastVisit = visit
        }
        
        // Add remaining visits
        if !pendingCluster.isEmpty {
            clusters.append(VisitCluster(visits: pendingCluster))
        } else if let last = lastVisit, !clusters.contains(where: { $0.visits.contains(where: { $0.id == last.id }) }) {
            clusters.append(VisitCluster(visits: [last]))
        }
        
        return clusters
    }
    
    // Group clusters by time period
    private var groupedClusters: [(String, [VisitCluster])] {
        let calendar = Calendar.current
        var morning: [VisitCluster] = []
        var afternoon: [VisitCluster] = []
        var evening: [VisitCluster] = []
        var night: [VisitCluster] = []
        
        for cluster in clusteredVisits {
            let hour = calendar.component(.hour, from: cluster.primaryVisit.arrivalDate)
            
            switch hour {
            case 5..<12:
                morning.append(cluster)
            case 12..<17:
                afternoon.append(cluster)
            case 17..<21:
                evening.append(cluster)
            default:
                night.append(cluster)
            }
        }
        
        var groups: [(String, [VisitCluster])] = []
        
        if !morning.isEmpty {
            groups.append(("Morning", morning))
        }
        if !afternoon.isEmpty {
            groups.append(("Afternoon", afternoon))
        }
        if !evening.isEmpty {
            groups.append(("Evening", evening))
        }
        if !night.isEmpty {
            groups.append(("Night", night))
        }
        
        return groups
    }
    
    @ViewBuilder
    private var activeVisitSection: some View {
        if let activeVisit = trackingService.activeVisit {
            ActiveVisitDenseRow(visit: activeVisit)
                .background(Color.green.opacity(0.05))
            
            Divider()
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                activeVisitSection
                clustersSection
                fullDayRecapButton
                Color.clear.frame(height: 100)
            }
        }
        .sheet(item: $selectedVisit) { visit in
            journalEntrySheet(for: visit)
        }
        .sheet(isPresented: $showingFullDayRecap) {
            fullDayRecapSheet
        }
        .alert("Add Quick Note", isPresented: $showingQuickNote) {
            TextField("Enter note", text: $quickNoteText)
            Button("Cancel", role: .cancel) {
                quickNoteText = ""
            }
            Button("Save") {
                if let visit = quickNoteVisit {
                    saveQuickNote(to: visit)
                }
            }
        } message: {
            if let visit = quickNoteVisit {
                Text("Add a note to \(visit.placeName)")
            }
        }
    }
    
    @ViewBuilder
    private var clustersSection: some View {
        ForEach(groupedClusters, id: \.0) { period, periodClusters in
            Section(header: SectionHeader(period: period, visitCount: periodClusters.reduce(0) { $0 + $1.visits.count })) {
                ForEach(Array(periodClusters.enumerated()), id: \.element.id) { index, cluster in
                    VStack(spacing: 0) {
                            // Show time gap if needed
                            if index > 0 {
                                let previousCluster = periodClusters[index - 1]
                                let lastVisit = previousCluster.visits.last!
                                let firstVisit = cluster.visits.first!
                                if let previousDeparture = lastVisit.departureDate {
                                    let gap = firstVisit.arrivalDate.timeIntervalSince(previousDeparture)
                                    TimeGapIndicator(duration: gap)
                                }
                            }
                            
                            // Show clustered or single visit row
                            Group {
                                if cluster.visits.count > 1 {
                                    ClusteredVisitRow(cluster: cluster)
                                        .onTapGesture {
                                            selectedVisit = cluster.primaryVisit
                                        }
                                } else {
                                    JournalDenseListRow(visit: cluster.visits[0])
                                        .onTapGesture {
                                            selectedVisit = cluster.visits[0]
                                        }
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    for visit in cluster.visits {
                                        deleteVisit(visit)
                                    }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                
                                Button {
                                    for visit in cluster.visits {
                                        hideVisit(visit)
                                    }
                                } label: {
                                    Label("Hide", systemImage: "eye.slash")
                                }
                                .tint(.orange)
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    addQuickNote(to: cluster.primaryVisit)
                                } label: {
                                    Label("Note", systemImage: "note.text.badge.plus")
                                }
                                .tint(.blue)
                            }
                            
                            if index < periodClusters.count - 1 {
                                Divider()
                                    .padding(.leading, 81) // Align with content
                            }
                        }
                    }
                }
            }
        }
    
    @ViewBuilder
    private var fullDayRecapButton: some View {
        if !visibleVisits.isEmpty {
                    VStack(spacing: 0) {
                        Divider()
                        
                        Button(action: {
                            showingFullDayRecap = true
                        }) {
                            HStack {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 16))
                                
                                Text("Create Full Day Recap")
                                    .font(.system(size: 15, weight: .medium))
                                
                                Spacer()
                                
                                Text("\(visits.count) places")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                                
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            .foregroundColor(.blue)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 16)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .background(Color(.systemGray6))
            }
            .padding(.top, 16)
        }
    }
    
    @ViewBuilder
    private func journalEntrySheet(for visit: LocationVisit) -> some View {
            NavigationStack {
                VStack {
                    Text("Create Journal Entry")
                        .font(.headline)
                    Text("For: \(visit.placeName)")
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Text("Journal entry creation would go here")
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
                .padding()
                .navigationTitle("New Entry")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") {
                            selectedVisit = nil
                        }
                    }
            }
        }
    }
    
    @ViewBuilder
    private var fullDayRecapSheet: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Day Recap")
                            .font(.headline)
                        
                        ForEach(visits) { visit in
                            HStack {
                                Text("•")
                                VStack(alignment: .leading) {
                                    Text("\(formatTime(visit.arrivalDate)) - \(visit.placeName)")
                                        .font(.system(size: 14))
                                    if let duration = visit.duration {
                                        Text("(\(formatDuration(duration)))")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Spacer()
                            }
                        }
                        
                        Text("\nThis would create a journal entry with all \(visits.count) places visited today.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top)
                    }
                    .padding()
                }
                .navigationTitle("Full Day Recap")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Create") {
                            showingFullDayRecap = false
                        }
                    }
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Cancel") {
                            showingFullDayRecap = false
                        }
                    }
            }
        }
    }
    
    // MARK: - Swipe Actions
    
    private func deleteVisit(_ visit: LocationVisit) {
        modelContext.delete(visit)
        do {
            try modelContext.save()
        } catch {
            print("Failed to delete visit: \(error)")
        }
    }
    
    private func hideVisit(_ visit: LocationVisit) {
        _ = withAnimation(.easeOut(duration: 0.3)) {
            hiddenVisitIds.insert(visit.id)
        }
    }
    
    private func addQuickNote(to visit: LocationVisit) {
        quickNoteVisit = visit
        quickNoteText = visit.userMemory ?? ""
        showingQuickNote = true
    }
    
    private func saveQuickNote(to visit: LocationVisit) {
        visit.userMemory = quickNoteText.isEmpty ? nil : quickNoteText
        quickNoteText = ""
        quickNoteVisit = nil
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to save note: \(error)")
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
            return "\(hours)h \(minutes % 60)m"
        } else {
            return "\(minutes)m"
        }
    }
}

// Section header for time periods
struct SectionHeader: View {
    let period: String
    let visitCount: Int
    
    var body: some View {
        HStack {
            Text(period)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            
            Text("(\(visitCount) visits)")
                .font(.system(size: 12))
                .foregroundColor(.secondary.opacity(0.5))
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.systemGroupedBackground))
    }
}

// Active visit row for dense mode
struct ActiveVisitDenseRow: View {
    let visit: LocationVisit
    @State private var elapsedTime = TimeInterval(0)
    let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Time column
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6, height: 6)
                    Text("Now")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.green)
                }
                
                Text(formatDuration(elapsedTime))
                    .font(.system(size: 12))
                    .foregroundColor(.green.opacity(0.8))
            }
            .frame(width: 65, alignment: .trailing)
            
            // Location
            VStack(alignment: .leading, spacing: 4) {
                Text(visit.placeName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                
                Text("Currently here")
                    .font(.system(size: 13))
                    .foregroundColor(.green)
            }
            
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .onReceive(timer) { _ in
            elapsedTime = Date().timeIntervalSince(visit.arrivalDate)
        }
        .onAppear {
            elapsedTime = Date().timeIntervalSince(visit.arrivalDate)
        }
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes % 60)m"
        } else {
            return "\(minutes) min"
        }
    }
}