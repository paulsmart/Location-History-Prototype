//
//  LocationMapView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import MapKit

struct LocationMapView: View {
    let visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    @State private var position: MapCameraPosition = .automatic
    @State private var selectedVisit: LocationVisit?
    @State private var showHeatmap = false
    @State private var showPath = true
    
    var visitAnnotations: [VisitAnnotation] {
        visits.map { VisitAnnotation(visit: $0) }
    }
    
    var heatmapRegions: [HeatmapRegion] {
        calculateHeatmapRegions()
    }
    
    var body: some View {
        ZStack {
            Map(position: $position, selection: $selectedVisit) {
                // Current location
                if let location = trackingService.currentLocation {
                    Annotation("Current Location", coordinate: location.coordinate) {
                        ZStack {
                            Circle()
                                .fill(Color.blue.opacity(0.3))
                                .frame(width: 30, height: 30)
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 12, height: 12)
                            Circle()
                                .stroke(Color.blue, lineWidth: 2)
                                .frame(width: 30, height: 30)
                                .scaleEffect(1.5)
                                .opacity(0)
                                .animation(.easeOut(duration: 1).repeatForever(autoreverses: false), value: trackingService.isTracking)
                        }
                    }
                }
                
                // Visit markers
                ForEach(visitAnnotations) { annotation in
                    Annotation(annotation.visit.placeName, 
                              coordinate: annotation.visit.coordinate,
                              anchor: .bottom) {
                        VisitMarker(visit: annotation.visit, isSelected: selectedVisit?.id == annotation.visit.id)
                            .onTapGesture {
                                selectedVisit = annotation.visit
                            }
                    }
                    .tag(annotation.visit)
                }
                
                // Path between visits if enabled
                if showPath && visits.count > 1 {
                    MapPolyline(coordinates: visits.map { $0.coordinate })
                        .stroke(Color.blue.opacity(0.5), lineWidth: 2)
                }
                
                // Heatmap overlay if enabled
                if showHeatmap {
                    ForEach(heatmapRegions) { region in
                        MapCircle(center: region.center, radius: region.radius)
                            .foregroundStyle(region.color.opacity(region.intensity))
                            .mapOverlayLevel(level: .aboveRoads)
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
            }
            
            // Map controls overlay
            VStack {
                HStack {
                    Spacer()
                    
                    VStack(spacing: 8) {
                        // Path toggle
                        Button(action: { showPath.toggle() }) {
                            Image(systemName: showPath ? "point.topleft.down.to.point.bottomright.curvepath.fill" : "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.title3)
                                .foregroundColor(.blue)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color(.systemBackground)))
                                .shadow(radius: 2)
                        }
                        
                        // Heatmap toggle
                        Button(action: { showHeatmap.toggle() }) {
                            Image(systemName: showHeatmap ? "square.grid.3x3.fill" : "square.grid.3x3")
                                .font(.title3)
                                .foregroundColor(.blue)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color(.systemBackground)))
                                .shadow(radius: 2)
                        }
                        
                        // Center on visits
                        Button(action: centerOnVisits) {
                            Image(systemName: "viewfinder")
                                .font(.title3)
                                .foregroundColor(.blue)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color(.systemBackground)))
                                .shadow(radius: 2)
                        }
                    }
                    .padding()
                }
                
                Spacer()
                
                // Selected visit info
                if let visit = selectedVisit {
                    VisitInfoCard(visit: visit)
                        .padding()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .onAppear {
            centerOnVisits()
        }
    }
    
    private func centerOnVisits() {
        if !visits.isEmpty {
            // Center on visits
            let coordinates = visits.map { $0.coordinate }
            let minLat = coordinates.map { $0.latitude }.min()!
            let maxLat = coordinates.map { $0.latitude }.max()!
            let minLon = coordinates.map { $0.longitude }.min()!
            let maxLon = coordinates.map { $0.longitude }.max()!
            
            let center = CLLocationCoordinate2D(
                latitude: (minLat + maxLat) / 2,
                longitude: (minLon + maxLon) / 2
            )
            
            let span = MKCoordinateSpan(
                latitudeDelta: max((maxLat - minLat) * 1.5, 0.01),
                longitudeDelta: max((maxLon - minLon) * 1.5, 0.01)
            )
            
            position = .region(MKCoordinateRegion(center: center, span: span))
        } else if let currentLocation = trackingService.currentLocation {
            // No visits yet, center on current location
            position = .region(MKCoordinateRegion(
                center: currentLocation.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
            ))
        }
    }
    
    private func calculateHeatmapRegions() -> [HeatmapRegion] {
        guard !visits.isEmpty else { return [] }
        
        // Group visits by proximity
        let gridSize = 0.001 // Approximately 111 meters
        var densityGrid: [String: (coordinate: CLLocationCoordinate2D, visits: [LocationVisit], totalDuration: TimeInterval)] = [:]
        
        for visit in visits {
            let gridLat = round(visit.latitude / gridSize) * gridSize
            let gridLon = round(visit.longitude / gridSize) * gridSize
            let key = "\(gridLat),\(gridLon)"
            
            if densityGrid[key] != nil {
                densityGrid[key]!.visits.append(visit)
                densityGrid[key]!.totalDuration += visit.duration ?? 0
            } else {
                densityGrid[key] = (
                    coordinate: CLLocationCoordinate2D(latitude: gridLat, longitude: gridLon),
                    visits: [visit],
                    totalDuration: visit.duration ?? 0
                )
            }
        }
        
        // Calculate max duration for normalization
        let maxDuration = densityGrid.values.map { $0.totalDuration }.max() ?? 1
        let maxVisitCount = densityGrid.values.map { $0.visits.count }.max() ?? 1
        
        // Create heatmap regions
        return densityGrid.values.compactMap { gridData in
            let visitCountScore = Double(gridData.visits.count) / Double(maxVisitCount)
            let durationScore = gridData.totalDuration / maxDuration
            let intensity = (visitCountScore + durationScore) / 2
            
            // Only show regions with meaningful activity
            guard intensity > 0.1 else { return nil }
            
            // Adjust radius based on intensity
            let baseRadius = 100.0 // meters
            let radius = baseRadius + (baseRadius * intensity)
            
            return HeatmapRegion(
                id: UUID(),
                center: gridData.coordinate,
                radius: radius,
                intensity: intensity,
                visitCount: gridData.visits.count,
                totalDuration: gridData.totalDuration
            )
        }
    }
}

// MARK: - Heatmap Region
struct HeatmapRegion: Identifiable {
    let id: UUID
    let center: CLLocationCoordinate2D
    let radius: CLLocationDistance
    let intensity: Double
    let visitCount: Int
    let totalDuration: TimeInterval
    
    var color: Color {
        // Create gradient from blue (cold) to red (hot)
        switch intensity {
        case 0..<0.25:
            return .blue
        case 0.25..<0.5:
            return .green
        case 0.5..<0.75:
            return .orange
        default:
            return .red
        }
    }
}

// MARK: - Visit Annotation
struct VisitAnnotation: Identifiable {
    let id = UUID()
    let visit: LocationVisit
}

// MARK: - Visit Marker
struct VisitMarker: View {
    let visit: LocationVisit
    let isSelected: Bool
    
    var body: some View {
        ZStack {
            // Outer ring showing confidence
            Circle()
                .stroke(visit.confidence.color, lineWidth: 3)
                .frame(width: isSelected ? 40 : 30, height: isSelected ? 40 : 30)
                .opacity(0.8)
            
            // Inner circle
            Circle()
                .fill(visit.confidence.color)
                .frame(width: isSelected ? 30 : 20, height: isSelected ? 30 : 20)
            
            // Icon
            Image(systemName: iconForVisit(visit))
                .font(.system(size: isSelected ? 16 : 12))
                .foregroundColor(.white)
        }
        .scaleEffect(isSelected ? 1.2 : 1.0)
        .animation(.spring(response: 0.3), value: isSelected)
    }
    
    private func iconForVisit(_ visit: LocationVisit) -> String {
        // You could determine icon based on category
        if let category = visit.placeCategory {
            switch category {
            case let cat where cat.contains("restaurant"): return "fork.knife"
            case let cat where cat.contains("cafe"): return "cup.and.saucer"
            case let cat where cat.contains("store"): return "cart"
            case let cat where cat.contains("fitness"): return "figure.walk"
            case let cat where cat.contains("transport"): return "tram"
            default: return "mappin"
            }
        }
        return "mappin"
    }
}

// MARK: - Visit Info Card
struct VisitInfoCard: View {
    let visit: LocationVisit
    
    var body: some View {
        LocationInfoView(visit: visit)
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemBackground))
                    .shadow(radius: 4)
            )
    }
}

// MARK: - Confidence Indicator
struct ConfidenceIndicator: View {
    let confidence: Double
    let accuracy: Double
    
    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: confidence)
                .stroke(
                    AngularGradient(
                        colors: [.red, .orange, .yellow, .green],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 4, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 50, height: 50)
            
            VStack(spacing: 0) {
                Text("\(Int(confidence * 100))%")
                    .font(.caption2.bold())
                Text("±\(Int(accuracy))m")
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
            }
        }
    }
}