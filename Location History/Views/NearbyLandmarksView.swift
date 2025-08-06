//
//  NearbyLandmarksView.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import MapKit
import CoreLocation

struct NearbyLandmarksView: View {
    let coordinate: CLLocationCoordinate2D
    @State private var landmarks: [NearbyLandmark] = []
    @State private var unifiedPlaces: [UnifiedPlace] = []
    @State private var groupedPlaces: [GroupedPlace] = []
    @State private var isLoading = true
    @State private var error: String?
    @State private var showingServiceFilter = false
    @State private var selectedServices: Set<GeocodingService> = Set(GeocodingService.allCases)
    
    // Cache for nearby places
    private static var nearbyPlacesCache = NSCache<NSString, CachedPlaces>()
    
    private class CachedPlaces {
        let unified: [UnifiedPlace]
        let grouped: [GroupedPlace]
        let landmarks: [NearbyLandmark]
        let timestamp: Date
        
        init(unified: [UnifiedPlace], grouped: [GroupedPlace], landmarks: [NearbyLandmark]) {
            self.unified = unified
            self.grouped = grouped
            self.landmarks = landmarks
            self.timestamp = Date()
        }
        
        var isExpired: Bool {
            Date().timeIntervalSince(timestamp) > 300 // 5 minutes
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Nearby Places")
                    .font(.headline)
                
                Spacer()
                
                Button(action: { showingServiceFilter = true }) {
                    Label("Services", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.caption)
                }
            }
            .padding(.horizontal)
            
            if isLoading {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Finding nearby places...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal)
            } else if let error = error {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(.horizontal)
            } else if landmarks.isEmpty {
                Text("No nearby places found")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        // Show grouped places if available
                        if !groupedPlaces.isEmpty {
                            ForEach(groupedPlaces.prefix(10)) { place in
                                GroupedLandmarkRow(place: place)
                                    .padding(.horizontal)
                            }
                        } else if !unifiedPlaces.isEmpty {
                            // Fallback to ungrouped view
                            let filteredPlaces = unifiedPlaces
                                .filter { selectedServices.contains($0.source) }
                                .sorted { $0.distance < $1.distance }
                                .prefix(10)
                            
                            ForEach(Array(filteredPlaces)) { place in
                                UnifiedLandmarkRow(place: place)
                                    .padding(.horizontal)
                            }
                        } else {
                            // Fallback to Apple-only results
                            ForEach(landmarks.prefix(10)) { landmark in
                                NearbyLandmarkRow(landmark: landmark)
                                    .padding(.horizontal)
                            }
                        }
                    }
                }
                .frame(maxHeight: 400)
            }
        }
        .task {
            await loadNearbyLandmarks()
        }
        .sheet(isPresented: $showingServiceFilter) {
            ServiceFilterView(selectedServices: $selectedServices)
        }
    }
    
    private func loadNearbyLandmarks() async {
        // Include available services in cache key to invalidate when API keys change
        let availableServices = getAvailableServices()
        let cacheKey = "\(coordinate.latitude),\(coordinate.longitude)-\(availableServices)" as NSString
        
        // Check cache first (temporarily disabled for debugging HERE issue)
        let useCache = false // Set to true to re-enable caching
        if useCache,
           let cached = Self.nearbyPlacesCache.object(forKey: cacheKey),
           !cached.isExpired {
            unifiedPlaces = cached.unified
            groupedPlaces = cached.grouped
            landmarks = cached.landmarks
            isLoading = false
            return
        }
        
        isLoading = true
        error = nil
        
        // Create a fresh MultiServiceGeocoder to pick up current API keys
        let multiServiceGeocoder = MultiServiceGeocoder()
        
        // First, try to load from multiple services
        let multiServicePlaces = await multiServiceGeocoder.searchNearbyAll(
            coordinate: coordinate,
            radius: 1000
        )
        
        if !multiServicePlaces.isEmpty {
            unifiedPlaces = multiServicePlaces // Keep all results for filtering
        }
        
        // Get grouped places for service comparison
        let grouped = await multiServiceGeocoder.searchNearbyGrouped(
            coordinate: coordinate,
            radius: 1000
        )
        
        if !grouped.isEmpty {
            groupedPlaces = grouped
            print("NearbyLandmarksView: Set \(grouped.count) grouped places")
            
            // Debug: Check which services are in the grouped places
            var servicesFound: Set<GeocodingService> = []
            for group in grouped {
                servicesFound.formUnion(group.sourcesFound)
            }
            print("NearbyLandmarksView: Services in grouped places: \(servicesFound)")
            
            // Check specifically for HERE
            let groupsWithHERE = grouped.filter { $0.sourcesFound.contains(.here) }
            print("NearbyLandmarksView: Groups with HERE: \(groupsWithHERE.count)")
            if !groupsWithHERE.isEmpty {
                for group in groupsWithHERE.prefix(3) {
                    print("  - '\(group.primaryName)' has sources: \(group.sourcesFound)")
                }
            }
        } else {
            print("NearbyLandmarksView: No grouped places returned")
            // Create grouped places from unified places for testing
            if !unifiedPlaces.isEmpty {
                groupedPlaces = unifiedPlaces.prefix(10).map { place in
                    GroupedPlace(
                        primaryName: place.name,
                        address: place.address,
                        category: place.category,
                        coordinate: place.coordinate,
                        distance: place.distance,
                        confidence: place.confidence,
                        sourcesFound: [place.source],
                        allNames: [place.name],
                        placesBySource: [place.source: place]
                    )
                }
                print("NearbyLandmarksView: Created \(groupedPlaces.count) grouped places from unified places")
            } else if !landmarks.isEmpty {
                // Create grouped places from Apple landmarks as last resort
                groupedPlaces = landmarks.prefix(10).map { landmark in
                    GroupedPlace(
                        primaryName: landmark.name,
                        address: nil,
                        category: landmark.category,
                        coordinate: landmark.coordinate,
                        distance: landmark.distance,
                        confidence: landmark.confidence,
                        sourcesFound: [.apple],
                        allNames: [landmark.name],
                        placesBySource: [:]
                    )
                }
                print("NearbyLandmarksView: Created \(groupedPlaces.count) grouped places from Apple landmarks")
            }
        }
        
        // Use MKLocalPointsOfInterestRequest to find nearby POIs
        let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: 1000) // 1km radius
        
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            // Calculate distances and create landmark objects
            let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            landmarks = response.mapItems
                .compactMap { mapItem -> NearbyLandmark? in
                    guard let location = mapItem.placemark.location else { return nil }
                    
                    let distance = currentLocation.distance(from: location)
                    
                    return NearbyLandmark(
                        name: mapItem.name ?? "Unknown Place",
                        category: formatCategory(mapItem.pointOfInterestCategory?.rawValue ?? ""),
                        distance: distance,
                        confidence: calculateConfidence(for: distance),
                        coordinate: location.coordinate
                    )
                }
                .sorted { $0.distance < $1.distance }
            
            isLoading = false
        } catch {
            // Fallback to address search if POI search fails
            await searchNearbyAddresses()
        }
        
        // Cache the results
        let cached = CachedPlaces(
            unified: unifiedPlaces,
            grouped: groupedPlaces,
            landmarks: landmarks
        )
        Self.nearbyPlacesCache.setObject(cached, forKey: cacheKey)
    }
    
    private func searchNearbyAddresses() async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "landmark"
        request.region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
        
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            landmarks = response.mapItems
                .compactMap { mapItem -> NearbyLandmark? in
                    guard let location = mapItem.placemark.location else { return nil }
                    
                    let distance = currentLocation.distance(from: location)
                    
                    return NearbyLandmark(
                        name: mapItem.name ?? "Unknown Place",
                        category: formatCategory(mapItem.pointOfInterestCategory?.rawValue ?? ""),
                        distance: distance,
                        confidence: calculateConfidence(for: distance),
                        coordinate: location.coordinate
                    )
                }
                .sorted { $0.distance < $1.distance }
            
            isLoading = false
        } catch {
            self.error = "Unable to find nearby places"
            isLoading = false
        }
    }
    
    private func calculateConfidence(for distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50:
            return .high
        case 50..<200:
            return .medium
        default:
            return .low
        }
    }
    
    private func getAvailableServices() -> String {
        var services: [String] = ["apple", "osm"] // Always available
        
        if APIKeysManager.shared.googleAPIKey != nil {
            services.append("google")
        }
        if APIKeysManager.shared.foursquareAPIKey != nil {
            services.append("foursquare")
        }
        if APIKeysManager.shared.hereAPIKey != nil {
            services.append("here")
        }
        if APIKeysManager.shared.mapboxAPIKey != nil {
            services.append("mapbox")
        }
        
        return services.sorted().joined(separator: "-")
    }
    
    private func formatCategory(_ category: String) -> String {
        if category.isEmpty { return "Place" }
        
        return category
            .replacingOccurrences(of: "MKPOICategory", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { $0.capitalized }
            .joined(separator: " ")
    }
}

// MARK: - Nearby Landmark Model
struct NearbyLandmark: Identifiable {
    let id = UUID()
    let name: String
    let category: String
    let distance: Double
    let confidence: PlaceConfidence
    let coordinate: CLLocationCoordinate2D
}

// MARK: - Landmark Row View
struct NearbyLandmarkRow: View {
    let landmark: NearbyLandmark
    
    var body: some View {
        HStack(spacing: 12) {
            // Distance indicator
            VStack {
                Text(formatDistance(landmark.distance))
                    .font(.caption.bold())
                    .foregroundColor(.blue)
                Text("away")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .frame(width: 50)
            
            // Place info
            VStack(alignment: .leading, spacing: 4) {
                Text(landmark.name)
                    .font(.subheadline)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text(landmark.category)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    // Confidence indicator
                    HStack(spacing: 2) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 6))
                            .foregroundColor(landmark.confidence.color)
                        Text(landmark.confidence.label)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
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
}

// MARK: - Preview
#Preview {
    NearbyLandmarksView(
        coordinate: CLLocationCoordinate2D(
            latitude: 37.7749,
            longitude: -122.4194
        )
    )
}