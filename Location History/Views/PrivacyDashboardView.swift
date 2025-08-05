//
//  PrivacyDashboardView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import SwiftData
import CoreLocation

struct PrivacyDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    
    @State private var showingDeleteConfirmation = false
    @State private var selectedTimeRange = TimeRange.all
    @State private var isDeleting = false
    
    enum TimeRange: String, CaseIterable {
        case today = "Today"
        case week = "This Week"
        case month = "This Month"
        case all = "All Time"
        
        var predicate: Predicate<LocationVisit>? {
            let now = Date()
            switch self {
            case .today:
                let startOfDay = Calendar.current.startOfDay(for: now)
                return #Predicate { $0.arrivalDate >= startOfDay }
            case .week:
                let weekAgo = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: now)!
                return #Predicate { $0.arrivalDate >= weekAgo }
            case .month:
                let monthAgo = Calendar.current.date(byAdding: .month, value: -1, to: now)!
                return #Predicate { $0.arrivalDate >= monthAgo }
            case .all:
                return nil
            }
        }
    }
    
    var filteredVisits: [LocationVisit] {
        switch selectedTimeRange {
        case .today:
            return visits.filter { Calendar.current.isDateInToday($0.arrivalDate) }
        case .week:
            let weekAgo = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: Date())!
            return visits.filter { $0.arrivalDate >= weekAgo }
        case .month:
            let monthAgo = Calendar.current.date(byAdding: .month, value: -1, to: Date())!
            return visits.filter { $0.arrivalDate >= monthAgo }
        case .all:
            return visits
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Tracking Status
                Section("Tracking Status") {
                    HStack {
                        Label("Location Tracking", systemImage: "location.circle")
                        Spacer()
                        Text(trackingService.isTracking ? "Active" : "Paused")
                            .foregroundColor(trackingService.isTracking ? .green : .gray)
                    }
                    
                    HStack {
                        Label("Background Updates", systemImage: "arrow.clockwise.circle")
                        Spacer()
                        Text(trackingService.configuration.allowsBackgroundUpdates ? "Enabled" : "Disabled")
                            .foregroundColor(trackingService.configuration.allowsBackgroundUpdates ? .green : .gray)
                    }
                }
                
                // Data Statistics
                Section("Data Usage") {
                    StatisticRow(label: "Total Visits", value: "\(visits.count)")
                    StatisticRow(label: "Unique Locations", value: "\(uniqueLocations)")
                    StatisticRow(label: "Storage Used", value: estimatedStorageSize)
                    
                    if let oldestVisit = visits.last {
                        StatisticRow(
                            label: "Tracking Since",
                            value: oldestVisit.arrivalDate.formatted(date: .abbreviated, time: .omitted)
                        )
                    }
                }
                
                // Privacy Controls
                Section("Privacy Controls") {
                    Button(action: { trackingService.isTracking.toggle() }) {
                        Label(
                            trackingService.isTracking ? "Pause Tracking" : "Resume Tracking",
                            systemImage: trackingService.isTracking ? "pause.circle" : "play.circle"
                        )
                    }
                    
                    NavigationLink(destination: DataRetentionView()) {
                        Label("Data Retention Settings", systemImage: "clock.badge.xmark")
                    }
                    
                    Button(role: .destructive, action: { showingDeleteConfirmation = true }) {
                        Label("Delete Location History", systemImage: "trash")
                    }
                }
                
                // Export Options
                Section("Data Export") {
                    NavigationLink(destination: ExportView(visits: visits)) {
                        Label("Export Location Data", systemImage: "square.and.arrow.up")
                    }
                    
                    Button(action: exportAnalytics) {
                        Label("Export Analytics", systemImage: "chart.bar.doc.horizontal")
                    }
                }
                
                // Permissions
                Section("Permissions") {
                    HStack {
                        Label("Location Permission", systemImage: "location")
                        Spacer()
                        Text(permissionStatus)
                            .foregroundColor(.secondary)
                    }
                    
                    Button(action: openSettings) {
                        Label("Open iOS Settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle("Privacy & Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Delete Location History",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete \(selectedTimeRange.rawValue)", role: .destructive) {
                    deleteLocationHistory()
                }
                
                ForEach(TimeRange.allCases, id: \.self) { range in
                    if range != selectedTimeRange {
                        Button("Delete \(range.rawValue)", role: .destructive) {
                            selectedTimeRange = range
                            deleteLocationHistory()
                        }
                    }
                }
                
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will permanently delete \(filteredVisits.count) visits. This action cannot be undone.")
            }
        }
    }
    
    // MARK: - Computed Properties
    
    private var uniqueLocations: Int {
        let uniqueCoords = Set(visits.map { "\($0.latitude),\($0.longitude)" })
        return uniqueCoords.count
    }
    
    private var estimatedStorageSize: String {
        let bytesPerVisit = 500 // Rough estimate
        let totalBytes = visits.count * bytesPerVisit
        let formatter = ByteCountFormatter()
        return formatter.string(fromByteCount: Int64(totalBytes))
    }
    
    private var permissionStatus: String {
        switch trackingService.authorizationStatus {
        case .authorizedAlways: return "Always"
        case .authorizedWhenInUse: return "While Using App"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not Set"
        @unknown default: return "Unknown"
        }
    }
    
    // MARK: - Actions
    
    private func deleteLocationHistory() {
        isDeleting = true
        
        for visit in filteredVisits {
            modelContext.delete(visit)
        }
        
        do {
            try modelContext.save()
            AnalyticsManager.shared.track(.trackingError(error: "User deleted \(filteredVisits.count) visits"))
        } catch {
            print("Failed to delete visits: \(error)")
        }
        
        isDeleting = false
    }
    
    private func exportAnalytics() {
        guard let data = AnalyticsManager.shared.exportAnalytics() else { return }
        
        // Save to documents
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("location_analytics_\(Date().timeIntervalSince1970).json")
        
        do {
            try data.write(to: url)
            print("Analytics exported to: \(url)")
        } catch {
            print("Failed to export analytics: \(error)")
        }
    }
    
    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Supporting Views

struct StatisticRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
    }
}

struct DataRetentionView: View {
    @AppStorage("autoDeleteAfterDays") private var autoDeleteAfterDays = 0
    @AppStorage("deleteOnlyCoordinates") private var deleteOnlyCoordinates = false
    
    var body: some View {
        Form {
            Section("Automatic Deletion") {
                Picker("Delete visits older than", selection: $autoDeleteAfterDays) {
                    Text("Never").tag(0)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("180 days").tag(180)
                    Text("1 year").tag(365)
                }
                
                Toggle("Keep place names, delete coordinates only", isOn: $deleteOnlyCoordinates)
                    .disabled(autoDeleteAfterDays == 0)
            }
            
            Section {
                Text("Automatic deletion helps protect your privacy by removing old location data. Place names can be kept for reference while removing precise coordinates.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Data Retention")
        .navigationBarTitleDisplayMode(.inline)
    }
}