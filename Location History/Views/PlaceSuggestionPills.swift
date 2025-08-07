//
//  PlaceSuggestionPills.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import CoreLocation

struct PlaceSuggestionPills: View {
    let visit: LocationVisit
    let onConfirm: () -> Void
    let onSelectPlace: (String) -> Void
    let onShowMore: () -> Void
    
    @State private var suggestions: [PlaceSuggestion] = []
    @State private var isLoading = true
    @Environment(\.modelContext) private var modelContext
    
    struct PlaceSuggestion {
        let id = UUID()
        let name: String
        let icon: String
        let isNickname: Bool
        let isSmartSuggestion: Bool
        let action: SuggestionAction
        
        enum SuggestionAction: Equatable {
            case confirm
            case selectPlace(String)
            case setAsHome
            case setAsWork
            case showMore
        }
    }
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(height: 28)
                } else {
                    ForEach(suggestions, id: \.id) { suggestion in
                        SuggestionPill(suggestion: suggestion) {
                            handleSuggestionTap(suggestion)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 36)
        .task {
            await loadSuggestions()
        }
    }
    
    private func loadSuggestions() async {
        var pills: [PlaceSuggestion] = []
        
        // Always add confirm button first for low confidence
        if visit.confidence == .low {
            pills.append(PlaceSuggestion(
                name: "Yes",
                icon: "checkmark",
                isNickname: false,
                isSmartSuggestion: false,
                action: .confirm
            ))
        }
        
        // Check for smart suggestions
        let detector = SmartPlaceDetector(modelContext: modelContext)
        if await detector.shouldSuggestAsHome(coordinate: visit.coordinate) {
            pills.append(PlaceSuggestion(
                name: "Set as Home",
                icon: "house.fill",
                isNickname: true,
                isSmartSuggestion: true,
                action: .setAsHome
            ))
        } else if await detector.shouldSuggestAsWork(coordinate: visit.coordinate) {
            pills.append(PlaceSuggestion(
                name: "Set as Work",
                icon: "briefcase.fill",
                isNickname: true,
                isSmartSuggestion: true,
                action: .setAsWork
            ))
        }
        
        // Get nearby places
        let nearbyPlaces = await fetchNearbyPlaces()
        
        // Add up to 4 nearby places as pills
        for place in nearbyPlaces.prefix(4) {
            pills.append(PlaceSuggestion(
                name: place.name,
                icon: place.icon,
                isNickname: place.isNickname,
                isSmartSuggestion: false,
                action: .selectPlace(place.name)
            ))
        }
        
        // Always add "More..." at the end if there are more options
        if nearbyPlaces.count > 4 || pills.count > 5 {
            pills.append(PlaceSuggestion(
                name: "More",
                icon: "ellipsis.circle",
                isNickname: false,
                isSmartSuggestion: false,
                action: .showMore
            ))
        }
        
        suggestions = pills
        isLoading = false
    }
    
    private func fetchNearbyPlaces() async -> [(name: String, icon: String, isNickname: Bool)] {
        var places: [(name: String, icon: String, isNickname: Bool)] = []
        let visitLocation = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
        
        // Check custom location names
        let customNames = try? modelContext.fetch(FetchDescriptor<CustomLocationName>())
        if let customNames = customNames {
            for custom in customNames {
                let customLocation = CLLocation(
                    latitude: custom.latitude,
                    longitude: custom.longitude
                )
                let distance = visitLocation.distance(from: customLocation)
                
                if distance < 200 && custom.name != visit.placeName {
                    places.append((
                        name: custom.name,
                        icon: iconForNickname(custom.name),
                        isNickname: true
                    ))
                }
            }
        }
        
        // Fetch POIs
        let geocoder = MultiServiceGeocoder()
        let groupedPlaces = await geocoder.searchNearbyGrouped(
            coordinate: visit.coordinate,
            radius: 200
        )
        
        // Add POIs
        for place in groupedPlaces.prefix(10) {
            if place.primaryName != visit.placeName {
                places.append((
                    name: place.primaryName,
                    icon: iconForCategory(place.category),
                    isNickname: false
                ))
            }
        }
        
        // Sort by likelihood (nicknames first, then by name length)
        places.sort { first, second in
            if first.isNickname != second.isNickname {
                return first.isNickname
            }
            return first.name.count < second.name.count
        }
        
        return places
    }
    
    private func handleSuggestionTap(_ suggestion: PlaceSuggestion) {
        switch suggestion.action {
        case .confirm:
            onConfirm()
            
        case .selectPlace(let name):
            onSelectPlace(name)
            
        case .setAsHome:
            createNickname("Home")
            
        case .setAsWork:
            createNickname("Work")
            
        case .showMore:
            onShowMore()
        }
    }
    
    private func createNickname(_ name: String) {
        let customName = CustomLocationName(
            name: name,
            latitude: visit.latitude,
            longitude: visit.longitude,
            radius: 50
        )
        modelContext.insert(customName)
        
        visit.placeName = name
        visit.hasCustomName = true
        visit.confidence = .high
        
        try? modelContext.save()
    }
    
    private func iconForNickname(_ name: String) -> String {
        let lowercased = name.lowercased()
        if lowercased.contains("home") { return "house.fill" }
        if lowercased.contains("work") || lowercased.contains("office") { return "briefcase.fill" }
        if lowercased.contains("gym") { return "figure.strengthtraining.traditional" }
        return "star.fill"
    }
    
    private func iconForCategory(_ category: String?) -> String {
        guard let category = category?.lowercased() else { return "mappin.circle.fill" }
        
        if category.contains("coffee") || category.contains("cafe") { return "cup.and.saucer.fill" }
        if category.contains("restaurant") { return "fork.knife" }
        if category.contains("bank") { return "building.columns.fill" }
        if category.contains("store") { return "cart.fill" }
        
        return "mappin.circle.fill"
    }
}

struct SuggestionPill: View {
    let suggestion: PlaceSuggestionPills.PlaceSuggestion
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if suggestion.action == .confirm {
                    Image(systemName: suggestion.icon)
                        .font(.system(size: 12, weight: .medium))
                } else if !suggestion.icon.isEmpty {
                    Image(systemName: suggestion.icon)
                        .font(.system(size: 14))
                }
                
                Text(suggestion.name)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(foregroundColor)
            .padding(.horizontal, pillPadding)
            .padding(.vertical, 6)
            .background(backgroundColor)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
        }
        .buttonStyle(.plain)
    }
    
    private var foregroundColor: Color {
        switch suggestion.action {
        case .confirm:
            return .white
        case .setAsHome, .setAsWork:
            return .orange
        default:
            return suggestion.isNickname ? .blue : .teal
        }
    }
    
    private var backgroundColor: Color {
        switch suggestion.action {
        case .confirm:
            return .teal
        case .setAsHome, .setAsWork:
            return .orange.opacity(0.15)
        default:
            return suggestion.isNickname ? .blue.opacity(0.1) : .teal.opacity(0.1)
        }
    }
    
    private var borderColor: Color {
        if suggestion.isSmartSuggestion {
            return .orange.opacity(0.3)
        } else if suggestion.isNickname {
            return .blue.opacity(0.2)
        }
        return .clear
    }
    
    private var borderWidth: CGFloat {
        return (suggestion.isSmartSuggestion || suggestion.isNickname) ? 1 : 0
    }
    
    private var pillPadding: CGFloat {
        return suggestion.action == .confirm ? 16 : 12
    }
}