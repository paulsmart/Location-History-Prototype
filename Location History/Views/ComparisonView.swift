//
//  ComparisonView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import CoreLocation

struct ComparisonView: View {
    let visits: [LocationVisit]
    @State private var selectedConfigs: Set<UUID> = []
    @State private var configurations: [TrackingConfiguration] = [
        .highAccuracy,
        .balanced,
        .batterySaver
    ]
    @State private var timeRange: TimeRange = .today
    
    enum TimeRange: String, CaseIterable {
        case today = "Today"
        case week = "This Week"
        case month = "This Month"
        case all = "All Time"
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Time range selector
            Picker("Time Range", selection: $timeRange) {
                ForEach(TimeRange.allCases, id: \.self) { range in
                    Text(range.rawValue).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .padding()
            
            // Configuration cards
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(configurations, id: \.id) { config in
                        ConfigurationCard(
                            config: config,
                            metrics: calculateMetrics(for: config),
                            isSelected: selectedConfigs.contains(config.id),
                            onTap: {
                                if selectedConfigs.contains(config.id) {
                                    selectedConfigs.remove(config.id)
                                } else {
                                    selectedConfigs.insert(config.id)
                                }
                            }
                        )
                    }
                    
                    // Add new configuration
                    Button(action: addConfiguration) {
                        VStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.largeTitle)
                                .foregroundColor(.blue)
                            Text("Add Config")
                                .font(.caption)
                        }
                        .frame(width: 120, height: 140)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.systemGray5))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(style: StrokeStyle(lineWidth: 2, dash: [5]))
                                        .foregroundColor(.blue.opacity(0.5))
                                )
                        )
                    }
                }
                .padding(.horizontal)
            }
            .frame(height: 160)
            
            // Comparison metrics
            if selectedConfigs.count >= 2 {
                ScrollView {
                    VStack(spacing: 20) {
                        ComparisonMetricsSection(
                            title: "Accuracy Comparison",
                            configs: configurations.filter { selectedConfigs.contains($0.id) },
                            visits: filteredVisits,
                            metricsForConfig: calculateMetrics
                        )
                        
                        BatteryComparisonChart(
                            configs: configurations.filter { selectedConfigs.contains($0.id) },
                            metricsForConfig: calculateMetrics
                        )
                        
                        PlaceDetectionComparison(
                            configs: configurations.filter { selectedConfigs.contains($0.id) },
                            visits: filteredVisits,
                            metricsForConfig: calculateMetrics
                        )
                    }
                    .padding()
                }
            } else {
                VStack(spacing: 20) {
                    Image(systemName: "arrow.left.arrow.right.circle")
                        .font(.system(size: 60))
                        .foregroundColor(.secondary)
                    Text("Select at least 2 configurations to compare")
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
    
    private var filteredVisits: [LocationVisit] {
        // Filter visits based on time range
        let calendar = Calendar.current
        let now = Date()
        
        switch timeRange {
        case .today:
            return visits.filter { calendar.isDateInToday($0.arrivalDate) }
        case .week:
            guard let weekAgo = calendar.date(byAdding: .weekOfYear, value: -1, to: now) else { return visits }
            return visits.filter { $0.arrivalDate >= weekAgo }
        case .month:
            guard let monthAgo = calendar.date(byAdding: .month, value: -1, to: now) else { return visits }
            return visits.filter { $0.arrivalDate >= monthAgo }
        case .all:
            return visits
        }
    }
    
    private func calculateMetrics(for config: TrackingConfiguration) -> ConfigurationMetrics {
        // Calculate real metrics from visits that match this configuration
        let configVisits = filteredVisits.filter { visit in
            // Match visits by tracking mode (stored in visit)
            visit.trackingMode == config.trackingMode.rawValue
        }
        
        // If no visits for this config, return estimated values
        guard !configVisits.isEmpty else {
            return ConfigurationMetrics(
                averageAccuracy: config.desiredAccuracy,
                batteryDrainPerHour: config.adaptivePowerMode ? 2.5 : 4.8,
                placeDetectionRate: 0.0,
                updateFrequency: 0,
                visitCount: 0,
                totalDuration: 0
            )
        }
        
        // Calculate average accuracy from actual visits
        let avgAccuracy = configVisits.map { $0.horizontalAccuracy }.reduce(0, +) / Double(configVisits.count)
        
        // Calculate place detection rate
        let successfulDetections = configVisits.filter { $0.placeName != "Unknown Location" && $0.placeName != "Location" }.count
        let detectionRate = Double(successfulDetections) / Double(configVisits.count)
        
        // Calculate total duration
        let totalDuration = configVisits.compactMap { $0.duration }.reduce(0, +)
        
        // Estimate battery drain based on accuracy and mode
        let batteryDrain = estimateBatteryDrain(accuracy: config.desiredAccuracy, adaptive: config.adaptivePowerMode)
        
        // Calculate update frequency (visits per hour)
        let timeSpan = (configVisits.last?.arrivalDate.timeIntervalSince(configVisits.first?.arrivalDate ?? Date()) ?? 3600)
        let updateFreq = timeSpan > 0 ? Int(Double(configVisits.count) / (timeSpan / 3600)) : 0
        
        return ConfigurationMetrics(
            averageAccuracy: avgAccuracy,
            batteryDrainPerHour: batteryDrain,
            placeDetectionRate: detectionRate,
            updateFrequency: updateFreq,
            visitCount: configVisits.count,
            totalDuration: totalDuration
        )
    }
    
    private func estimateBatteryDrain(accuracy: CLLocationAccuracy, adaptive: Bool) -> Double {
        var baseDrain: Double
        switch accuracy {
        case kCLLocationAccuracyBestForNavigation: baseDrain = 6.0
        case kCLLocationAccuracyBest: baseDrain = 4.5
        case kCLLocationAccuracyNearestTenMeters: baseDrain = 3.0
        case kCLLocationAccuracyHundredMeters: baseDrain = 2.0
        case kCLLocationAccuracyKilometer: baseDrain = 1.0
        default: baseDrain = 2.5
        }
        
        return adaptive ? baseDrain * 0.7 : baseDrain
    }
    
    private func addConfiguration() {
        let newConfig = TrackingConfiguration()
        newConfig.name = "Custom \(configurations.count - 2)"
        configurations.append(newConfig)
    }
}

// MARK: - Configuration Card
struct ConfigurationCard: View {
    let config: TrackingConfiguration
    let metrics: ConfigurationMetrics
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(config.name)
                        .font(.headline)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.blue)
                    }
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "location.circle")
                            .font(.caption)
                        Text("±\(Int(metrics.averageAccuracy))m")
                            .font(.caption)
                    }
                    
                    HStack {
                        Image(systemName: "battery.75")
                            .font(.caption)
                        Text("\(String(format: "%.1f", metrics.batteryDrainPerHour))%/hr")
                            .font(.caption)
                    }
                    
                    HStack {
                        Image(systemName: "mappin.circle")
                            .font(.caption)
                        Text("\(Int(metrics.placeDetectionRate * 100))%")
                            .font(.caption)
                    }
                    
                    if metrics.visitCount > 0 {
                        HStack {
                            Image(systemName: "number.circle")
                                .font(.caption)
                            Text("\(metrics.visitCount) visits")
                                .font(.caption)
                        }
                    }
                }
                .foregroundColor(.secondary)
                
                // Mode indicator
                Text(config.trackingMode.rawValue)
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.blue.opacity(0.1)))
            }
            .padding()
            .frame(width: 140, height: 140)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? Color.blue : Color(.systemGray4), lineWidth: isSelected ? 2 : 1)
                    )
            )
            .shadow(radius: isSelected ? 4 : 2)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Metrics Display
struct ComparisonMetricsSection: View {
    let title: String
    let configs: [TrackingConfiguration]
    let visits: [LocationVisit]
    let metricsForConfig: (TrackingConfiguration) -> ConfigurationMetrics
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            
            VStack(spacing: 8) {
                ForEach(configs, id: \.id) { config in
                    HStack {
                        Text(config.name)
                            .font(.subheadline)
                            .frame(width: 100, alignment: .leading)
                        
                        // Accuracy bar
                        GeometryReader { geometry in
                            let accuracy = getAverageAccuracy(for: config)
                            let normalizedAccuracy = min(accuracy / 100, 1.0)
                            
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.gray.opacity(0.2))
                                
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(accuracyColor(accuracy))
                                    .frame(width: geometry.size.width * (1 - normalizedAccuracy))
                            }
                            .overlay(
                                Text("±\(Int(accuracy))m")
                                    .font(.caption)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8),
                                alignment: .trailing
                            )
                        }
                        .frame(height: 30)
                    }
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
    
    private func getAverageAccuracy(for config: TrackingConfiguration) -> Double {
        let metrics = metricsForConfig(config)
        return metrics.visitCount > 0 ? metrics.averageAccuracy : config.desiredAccuracy
    }
    
    private func accuracyColor(_ accuracy: Double) -> Color {
        switch accuracy {
        case 0..<10: return .green
        case 10..<50: return .orange
        default: return .red
        }
    }
}

// MARK: - Battery Comparison
struct BatteryComparisonChart: View {
    let configs: [TrackingConfiguration]
    let metricsForConfig: (TrackingConfiguration) -> ConfigurationMetrics
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Battery Impact")
                .font(.headline)
            
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(configs, id: \.id) { config in
                    VStack {
                        // Battery bar
                        RoundedRectangle(cornerRadius: 4)
                            .fill(batteryColor(for: config))
                            .frame(width: 50, height: CGFloat(getBatteryDrain(for: config) * 20))
                        
                        Text("\(String(format: "%.1f", getBatteryDrain(for: config)))%")
                            .font(.caption2)
                            .monospacedDigit()
                        
                        Text(config.name)
                            .font(.caption)
                            .lineLimit(1)
                            .frame(width: 80)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            
            Text("Battery drain per hour")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
    
    private func getBatteryDrain(for config: TrackingConfiguration) -> Double {
        let metrics = metricsForConfig(config)
        return metrics.batteryDrainPerHour
    }
    
    private func batteryColor(for config: TrackingConfiguration) -> Color {
        let drain = getBatteryDrain(for: config)
        switch drain {
        case 0..<2: return .green
        case 2..<4: return .orange
        default: return .red
        }
    }
}

// MARK: - Place Detection Comparison
struct PlaceDetectionComparison: View {
    let configs: [TrackingConfiguration]
    let visits: [LocationVisit]
    let metricsForConfig: (TrackingConfiguration) -> ConfigurationMetrics
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Place Detection Success Rate")
                .font(.headline)
            
            ForEach(configs, id: \.id) { config in
                HStack {
                    Text(config.name)
                        .font(.subheadline)
                        .frame(width: 100, alignment: .leading)
                    
                    // Success rate ring
                    ZStack {
                        Circle()
                            .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                            .frame(width: 60, height: 60)
                        
                        Circle()
                            .trim(from: 0, to: getDetectionRate(for: config))
                            .stroke(Color.green, lineWidth: 8)
                            .frame(width: 60, height: 60)
                            .rotationEffect(.degrees(-90))
                        
                        Text("\(Int(getDetectionRate(for: config) * 100))%")
                            .font(.caption.bold())
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(getSuccessfulDetections(for: config)) successful")
                            .font(.caption)
                            .foregroundColor(.green)
                        Text("\(getFailedDetections(for: config)) failed")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
    
    private func getDetectionRate(for config: TrackingConfiguration) -> Double {
        let metrics = metricsForConfig(config)
        return metrics.placeDetectionRate
    }
    
    private func getSuccessfulDetections(for config: TrackingConfiguration) -> Int {
        let metrics = metricsForConfig(config)
        return Int(Double(metrics.visitCount) * metrics.placeDetectionRate)
    }
    
    private func getFailedDetections(for config: TrackingConfiguration) -> Int {
        let metrics = metricsForConfig(config)
        return metrics.visitCount - getSuccessfulDetections(for: config)
    }
}

// MARK: - Supporting Types
struct ConfigurationMetrics {
    let averageAccuracy: Double
    let batteryDrainPerHour: Double
    let placeDetectionRate: Double
    let updateFrequency: Int
    let visitCount: Int
    let totalDuration: TimeInterval
}