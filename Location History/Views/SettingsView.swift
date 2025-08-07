//
//  SettingsView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import CoreLocation
import SwiftData

struct SettingsView: View {
    @ObservedObject var configuration: TrackingConfiguration
    @ObservedObject var trackingService: LocationTrackingService
    let visits: [LocationVisit]
    @State private var showAdvancedSettings = false
    @Environment(\.dismiss) private var dismiss
    @State private var trackingPaused = false
    @State private var showingAPIKeys = false
    @State private var showingMigrationView = false
    @AppStorage("journalDisplayMode") private var journalDisplayMode = "comfortable"
    @AppStorage("showTravelSegments") private var showTravelSegments = true
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Tracking Control
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Tracking Control")
                            .font(.headline)
                        
                        HStack {
                            Image(systemName: trackingPaused ? "pause.circle.fill" : "location.circle.fill")
                                .font(.title2)
                                .foregroundColor(trackingPaused ? .orange : .green)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(trackingPaused ? "Tracking Paused" : "Tracking Active")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                Text(trackingPaused ? 
                                     "Location history is not being recorded" : 
                                     "Your location is being tracked automatically")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Toggle("", isOn: .init(
                                get: { !trackingPaused },
                                set: { trackingPaused = !$0 }
                            ))
                            .labelsHidden()
                        }
                        
                        if trackingPaused {
                            Text("Note: Pausing tracking will stop recording your location history. You can resume tracking at any time.")
                                .font(.caption)
                                .foregroundColor(.orange)
                                .padding(.top, 4)
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Presets
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Quick Presets")
                                .font(.headline)
                            
                            Spacer()
                            
                            if configuration.name == "Journaling" {
                                Label("Journaling Mode Active", systemImage: "book.fill")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule()
                                            .fill(Color.blue.opacity(0.1))
                                    )
                            }
                        }
                        
                        HStack(spacing: 12) {
                            PresetButton(
                                title: "Journaling",
                                icon: "book.fill",
                                isActive: configuration.name == "Journaling"
                            ) {
                                applyPreset(.journaling)
                            }
                            
                            PresetButton(
                                title: "High\nAccuracy",
                                icon: "location.circle.fill",
                                isActive: configuration.name == "High Accuracy"
                            ) {
                                applyPreset(.highAccuracy)
                            }
                            
                            PresetButton(
                                title: "Battery\nSaver",
                                icon: "battery.100",
                                isActive: configuration.name == "Battery Saver"
                            ) {
                                applyPreset(.batterySaver)
                            }
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Primary Controls
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Tracking Precision")
                            .font(.headline)
                        
                        // Accuracy slider
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Location Accuracy")
                                .font(.subheadline)
                            
                            AccuracySlider(accuracy: $configuration.desiredAccuracy)
                            
                            HStack {
                                Text("Current: \(configuration.accuracyLabel)")
                                    .font(.caption)
                                Spacer()
                                Text("Battery impact: \(batteryImpact(for: configuration.desiredAccuracy))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        // Distance filter
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Movement Threshold")
                                .font(.subheadline)
                            HStack {
                                Slider(value: $configuration.distanceFilter, in: 0...100, step: 5)
                                Text("\(Int(configuration.distanceFilter))m")
                                    .frame(width: 50)
                                    .monospacedDigit()
                            }
                            
                            DistanceFilterVisualization(distance: configuration.distanceFilter)
                                .frame(height: 60)
                        }
                        
                        // Tracking mode
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Update Mode")
                                .font(.subheadline)
                            
                            ForEach(TrackingMode.allCases, id: \.self) { mode in
                                TrackingModeOption(
                                    mode: mode,
                                    isSelected: configuration.trackingMode == mode,
                                    onTap: { configuration.trackingMode = mode }
                                )
                            }
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Place Resolution
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Place Detection")
                            .font(.headline)
                        
                        Toggle("Use Cloud Services", isOn: $configuration.useCloudPlaceResolution)
                        
                        Text("When enabled, uses Apple Maps and geocoding services for better place name accuracy. When disabled, only shows coordinates.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        // Visit duration threshold
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Minimum Visit Duration")
                                .font(.subheadline)
                            
                            Picker("Duration", selection: $configuration.minimumVisitDuration) {
                                Text("3 minutes").tag(180.0)
                                Text("5 minutes").tag(300.0)
                                Text("10 minutes").tag(600.0)
                                Text("15 minutes").tag(900.0)
                            }
                            .pickerStyle(.segmented)
                        }
                        
                        // Custom location radius
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Custom Location Matching Radius")
                                .font(.subheadline)
                            
                            HStack {
                                Slider(value: $configuration.customLocationRadius, in: 10...200, step: 10)
                                Text("\(Int(configuration.customLocationRadius))m")
                                    .frame(width: 50)
                                    .monospacedDigit()
                            }
                            
                            Text("Locations within this radius will share custom names")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Debugging Tools
                    VStack(spacing: 12) {
                        NavigationLink(destination: PlaceResolutionTestView()) {
                            Label("Test Place Resolution", systemImage: "map.circle")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        
                        Button(action: {
                            Task {
                                await CacheDebugHelper.clearCache()
                            }
                        }) {
                            Label("Clear Geocoding Cache", systemImage: "trash.circle")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        .foregroundColor(.red)
                        
                        Button(action: {
                            showingMigrationView = true
                        }) {
                            Label("Update All Past Data", systemImage: "arrow.triangle.2.circlepath")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        .foregroundColor(.blue)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Location Features
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Location Features")
                            .font(.headline)
                        
                        NavigationLink(destination: GeofenceView(visits: visits)) {
                            Label("Manage Geofences", systemImage: "location.circle")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        
                        NavigationLink(destination: ComparisonView(visits: visits)) {
                            Label("Compare Configurations", systemImage: "arrow.left.arrow.right")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        
                        Button(action: { showingAPIKeys = true }) {
                            Label("Third-Party API Keys", systemImage: "key.horizontal")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Journal Preferences
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Journal Preferences")
                            .font(.headline)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Display Mode")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            Picker("Journal Display Mode", selection: $journalDisplayMode) {
                                Label("Comfortable", systemImage: "rectangle.grid.1x2")
                                    .tag("comfortable")
                                Label("Dense", systemImage: "list.bullet")
                                    .tag("dense")
                                Label("Timeline", systemImage: "clock")
                                    .tag("timeline")
                            }
                            .pickerStyle(.segmented)
                            
                            Text(journalDisplayMode == "comfortable" ? 
                                 "Cards with photos and moods for emotional journaling" : 
                                 journalDisplayMode == "dense" ?
                                 "Compact list view for quick daily review" :
                                 "Google Maps-style timeline with map and travel segments")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .padding(.top, 4)
                        }
                        
                        // Show travel segments toggle (only visible in timeline mode)
                        if journalDisplayMode == "timeline" {
                            Divider()
                                .padding(.vertical, 8)
                            
                            Toggle(isOn: $showTravelSegments) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Show Travel Segments")
                                        .font(.subheadline)
                                    Text("Display walking, driving, and transit between visits")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Data Management
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Data Management")
                            .font(.headline)
                        
                        NavigationLink(destination: ImportView()) {
                            Label("Import from Day One", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        
                        NavigationLink(destination: ExportView(visits: visits)) {
                            Label("Export Location History", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        
                        NavigationLink(destination: PrivacyDashboardView(trackingService: trackingService)) {
                            Label("Privacy Dashboard", systemImage: "lock.shield")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        
                        NavigationLink(destination: AnalyticsDashboardView(trackingService: trackingService, visits: visits)) {
                            Label("Analytics Dashboard", systemImage: "chart.xyaxis.line")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Advanced Settings
                    DisclosureGroup("Advanced Settings", isExpanded: $showAdvancedSettings) {
                        VStack(spacing: 16) {
                            Toggle("Adaptive Power Mode", isOn: $configuration.adaptivePowerMode)
                            Toggle("Background Updates", isOn: $configuration.allowsBackgroundUpdates)
                            Toggle("Visit Monitoring", isOn: $configuration.visitMonitoringEnabled)
                            Toggle("Significant Location Changes", isOn: $configuration.significantLocationChangesEnabled)
                            Toggle("Debug Logging", isOn: $configuration.debugLoggingEnabled)
                            
                            // Battery thresholds
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Low Battery Threshold")
                                    .font(.subheadline)
                                HStack {
                                    Slider(value: $configuration.lowBatteryThreshold, in: 0.1...0.5)
                                    Text("\(Int(configuration.lowBatteryThreshold * 100))%")
                                        .frame(width: 50)
                                }
                            }
                        }
                        .padding(.top)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                }
                .padding()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingAPIKeys) {
                APIKeysSettingsView()
            }
            .sheet(isPresented: $showingMigrationView) {
                DataMigrationView()
            }
        }
    }
    
    private func applyPreset(_ preset: TrackingConfiguration) {
        configuration.desiredAccuracy = preset.desiredAccuracy
        configuration.distanceFilter = preset.distanceFilter
        configuration.trackingMode = preset.trackingMode
        configuration.adaptivePowerMode = preset.adaptivePowerMode
    }
    
    private func batteryImpact(for accuracy: CLLocationAccuracy) -> String {
        switch accuracy {
        case kCLLocationAccuracyBestForNavigation, kCLLocationAccuracyBest:
            return "High"
        case kCLLocationAccuracyNearestTenMeters:
            return "Medium"
        default:
            return "Low"
        }
    }
}

// MARK: - Components
struct PresetButton: View {
    let title: String
    let icon: String
    var isActive: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.largeTitle)
                Text(title)
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isActive ? Color.blue : Color.blue.opacity(0.1))
            )
            .foregroundColor(isActive ? .white : .blue)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isActive ? Color.blue : Color.clear, lineWidth: 2)
            )
        }
    }
}

struct AccuracySlider: View {
    @Binding var accuracy: CLLocationAccuracy
    
    let accuracyLevels: [(String, CLLocationAccuracy)] = [
        ("Nav", kCLLocationAccuracyBestForNavigation),
        ("Best", kCLLocationAccuracyBest),
        ("10m", kCLLocationAccuracyNearestTenMeters),
        ("100m", kCLLocationAccuracyHundredMeters),
        ("1km", kCLLocationAccuracyKilometer),
        ("3km", kCLLocationAccuracyThreeKilometers)
    ]
    
    var currentIndex: Int {
        accuracyLevels.firstIndex(where: { $0.1 == accuracy }) ?? 0
    }
    
    var body: some View {
        VStack(spacing: 4) {
            Slider(value: Binding(
                get: { Double(currentIndex) },
                set: { accuracy = accuracyLevels[Int($0)].1 }
            ), in: 0...5, step: 1)
            
            HStack {
                ForEach(0..<accuracyLevels.count, id: \.self) { index in
                    Text(accuracyLevels[index].0)
                        .font(.caption2)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct DistanceFilterVisualization: View {
    let distance: Double
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.blue.opacity(0.1))
                
                // Visual representation
                HStack(spacing: 0) {
                    // Person icon
                    Image(systemName: "figure.walk")
                        .foregroundColor(.blue)
                    
                    // Distance line
                    Rectangle()
                        .fill(Color.blue.opacity(0.5))
                        .frame(width: max(10, geometry.size.width * (distance / 100)))
                        .frame(height: 2)
                    
                    // Update point
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 8, height: 8)
                    
                    Spacer()
                }
                .padding()
            }
        }
    }
}

struct TrackingModeOption: View {
    let mode: TrackingMode
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.rawValue)
                        .font(.subheadline)
                        .foregroundColor(isSelected ? .white : .primary)
                    Text(mode.description)
                        .font(.caption)
                        .foregroundColor(isSelected ? .white.opacity(0.8) : .secondary)
                }
                
                Spacer()
                
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.white)
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.blue : Color(.systemGray5))
            )
        }
        .buttonStyle(.plain)
    }
}