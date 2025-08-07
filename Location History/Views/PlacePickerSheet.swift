//
//  PlacePickerSheet.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import CoreLocation
import MapKit

struct PlacePickerSheet: View {
    let visit: LocationVisit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @State private var searchText = ""
    @State private var nearbyPlaces: [PlaceOption] = []
    @State private var searchResults: [PlaceOption] = []
    @State private var isLoading = true
    @State private var isSearching = false
    @State private var showingUpdateAllAlert = false
    @State private var pendingPlaceSelection: PlaceOption?
    @State private var selectedPlace: PlaceOption?
    @State private var hasLoadedPlaces = false
    @State private var visitAddress: String?
    
    @Query private var customLocationNames: [CustomLocationName]
    
    // Place option that can be either a nickname or POI
    struct PlaceOption: Identifiable, Equatable {
        let id = UUID()
        let name: String
        let subtitle: String
        let address: String? // Street address
        let distance: Double
        let type: PlaceType
        let coordinate: CLLocationCoordinate2D
        let confidence: PlaceConfidence?
        let services: [GeocodingService]
        let icon: String
        
        enum PlaceType: Equatable {
            case nickname
            case poi
            case smartSuggestion
        }
        
        static func == (lhs: PlaceOption, rhs: PlaceOption) -> Bool {
            lhs.id == rhs.id
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Inline map preview
                if !isLoading {
                    PlacePickerMapView(
                        visitLocation: visit.coordinate,
                        visitAddress: visitAddress
                    )
                    .frame(height: 200)  // Slightly taller to accommodate address
                    .padding(.horizontal)
                    .padding(.top)
                }
                
                // Search bar
                SearchBar(text: $searchText, onSearchChange: { text in
                    performSearch(text)
                })
                .padding()
                
                if isLoading {
                    Spacer()
                    ProgressView("Finding nearby places...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                                // Create option if searching
                                if !searchText.isEmpty {
                                    CreateNicknameOption(name: searchText) {
                                        createNickname(searchText)
                                    }
                                    .padding(.horizontal)
                                }
                                
                                // Main content
                                if isSearching && !searchResults.isEmpty {
                                // Search results
                                PlacePickerSectionHeader(title: "SEARCH RESULTS")
                                    .padding(.horizontal)
                                
                                ForEach(searchResults) { place in
                                    PlaceOptionRow(
                                        option: place,
                                        isSelected: selectedPlace?.id == place.id
                                    ) {
                                        selectedPlace = place
                                        selectPlace(place)
                                    }
                                }
                            } else if !searchText.isEmpty && searchResults.isEmpty && !isSearching {
                                // No results
                                Text("No matching places found")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .padding()
                                    .frame(maxWidth: .infinity)
                            } else {
                                // Nearby places
                                PlacePickerSectionHeader(title: "NEARBY PLACES")
                                    .padding(.horizontal)
                                
                                ForEach(nearbyPlaces) { place in
                                    PlaceOptionRow(
                                        option: place,
                                        isSelected: selectedPlace?.id == place.id
                                    ) {
                                        selectedPlace = place
                                        selectPlace(place)
                                    }
                                }
                                
                                if nearbyPlaces.count >= 10 {
                                    Button("Load more places...") {
                                        loadMorePlaces()
                                    }
                                    .font(.system(size: 15))
                                    .foregroundColor(.blue)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                }
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            .navigationTitle("Select Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .task {
            // Only load places once to prevent reloading on keyboard appearance
            if !hasLoadedPlaces {
                await loadNearbyPlaces()
                hasLoadedPlaces = true
            }
        }
        .onAppear {
            print("🔍 PlacePickerSheet appeared for visit: \(visit.placeName)")
        }
        .onDisappear {
            print("🔍 PlacePickerSheet disappeared")
        }
        .alert("Update All Visits?", isPresented: $showingUpdateAllAlert) {
            Button("This Visit Only") {
                applyPlaceSelection(updateAll: false)
            }
            Button("All Visits Here") {
                applyPlaceSelection(updateAll: true)
            }
            Button("Cancel", role: .cancel) {
                pendingPlaceSelection = nil
            }
        } message: {
            Text("Would you like to update the name for all visits to this location, or just this one?")
        }
    }
    
    private func loadNearbyPlaces() async {
        print("📍 Loading nearby places for location: \(visit.coordinate)")
        isLoading = true
        
        var places: [PlaceOption] = []
        let visitLocation = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
        
        // Add custom nicknames that are nearby
        for customName in customLocationNames {
            let customLocation = CLLocation(
                latitude: customName.latitude,
                longitude: customName.longitude
            )
            let distance = visitLocation.distance(from: customLocation)
            
            if distance < 500 { // Within 500m
                places.append(PlaceOption(
                    name: customName.name,
                    subtitle: "Your nickname",
                    address: nil, // Nicknames don't need addresses
                    distance: distance,
                    type: .nickname,
                    coordinate: CLLocationCoordinate2D(
                        latitude: customName.latitude,
                        longitude: customName.longitude
                    ),
                    confidence: nil,
                    services: [],
                    icon: iconForNickname(customName.name)
                ))
            }
        }
        
        // Fetch POIs from MultiServiceGeocoder
        let geocoder = MultiServiceGeocoder()
        let groupedPlaces = await geocoder.searchNearbyGrouped(
            coordinate: visit.coordinate,
            radius: 500
        )
        
        // Fetch visit address
        let clGeocoder = CLGeocoder()
        let location = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
        if let placemark = try? await clGeocoder.reverseGeocodeLocation(location).first {
            visitAddress = formatAddress(from: placemark)
        }
        
        // Convert grouped places to options with addresses
        for grouped in groupedPlaces {
            // Get address for each POI
            var poiAddress: String?
            let poiLocation = CLLocation(latitude: grouped.coordinate.latitude, longitude: grouped.coordinate.longitude)
            if let placemark = try? await clGeocoder.reverseGeocodeLocation(poiLocation).first {
                poiAddress = formatAddress(from: placemark)
            }
            
            places.append(PlaceOption(
                name: grouped.primaryName,
                subtitle: formatPOISubtitle(grouped),
                address: poiAddress,
                distance: grouped.distance,
                type: .poi,
                coordinate: grouped.coordinate,
                confidence: grouped.confidence,
                services: Array(grouped.sourcesFound),
                icon: iconForCategory(grouped.category)
            ))
        }
        
        // Add smart suggestions if applicable
        if let smartSuggestion = await detectSmartSuggestion() {
            places.insert(smartSuggestion, at: 0)
        }
        
        // Sort by distance
        nearbyPlaces = places.sorted { $0.distance < $1.distance }
        print("📍 Loaded \(nearbyPlaces.count) nearby places")
        if let smartPlace = nearbyPlaces.first(where: { $0.type == .smartSuggestion }) {
            print("🏠 Smart suggestion found: \(smartPlace.name)")
        }
        isLoading = false
    }
    
    private func detectSmartSuggestion() async -> PlaceOption? {
        // Use SmartPlaceDetector to check if this should be Home or Work
        let detector = SmartPlaceDetector(modelContext: modelContext)
        
        if await detector.shouldSuggestAsHome(coordinate: visit.coordinate) {
            return PlaceOption(
                name: "Set as Home",
                subtitle: "Based on your visit patterns",
                address: visitAddress,
                distance: 0,
                type: .smartSuggestion,
                coordinate: visit.coordinate,
                confidence: .high,
                services: [],
                icon: "house.fill"
            )
        } else if await detector.shouldSuggestAsWork(coordinate: visit.coordinate) {
            return PlaceOption(
                name: "Set as Work",
                subtitle: "Based on your visit patterns",
                address: visitAddress,
                distance: 0,
                type: .smartSuggestion,
                coordinate: visit.coordinate,
                confidence: .high,
                services: [],
                icon: "briefcase.fill"
            )
        }
        
        return nil
    }
    
    private func performSearch(_ text: String) {
        guard !text.isEmpty else {
            isSearching = false
            searchResults = []
            return
        }
        
        // Filter existing nearby places based on search text
        isSearching = true
        searchResults = nearbyPlaces.filter { place in
            place.name.localizedCaseInsensitiveContains(text)
        }
    }
    
    private func selectPlace(_ option: PlaceOption) {
        // Store the pending selection and show alert
        pendingPlaceSelection = option
        showingUpdateAllAlert = true
    }
    
    private func applyPlaceSelection(updateAll: Bool) {
        guard let option = pendingPlaceSelection else { return }
        
        // Determine the actual place name to use
        let placeName: String
        if option.type == .smartSuggestion {
            // Convert "Set as Home" to "Home", "Set as Work" to "Work"
            if option.name == "Set as Home" {
                placeName = "Home"
            } else if option.name == "Set as Work" {
                placeName = "Work"
            } else {
                placeName = option.name
            }
        } else {
            placeName = option.name
        }
        
        if updateAll {
            // Use LocationNameManager to update all visits at this location
            let nameManager = LocationNameManager()
            nameManager.setModelContext(modelContext)
            nameManager.configuration = TrackingConfiguration() // Use default config
            
            // Set custom name for the location which will update all visits
            nameManager.setCustomName(placeName, for: visit.coordinate, radius: 100)
            
            // Also update confidence for this visit
            visit.confidence = .high
        } else {
            // Update only this visit
            switch option.type {
            case .nickname, .smartSuggestion:
                visit.placeName = placeName
                visit.hasCustomName = true
                visit.confidence = .high
                
            case .poi:
                visit.placeName = placeName
                visit.hasCustomName = false
                visit.confidence = .high
            }
        }
        
        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Failed to save place selection: \(error)")
        }
    }
    
    private func createNickname(_ name: String) {
        guard !name.isEmpty else { return }
        
        // Create a PlaceOption for the nickname and trigger the alert
        let nicknameOption = PlaceOption(
            name: name,
            subtitle: "Your nickname",
            address: visitAddress,
            distance: 0,
            type: .nickname,
            coordinate: visit.coordinate,
            confidence: .high,
            services: [],
            icon: iconForNickname(name)
        )
        
        pendingPlaceSelection = nicknameOption
        showingUpdateAllAlert = true
    }
    
    private func loadMorePlaces() {
        // TODO: Implement pagination for more places
    }
    
    // Helper functions
    private func iconForNickname(_ name: String) -> String {
        let lowercased = name.lowercased()
        if lowercased.contains("home") { return "house.fill" }
        if lowercased.contains("work") || lowercased.contains("office") { return "briefcase.fill" }
        if lowercased.contains("gym") { return "figure.strengthtraining.traditional" }
        if lowercased.contains("school") { return "graduationcap.fill" }
        if lowercased.contains("mom") || lowercased.contains("dad") || lowercased.contains("parent") { return "heart.fill" }
        return "star.fill"
    }
    
    private func iconForCategory(_ category: String?) -> String {
        guard let category = category?.lowercased() else { return "mappin.circle.fill" }
        
        if category.contains("coffee") || category.contains("cafe") { return "cup.and.saucer.fill" }
        if category.contains("restaurant") || category.contains("food") { return "fork.knife" }
        if category.contains("bank") || category.contains("atm") { return "building.columns.fill" }
        if category.contains("store") || category.contains("shop") { return "cart.fill" }
        if category.contains("fitness") || category.contains("gym") { return "figure.strengthtraining.traditional" }
        if category.contains("transit") || category.contains("station") { return "tram.fill" }
        if category.contains("hotel") || category.contains("lodging") { return "bed.double.fill" }
        if category.contains("medical") || category.contains("hospital") { return "cross.fill" }
        if category.contains("education") || category.contains("school") { return "graduationcap.fill" }
        
        return "mappin.circle.fill"
    }
    
    private func formatPOISubtitle(_ place: GroupedPlace) -> String {
        var parts: [String] = []
        
        if let category = place.category {
            parts.append(category.replacingOccurrences(of: "_", with: " ").capitalized)
        }
        
        parts.append("\(place.confidence.label) conf.")
        
        return parts.joined(separator: " • ")
    }
    
    private func formatSearchResultSubtitle(_ place: UnifiedPlace, distance: Double) -> String {
        var parts: [String] = []
        
        if let address = place.address {
            parts.append(address)
        } else if let category = place.category {
            parts.append(category.replacingOccurrences(of: "_", with: " ").capitalized)
        }
        
        return parts.joined(separator: " • ")
    }
    
    private func formatAddress(from placemark: CLPlacemark) -> String {
        var components: [String] = []
        
        // Street number and name
        if let number = placemark.subThoroughfare {
            components.append(number)
        }
        if let street = placemark.thoroughfare {
            components.append(street)
        }
        
        // City and state
        if components.isEmpty {
            // If no street address, use locality and state
            if let city = placemark.locality {
                components.append(city)
            }
            if let state = placemark.administrativeArea {
                components.append(state)
            }
        }
        
        return components.joined(separator: " ")
    }
}

// MARK: - Subviews

struct SearchBar: View {
    @Binding var text: String
    let onSearchChange: (String) -> Void
    
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            
            TextField("Type to search or create...", text: $text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .keyboardType(.default)
                .onChange(of: text) { oldValue, newValue in
                    onSearchChange(newValue)
                }
            
            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(10)
        .background(Color(.systemGray6))
        .cornerRadius(10)
    }
}

struct CreateNicknameOption: View {
    let name: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.green)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Create \"\(name)\"")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Text("Save as your nickname")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }
}

struct PlaceOptionRow: View {
    let option: PlacePickerSheet.PlaceOption
    var isSelected: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                // Distance
                Text(formatDistance(option.distance))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.blue)
                    .frame(width: 45, alignment: .trailing)
                
                // Icon
                Image(systemName: option.icon)
                    .font(.system(size: 18))
                    .foregroundColor(iconColor(for: option.type))
                    .frame(width: 24)
                
                // Content
                VStack(alignment: .leading, spacing: 4) {
                    Text(option.name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Text(option.subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    // Show address if available
                    if let address = option.address {
                        Text(address)
                            .font(.caption)
                            .foregroundColor(Color.secondary.opacity(0.7))
                            .lineLimit(1)
                    }
                    
                    // Service indicators for POIs
                    if option.type == .poi && !option.services.isEmpty {
                        ServiceIndicatorRow(services: option.services)
                    }
                    
                    // Visual indicator for nicknames
                    if option.type == .nickname {
                        Rectangle()
                            .fill(Color.blue.opacity(0.3))
                            .frame(height: 1)
                            .frame(maxWidth: 100)
                    }
                }
                
                Spacer()
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .background(isSelected ? Color.blue.opacity(0.1) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    
    private func formatDistance(_ distance: Double) -> String {
        if distance < 1 {
            return "Here"
        } else if distance < 100 {
            return "\(Int(distance))m"
        } else if distance < 1000 {
            return "\(Int(distance/10)*10)m"
        } else {
            return String(format: "%.1fkm", distance/1000)
        }
    }
    
    private func iconColor(for type: PlacePickerSheet.PlaceOption.PlaceType) -> Color {
        switch type {
        case .nickname: return .blue
        case .poi: return .secondary
        case .smartSuggestion: return .orange
        }
    }
}

struct ServiceIndicatorRow: View {
    let services: [GeocodingService]
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(services, id: \.self) { service in
                HStack(spacing: 2) {
                    Image(systemName: service.icon)
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: service.color) ?? .gray)
                    Text(service.abbreviation)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

struct PlacePickerSectionHeader: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(.caption)
            .fontWeight(.medium)
            .foregroundColor(.secondary)
    }
}

// Extension for service abbreviations
extension GeocodingService {
    var abbreviation: String {
        switch self {
        case .apple: return "Apple"
        case .google: return "Google"
        case .foursquare: return "4SQ"
        case .openStreetMap: return "OSM"
        case .here: return "HERE"
        case .mapbox: return "Mapbox"
        }
    }
}