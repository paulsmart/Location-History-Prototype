//
//  MainView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import MapKit
import SwiftData

struct MainView: View {
    @State private var viewMode: ViewMode = .split
    @State private var showingSettings = false
    @Environment(\.modelContext) private var modelContext
    @StateObject private var trackingService = LocationTrackingService()
    // Limit initial query to improve performance
    @Query(sort: \LocationVisit.arrivalDate, order: .reverse) private var allVisits: [LocationVisit]
    
    // Computed property to limit visits shown initially
    private var visits: [LocationVisit] {
        // Only show last 500 visits initially to improve performance
        Array(allVisits.prefix(500))
    }
    
    enum ViewMode: String, CaseIterable {
        case timeline = "Timeline"
        case map = "Map"
        case split = "Split"
        case analytics = "Analytics"
        
        var icon: String {
            switch self {
            case .timeline: return "clock"
            case .map: return "map"
            case .split: return "square.split.2x1"
            case .analytics: return "chart.xyaxis.line"
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Status bar
                TrackingStatusBar(trackingService: trackingService)
                
                // Main content
                Group {
                    switch viewMode {
                    case .timeline:
                        TimelineView(visits: visits, trackingService: trackingService)
                    case .map:
                        LocationMapView(visits: visits, trackingService: trackingService)
                    case .split:
                        GeometryReader { geometry in
                            VStack(spacing: 0) {
                                // Map takes up 60% of the height
                                LocationMapView(visits: visits, trackingService: trackingService)
                                    .frame(height: geometry.size.height * 0.6)
                                
                                Divider()
                                
                                // Current location info card takes up 40%
                                CurrentLocationCard(
                                    trackingService: trackingService,
                                    visits: visits
                                )
                                .frame(height: geometry.size.height * 0.4)
                            }
                        }
                    case .analytics:
                        AnalyticsDashboardView(trackingService: trackingService, visits: visits)
                    }
                }
                
                // View mode navigation bar
                HStack(spacing: 0) {
                    ForEach(ViewMode.allCases, id: \.self) { mode in
                        ViewModeButton(
                            mode: mode,
                            isSelected: viewMode == mode,
                            onTap: { viewMode = mode }
                        )
                    }
                }
                .frame(height: 50)
                .background(Color(.systemGray6))
                .overlay(
                    Divider(), alignment: .top
                )
            }
            .navigationTitle("Location History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        Task {
                            await trackingService.logCurrentLocation()
                        }
                    }) {
                        Label("Log Location", systemImage: "mappin.circle.fill")
                    }
                    .disabled(trackingService.currentLocation == nil)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    // Settings button instead of play/stop
                    Button(action: {
                        showingSettings = true
                    }) {
                        Image(systemName: "gearshape.fill")
                            .foregroundColor(.blue)
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(
                    configuration: trackingService.configuration,
                    trackingService: trackingService,
                    visits: visits
                )
            }
        }
        .onAppear {
            trackingService.setModelContext(modelContext)
            
            // Initialize system categories if needed
            Task {
                await MainActor.run {
                    VisitCategory.initializeSystemCategories(in: modelContext)
                }
            }
        }
    }
}

// MARK: - Tracking Status Bar
struct TrackingStatusBar: View {
    @ObservedObject var trackingService: LocationTrackingService
    
    var body: some View {
        HStack(spacing: 16) {
            // Tracking state
            HStack(spacing: 8) {
                Circle()
                    .fill(trackingService.isTracking ? Color.green : Color.gray)
                    .frame(width: 8, height: 8)
                    .overlay(
                        Circle()
                            .stroke(Color.green.opacity(0.5), lineWidth: trackingService.isTracking ? 8 : 0)
                            .scaleEffect(trackingService.isTracking ? 2 : 1)
                            .opacity(trackingService.isTracking ? 0 : 1)
                            .animation(.easeOut(duration: 1).repeatForever(autoreverses: false), value: trackingService.isTracking)
                    )
                
                Text("Tracking Active")
                    .font(.caption)
                    .fontWeight(.medium)
            }
            
            Divider()
                .frame(height: 20)
            
            // Accuracy
            if let accuracy = trackingService.currentLocation?.horizontalAccuracy {
                HStack(spacing: 4) {
                    Image(systemName: "location.circle")
                        .font(.caption)
                    Text("±\(Int(accuracy))m")
                        .font(.caption)
                        .monospacedDigit()
                }
                .foregroundColor(accuracyColor(for: accuracy))
            }
            
            Divider()
                .frame(height: 20)
            
            // Battery impact
            HStack(spacing: 4) {
                Image(systemName: batteryIcon(for: trackingService.batteryImpact))
                    .font(.caption)
                Text(trackingService.batteryImpact.label)
                    .font(.caption)
            }
            
            Spacer()
            
            // Updates count
            Text("\(trackingService.totalUpdatesReceived) updates")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Material.bar)
    }
    
    private func accuracyColor(for accuracy: Double) -> Color {
        switch accuracy {
        case 0..<10: return .green
        case 10..<50: return .orange
        default: return .red
        }
    }
    
    private func batteryIcon(for impact: BatteryImpact) -> String {
        switch impact {
        case .low: return "battery.100"
        case .medium: return "battery.75"
        case .high: return "battery.50"
        case .critical: return "battery.25"
        }
    }
}

// MARK: - View Mode Button
struct ViewModeButton: View {
    let mode: MainView.ViewMode
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                Image(systemName: mode.icon)
                    .font(.system(size: 20))
                Text(mode.rawValue)
                    .font(.caption)
            }
            .foregroundColor(isSelected ? .blue : .gray)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Current Location Card
struct CurrentLocationCard: View {
    @ObservedObject var trackingService: LocationTrackingService
    let visits: [LocationVisit]
    
    var mostRecentVisit: LocationVisit? {
        visits.first
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Current location or active visit
                if let activeVisit = trackingService.activeVisit {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "location.fill")
                                .font(.title2)
                                .foregroundColor(.green)
                            
                            Text("Currently at")
                                .font(.headline)
                                .foregroundColor(.green)
                            
                            Spacer()
                        }
                        
                        LocationInfoView(visit: activeVisit)
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.green.opacity(0.1))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.green, lineWidth: 2)
                            )
                    )
                } else if let location = trackingService.currentLocation {
                    // Show current coordinates if no active visit
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "location.circle")
                                .font(.title2)
                                .foregroundColor(.blue)
                            
                            Text("Current Location")
                                .font(.headline)
                            
                            Spacer()
                        }
                        
                        // Coordinates
                        HStack {
                            Label("Coordinates", systemImage: "location")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            Spacer()
                            
                            Text(String(format: "%.6f, %.6f", 
                                      location.coordinate.latitude, 
                                      location.coordinate.longitude))
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        
                        // Accuracy
                        HStack {
                            Label("Accuracy", systemImage: "dot.radiowaves.left.and.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            Spacer()
                            
                            Text("±\(Int(location.horizontalAccuracy))m")
                                .font(.caption)
                                .fontWeight(.medium)
                        }
                        
                        // Last update
                        if let lastUpdate = trackingService.lastUpdateTime {
                            HStack {
                                Label("Last Update", systemImage: "clock")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                
                                Spacer()
                                
                                Text(lastUpdate, style: .relative)
                                    .font(.caption)
                            }
                        }
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                }
                
                // Recent visits
                if !visits.isEmpty && trackingService.activeVisit == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Recent Visits")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        ForEach(visits.prefix(3)) { visit in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(visit.placeName)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                    
                                    HStack {
                                        Text(visit.arrivalDate, style: .relative)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        
                                        if let duration = visit.duration {
                                            Text("•")
                                                .foregroundColor(.secondary)
                                            Text(formatDuration(duration))
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                }
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(.systemGray6))
                            )
                        }
                    }
                }
            }
            .padding()
        }
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

#Preview {
    MainView()
        .modelContainer(for: LocationVisit.self, inMemory: true)
}