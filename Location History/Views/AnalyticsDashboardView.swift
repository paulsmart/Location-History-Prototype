//
//  AnalyticsDashboardView.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import Charts
import CoreLocation

struct AnalyticsDashboardView: View {
    @ObservedObject var trackingService: LocationTrackingService
    let visits: [LocationVisit]
    @State private var selectedTimeRange: TimeRange = .week
    @State private var selectedMetric: MetricType = .accuracy
    
    // Cached computations
    @State private var cachedChartData: [(date: Date, value: Double)] = []
    @State private var cachedTopPlaces: [(place: String, count: Int, duration: TimeInterval)] = []
    @State private var cacheKey: String = ""
    
    enum TimeRange: String, CaseIterable {
        case today = "Today"
        case week = "Week"
        case month = "Month"
        case all = "All"
    }
    
    enum MetricType: String, CaseIterable {
        case accuracy = "Accuracy"
        case visits = "Visits"
        case duration = "Duration"
        case battery = "Battery"
    }
    
    var filteredVisits: [LocationVisit] {
        let calendar = Calendar.current
        let now = Date()
        
        switch selectedTimeRange {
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
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header with current stats
                CurrentStatsHeader(
                    trackingService: trackingService,
                    visits: filteredVisits
                )
                
                // Time range and metric selectors
                VStack(spacing: 12) {
                    Picker("Time Range", selection: $selectedTimeRange) {
                        ForEach(TimeRange.allCases, id: \.self) { range in
                            Text(range.rawValue).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    Picker("Metric", selection: $selectedMetric) {
                        ForEach(MetricType.allCases, id: \.self) { metric in
                            Text(metric.rawValue).tag(metric)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal)
                
                // Main chart
                MainAnalyticsChart(
                    visits: filteredVisits,
                    metric: selectedMetric,
                    timeRange: selectedTimeRange
                )
                .frame(height: 250)
                .padding(.horizontal)
                
                // Key metrics grid
                KeyMetricsGrid(visits: filteredVisits)
                    .padding(.horizontal)
                
                // Place statistics
                PlaceStatistics(visits: filteredVisits)
                    .padding(.horizontal)
                
                // Activity heatmap
                ActivityHeatmap(visits: filteredVisits)
                    .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .navigationTitle("Analytics")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Current Stats Header
struct CurrentStatsHeader: View {
    @ObservedObject var trackingService: LocationTrackingService
    let visits: [LocationVisit]
    
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                StatCard(
                    title: "Active",
                    value: trackingService.isTracking ? "Tracking" : "Paused",
                    icon: "location.circle.fill",
                    color: trackingService.isTracking ? .green : .gray
                )
                
                StatCard(
                    title: "Accuracy",
                    value: "±\(Int(trackingService.currentAccuracy))m",
                    icon: "dot.radiowaves.left.and.right",
                    color: accuracyColor(trackingService.currentAccuracy)
                )
            }
            
            HStack {
                StatCard(
                    title: "Today",
                    value: "\(todayVisitCount) visits",
                    icon: "mappin.circle",
                    color: .blue
                )
                
                StatCard(
                    title: "Battery",
                    value: "\(Int(trackingService.batteryImpact.estimatedDrain))%/hr",
                    icon: "battery.75",
                    color: batteryColor(trackingService.batteryImpact)
                )
            }
        }
        .padding(.horizontal)
    }
    
    private var todayVisitCount: Int {
        visits.filter { Calendar.current.isDateInToday($0.arrivalDate) }.count
    }
    
    private func accuracyColor(_ accuracy: Double) -> Color {
        switch accuracy {
        case 0..<10: return .green
        case 10..<50: return .orange
        default: return .red
        }
    }
    
    private func batteryColor(_ impact: BatteryImpact) -> Color {
        switch impact {
        case .low: return .green
        case .medium: return .orange
        case .high, .critical: return .red
        }
    }
}

// MARK: - Stat Card
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                Spacer()
            }
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            
            Text(value)
                .font(.title3)
                .fontWeight(.semibold)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
}

// MARK: - Main Analytics Chart
struct MainAnalyticsChart: View {
    let visits: [LocationVisit]
    let metric: AnalyticsDashboardView.MetricType
    let timeRange: AnalyticsDashboardView.TimeRange
    
    @State private var cachedChartData: [(date: Date, value: Double)] = []
    @State private var cacheKey: String = ""
    
    var chartData: [(date: Date, value: Double)] {
        let newKey = "\(metric)-\(timeRange)-\(visits.count)"
        if newKey != cacheKey {
            cacheKey = newKey
            updateChartDataCache()
        }
        return cachedChartData
    }
    
    private func updateChartDataCache() {
        Task.detached(priority: .userInitiated) {
            let data: [(Date, Double)]
            switch metric {
            case .accuracy:
                data = await getAccuracyData()
            case .visits:
                data = await getVisitCountData()
            case .duration:
                data = await getDurationData()
            case .battery:
                data = await getBatteryData()
            }
            
            await MainActor.run {
                self.cachedChartData = data
            }
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(metric.rawValue)
                .font(.headline)
            
            if !chartData.isEmpty {
                Chart(chartData, id: \.date) { item in
                    LineMark(
                        x: .value("Time", item.date),
                        y: .value(metric.rawValue, item.value)
                    )
                    .foregroundStyle(.blue)
                    
                    AreaMark(
                        x: .value("Time", item.date),
                        y: .value(metric.rawValue, item.value)
                    )
                    .foregroundStyle(.blue.opacity(0.1))
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: getStrideComponent())) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: getDateFormat())
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let val = value.as(Double.self) {
                                Text(formatYValue(val))
                            }
                        }
                    }
                }
            } else {
                VStack {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No data available")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
    
    private func getAccuracyData() async -> [(Date, Double)] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: visits) { visit in
            calendar.startOfDay(for: visit.arrivalDate)
        }
        
        return grouped.map { date, dayVisits -> (Date, Double) in
            let accuracies = dayVisits.map { $0.horizontalAccuracy }
            let sum = accuracies.reduce(0, +)
            let avgAccuracy = sum / Double(dayVisits.count)
            return (date, avgAccuracy)
        }.sorted { $0.0 < $1.0 }
    }
    
    private func getVisitCountData() async -> [(Date, Double)] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: visits) { visit in
            calendar.startOfDay(for: visit.arrivalDate)
        }
        
        return grouped.map { date, dayVisits in
            (date, Double(dayVisits.count))
        }.sorted { $0.0 < $1.0 }
    }
    
    private func getDurationData() async -> [(Date, Double)] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: visits) { visit in
            calendar.startOfDay(for: visit.arrivalDate)
        }
        
        return grouped.map { date, dayVisits in
            let totalDuration = dayVisits.compactMap { $0.duration }.reduce(0, +)
            return (date, totalDuration / 3600) // Convert to hours
        }.sorted { $0.0 < $1.0 }
    }
    
    private func getBatteryData() async -> [(Date, Double)] {
        // Simulated battery data - in production would come from actual measurements
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: visits) { visit in
            calendar.startOfDay(for: visit.arrivalDate)
        }
        
        return grouped.map { date, dayVisits in
            // Estimate based on visit count and tracking time
            let estimatedDrain = Double(dayVisits.count) * 0.5 + 2.0
            return (date, estimatedDrain)
        }.sorted { $0.0 < $1.0 }
    }
    
    private func getStrideComponent() -> Calendar.Component {
        switch timeRange {
        case .today: return .hour
        case .week: return .day
        case .month: return .weekOfMonth
        case .all: return .month
        }
    }
    
    private func getDateFormat() -> Date.FormatStyle {
        switch timeRange {
        case .today: return .dateTime.hour()
        case .week: return .dateTime.weekday(.abbreviated)
        case .month: return .dateTime.day()
        case .all: return .dateTime.month(.abbreviated)
        }
    }
    
    private func formatYValue(_ value: Double) -> String {
        switch metric {
        case .accuracy: return "±\(Int(value))m"
        case .visits: return "\(Int(value))"
        case .duration: return "\(Int(value))h"
        case .battery: return "\(Int(value))%"
        }
    }
}

// MARK: - Key Metrics Grid
struct KeyMetricsGrid: View {
    let visits: [LocationVisit]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Key Metrics")
                .font(.headline)
            
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                MetricTile(
                    title: "Avg Accuracy",
                    value: String(format: "±%.1fm", averageAccuracy),
                    trend: accuracyTrend
                )
                
                MetricTile(
                    title: "Detection Rate",
                    value: String(format: "%.0f%%", placeDetectionRate * 100),
                    trend: detectionTrend
                )
                
                MetricTile(
                    title: "Avg Duration",
                    value: formatDuration(averageDuration),
                    trend: .neutral
                )
                
                MetricTile(
                    title: "Total Distance",
                    value: String(format: "%.1f km", totalDistance / 1000),
                    trend: .neutral
                )
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
    
    private var averageAccuracy: Double {
        guard !visits.isEmpty else { return 0 }
        return visits.map { $0.horizontalAccuracy }.reduce(0, +) / Double(visits.count)
    }
    
    private var placeDetectionRate: Double {
        guard !visits.isEmpty else { return 0 }
        let successful = visits.filter { $0.placeName != "Unknown Location" && $0.placeName != "Location" }.count
        return Double(successful) / Double(visits.count)
    }
    
    private var averageDuration: TimeInterval {
        let durations = visits.compactMap { $0.duration }
        guard !durations.isEmpty else { return 0 }
        return durations.reduce(0, +) / Double(durations.count)
    }
    
    private var totalDistance: Double {
        guard visits.count > 1 else { return 0 }
        
        var distance = 0.0
        for i in 1..<visits.count {
            let from = CLLocation(latitude: visits[i-1].latitude, longitude: visits[i-1].longitude)
            let to = CLLocation(latitude: visits[i].latitude, longitude: visits[i].longitude)
            distance += from.distance(from: to)
        }
        return distance
    }
    
    private var accuracyTrend: MetricTrend {
        // Compare recent accuracy to overall
        guard visits.count > 10 else { return .neutral }
        let recent = visits.prefix(10).map { $0.horizontalAccuracy }.reduce(0, +) / 10
        return recent < averageAccuracy ? .improving : .declining
    }
    
    private var detectionTrend: MetricTrend {
        guard visits.count > 10 else { return .neutral }
        let recentRate = Double(visits.prefix(10).filter { $0.placeName != "Unknown Location" }.count) / 10
        return recentRate > placeDetectionRate ? .improving : .declining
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

// MARK: - Metric Tile
struct MetricTile: View {
    let title: String
    let value: String
    let trend: MetricTrend
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                if trend != .neutral {
                    Image(systemName: trend == .improving ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .font(.caption)
                        .foregroundColor(trend == .improving ? .green : .red)
                }
            }
            
            Text(value)
                .font(.title3)
                .fontWeight(.semibold)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray5)))
    }
}

enum MetricTrend {
    case improving, declining, neutral
}

// MARK: - Place Statistics
struct PlaceStatistics: View {
    let visits: [LocationVisit]
    
    var topPlaces: [(place: String, count: Int, duration: TimeInterval)] {
        let grouped = Dictionary(grouping: visits.filter { $0.placeName != "Unknown Location" }) { $0.placeName }
        
        return grouped.map { place, placeVisits in
            let totalDuration = placeVisits.compactMap { $0.duration }.reduce(0, +)
            return (place, placeVisits.count, totalDuration)
        }
        .sorted { $0.count > $1.count }
        .prefix(5)
        .map { $0 }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top Places")
                .font(.headline)
            
            ForEach(topPlaces, id: \.place) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.place)
                            .font(.subheadline)
                            .lineLimit(1)
                        
                        HStack(spacing: 12) {
                            Label("\(item.count) visits", systemImage: "mappin.circle")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            Label(formatDuration(item.duration), systemImage: "clock")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Spacer()
                }
                .padding(.vertical, 4)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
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

// MARK: - Activity Heatmap
struct ActivityHeatmap: View {
    let visits: [LocationVisit]
    
    var hourlyActivity: [Int: Int] {
        var activity = [Int: Int]()
        for hour in 0..<24 {
            activity[hour] = 0
        }
        
        for visit in visits {
            let hour = Calendar.current.component(.hour, from: visit.arrivalDate)
            activity[hour, default: 0] += 1
        }
        
        return activity
    }
    
    var maxActivity: Int {
        hourlyActivity.values.max() ?? 1
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Activity by Hour")
                .font(.headline)
            
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
                ForEach(0..<24, id: \.self) { hour in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(activityColor(for: hour))
                            .frame(height: 30)
                            .overlay(
                                Text("\(hour)")
                                    .font(.caption2)
                                    .foregroundColor(.white)
                            )
                        
                        Text("\(hourlyActivity[hour] ?? 0)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
    }
    
    private func activityColor(for hour: Int) -> Color {
        let activity = hourlyActivity[hour] ?? 0
        let intensity = Double(activity) / Double(maxActivity)
        
        if intensity == 0 {
            return Color(.systemGray5)
        } else if intensity < 0.25 {
            return .blue.opacity(0.3)
        } else if intensity < 0.5 {
            return .blue.opacity(0.5)
        } else if intensity < 0.75 {
            return .blue.opacity(0.7)
        } else {
            return .blue
        }
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        AnalyticsDashboardView(
            trackingService: LocationTrackingService(),
            visits: []
        )
    }
}