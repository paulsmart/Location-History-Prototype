//
//  GeofenceView.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import MapKit
import SwiftData
import Contacts

// MARK: - Extensions
extension MKMapItem {
    var formattedAddress: String? {
        // Use placemark for now (deprecated but still functional)
        guard let postalAddress = self.placemark.postalAddress else { return nil }
        let components = [
            postalAddress.street,
            postalAddress.city,
            postalAddress.state,
            postalAddress.postalCode
        ].compactMap { $0 }
        return components.isEmpty ? nil : components.joined(separator: ", ")
    }
}

struct GeofenceView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Geofence.createdAt, order: .reverse) private var geofences: [Geofence]
    @StateObject private var geofenceManager = GeofenceManager()
    let visits: [LocationVisit]
    
    @State private var showingAddGeofence = false
    @State private var showingSuggestedLocations = false
    @State private var mapRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Map showing all geofences
                GeofenceMapView(
                    geofences: geofences,
                    region: $mapRegion
                )
                .frame(height: 300)
                
                // Geofence list
                List {
                    // Quick setup section
                    Section {
                        Button(action: { showingSuggestedLocations = true }) {
                            Label("Set Up from Frequent Locations", systemImage: "location.magnifyingglass")
                        }
                        
                        Button(action: { showingAddGeofence = true }) {
                            Label("Add Custom Geofence", systemImage: "plus.circle")
                        }
                    }
                    
                    // Active geofences
                    if !geofences.isEmpty {
                        Section("Active Geofences") {
                            ForEach(geofences) { geofence in
                                GeofenceRow(geofence: geofence)
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            deleteGeofence(geofence)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                        
                                        Button {
                                            toggleGeofence(geofence)
                                        } label: {
                                            Label(
                                                geofence.isActive ? "Disable" : "Enable",
                                                systemImage: geofence.isActive ? "pause.circle" : "play.circle"
                                            )
                                        }
                                        .tint(geofence.isActive ? .orange : .green)
                                    }
                            }
                        }
                    }
                    
                    // Info section
                    Section {
                        HStack {
                            Image(systemName: "info.circle")
                                .foregroundColor(.blue)
                            Text("Geofences alert you when entering or leaving important locations.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        if geofences.count >= 20 {
                            HStack {
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundColor(.orange)
                                Text("Maximum of 20 geofences reached. Delete some to add more.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Geofences")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingAddGeofence) {
                AddGeofenceView(
                    onSave: { name, coordinate, radius in
                        addGeofence(name: name, coordinate: coordinate, radius: radius)
                    }
                )
            }
            .sheet(isPresented: $showingSuggestedLocations) {
                SuggestedLocationsView(
                    visits: visits,
                    onSelect: { location, name in
                        addGeofence(name: name, coordinate: location, radius: 50)
                    }
                )
            }
        }
        .onAppear {
            geofenceManager.setModelContext(modelContext)
            geofenceManager.refreshGeofences()
            
            // Center map on user's location or first geofence
            if let firstGeofence = geofences.first {
                mapRegion.center = firstGeofence.coordinate
            }
        }
    }
    
    private func addGeofence(name: String, coordinate: CLLocationCoordinate2D, radius: Double) {
        let geofence = Geofence(
            name: name,
            coordinate: coordinate,
            radius: radius
        )
        
        modelContext.insert(geofence)
        
        do {
            try modelContext.save()
            geofenceManager.startMonitoring(geofence: geofence)
            
            // Center map on new geofence
            mapRegion.center = coordinate
        } catch {
            print("Failed to save geofence: \(error)")
        }
    }
    
    private func deleteGeofence(_ geofence: Geofence) {
        geofenceManager.stopMonitoring(geofence: geofence)
        modelContext.delete(geofence)
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to delete geofence: \(error)")
        }
    }
    
    private func toggleGeofence(_ geofence: Geofence) {
        geofence.isActive.toggle()
        
        if geofence.isActive {
            geofenceManager.startMonitoring(geofence: geofence)
        } else {
            geofenceManager.stopMonitoring(geofence: geofence)
        }
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to toggle geofence: \(error)")
        }
    }
}

// MARK: - Geofence Map View
struct GeofenceMapView: View {
    let geofences: [Geofence]
    @Binding var region: MKCoordinateRegion
    
    var body: some View {
        Map(position: .constant(.region(region))) {
            ForEach(geofences) { geofence in
                Annotation(geofence.name, coordinate: geofence.coordinate) {
                    GeofenceAnnotation(geofence: geofence)
                }
                
                MapCircle(center: geofence.coordinate, radius: geofence.radius)
                    .foregroundStyle(geofence.isActive ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
                    .stroke(geofence.isActive ? Color.blue.opacity(0.5) : Color.gray.opacity(0.3), lineWidth: 2)
            }
        }
        .onMapCameraChange { context in
            region = context.region
        }
    }
}

// MARK: - Geofence Annotation
struct GeofenceAnnotation: View {
    let geofence: Geofence
    
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "mappin.circle.fill")
                .font(.title)
                .foregroundColor(geofence.isActive ? .blue : .gray)
            
            Text(geofence.name)
                .font(.caption)
                .padding(4)
                .background(Capsule().fill(Color(.systemBackground)))
                .overlay(Capsule().stroke(Color(.systemGray4)))
        }
    }
}


// MARK: - Geofence Row
struct GeofenceRow: View {
    let geofence: Geofence
    
    var body: some View {
        HStack {
            Image(systemName: geofence.isActive ? "location.circle.fill" : "location.circle")
                .font(.title2)
                .foregroundColor(geofence.isActive ? .blue : .gray)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(geofence.name)
                    .font(.headline)
                
                HStack {
                    Label("\(Int(geofence.radius))m", systemImage: "ruler")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if geofence.notifyOnEntry {
                        Label("Entry", systemImage: "arrow.right.circle")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                    
                    if geofence.notifyOnExit {
                        Label("Exit", systemImage: "arrow.left.circle")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                
                if let lastTriggered = geofence.lastTriggered {
                    Text("Last triggered \(lastTriggered.formatted(.relative(presentation: .named)))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            if geofence.triggerCount > 0 {
                VStack {
                    Text("\(geofence.triggerCount)")
                        .font(.title3)
                        .fontWeight(.semibold)
                    Text("triggers")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Add Geofence View
struct AddGeofenceView: View {
    let onSave: (String, CLLocationCoordinate2D, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    
    @State private var name = ""
    @State private var selectedLocation: CLLocationCoordinate2D?
    @State private var radius: Double = 50
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
        span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
    )
    
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var searchResults: [MKMapItem] = []
    @State private var searchError: String?
    
    var radiusDescription: String {
        switch radius {
        case 0..<30:
            return "Single room"
        case 30..<50:
            return "Small building"
        case 50..<100:
            return "City block"
        case 100..<200:
            return "Neighborhood"
        case 200..<500:
            return "District"
        default:
            return "Large area"
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Geofence Details") {
                    TextField("Name", text: $name)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Radius")
                            Spacer()
                            Text("\(Int(radius))m")
                                .monospacedDigit()
                                .foregroundColor(.blue)
                        }
                        
                        Slider(value: $radius, in: 10...500, step: 10)
                        
                        HStack {
                            Text("10m")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(radiusDescription)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("500m")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Section("Location") {
                    // Address search field
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("Search for an address...", text: $searchText)
                            .textFieldStyle(.plain)
                            .onSubmit {
                                Task {
                                    await searchForAddress()
                                }
                            }
                        
                        if isSearching {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                                searchResults = []
                                searchError = nil
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                    
                    // Search results
                    if !searchResults.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(searchResults, id: \.self) { item in
                                Button(action: {
                                    selectSearchResult(item)
                                }) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.name ?? "Unknown")
                                            .font(.subheadline)
                                            .foregroundColor(.primary)
                                        if let address = item.formattedAddress {
                                            Text(address)
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                
                                if item != searchResults.last {
                                    Divider()
                                }
                            }
                        }
                        .padding(.horizontal, -16) // Align with form edges
                    }
                    
                    if let error = searchError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                    
                    // Map
                    Map(position: .constant(.region(region))) {
                        if let location = selectedLocation {
                            Marker(name.isEmpty ? "Selected Location" : name, coordinate: location)
                                .tint(.blue)
                            
                            MapCircle(center: location, radius: radius)
                                .foregroundStyle(Color.blue.opacity(0.2))
                                .stroke(Color.blue.opacity(0.5), lineWidth: 2)
                        }
                    }
                    .frame(height: 300)
                    .onTapGesture { location in
                        let coordinate = region.center
                        selectedLocation = coordinate
                    }
                    .onMapCameraChange { context in
                        region = context.region
                    }
                    
                    if let location = selectedLocation {
                        HStack {
                            Image(systemName: "mappin.circle.fill")
                                .foregroundColor(.blue)
                            Text(String(format: "%.6f, %.6f", location.latitude, location.longitude))
                                .font(.caption)
                                .monospaced()
                        }
                    } else {
                        Text("Search for an address or tap the map")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Add Geofence")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if let location = selectedLocation, !name.isEmpty {
                            onSave(name, location, radius)
                            dismiss()
                        }
                    }
                    .disabled(name.isEmpty || selectedLocation == nil)
                }
            }
        }
    }
    
    // MARK: - Search Functions
    
    private func searchForAddress() async {
        guard !searchText.isEmpty else { return }
        
        isSearching = true
        searchError = nil
        searchResults = []
        
        do {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = searchText
            
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            await MainActor.run {
                searchResults = response.mapItems
                isSearching = false
                
                if searchResults.isEmpty {
                    searchError = "No results found for '\(searchText)'"
                }
            }
        } catch {
            await MainActor.run {
                isSearching = false
                searchError = "Search failed: \(error.localizedDescription)"
            }
        }
    }
    
    private func selectSearchResult(_ item: MKMapItem) {
        guard let location = item.placemark.location?.coordinate else { return }
        
        selectedLocation = location
        
        // Update the map region to center on the selected location
        region = MKCoordinateRegion(
            center: location,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
        
        // Auto-fill the name if empty
        if name.isEmpty {
            name = item.name ?? item.formattedAddress ?? "Location"
        }
        
        // Clear search
        searchText = ""
        searchResults = []
    }
}

// MARK: - Suggested Locations View
struct SuggestedLocationsView: View {
    let visits: [LocationVisit]
    let onSelect: (CLLocationCoordinate2D, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var geofenceManager = GeofenceManager()
    
    var suggestedLocations: [(location: CLLocationCoordinate2D, visits: Int, name: String)] {
        geofenceManager.detectSignificantLocations(from: visits)
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Based on your location history, these are places you visit frequently.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Section("Suggested Locations") {
                    ForEach(suggestedLocations, id: \.name) { suggestion in
                        Button(action: {
                            onSelect(suggestion.location, suggestion.name)
                            dismiss()
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(suggestion.name)
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    
                                    Text("\(suggestion.visits) visits")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Frequent Locations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Preview
#Preview {
    GeofenceView(visits: [])
        .modelContainer(for: [Geofence.self, LocationVisit.self])
}