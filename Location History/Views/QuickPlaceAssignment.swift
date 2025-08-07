//
//  QuickPlaceAssignment.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import CoreLocation

struct QuickPlaceAssignment: View {
    let visit: LocationVisit
    @Environment(\.modelContext) private var modelContext
    @State private var showingInlineEdit = false
    @State private var editingPlaceName = ""
    @State private var suggestedPlaces: [String] = []
    @State private var recentPlaces: [String] = []
    
    // Get user's frequent places
    private var frequentPlaces: [String] {
        ["Home", "Work", "Gym", "Grocery Store", "Coffee Shop"]
        // TODO: Calculate from actual visit history
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Current place name with edit button
            HStack {
                if showingInlineEdit {
                    // Inline text field for quick edit
                    HStack {
                        TextField("Enter place name", text: $editingPlaceName)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .onSubmit {
                                savePlaceName(editingPlaceName)
                            }
                        
                        Button("Cancel") {
                            showingInlineEdit = false
                        }
                        .font(.system(size: 14))
                        
                        Button("Save") {
                            savePlaceName(editingPlaceName)
                        }
                        .font(.system(size: 14))
                        .fontWeight(.medium)
                    }
                    .transition(.scale.combined(with: .opacity))
                } else {
                    // Display current name with edit trigger
                    Text(visit.placeName)
                        .font(.system(size: 16, weight: .medium))
                    
                    Button(action: {
                        editingPlaceName = visit.placeName
                        withAnimation(.spring(response: 0.3)) {
                            showingInlineEdit = true
                        }
                    }) {
                        Image(systemName: "pencil.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.blue)
                    }
                }
            }
            
            // Quick suggestions based on confidence
            if visit.confidence == .low && !showingInlineEdit {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Is this place:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    // Frequent places buttons
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(frequentPlaces.prefix(5), id: \.self) { place in
                                PlaceChipButton(
                                    title: place,
                                    isSelected: visit.placeName == place,
                                    action: { savePlaceName(place) }
                                )
                            }
                            
                            // More options button
                            Button(action: { showingInlineEdit = true }) {
                                Label("Other", systemImage: "ellipsis.circle")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.blue.opacity(0.1))
                                    .cornerRadius(14)
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    private func savePlaceName(_ name: String) {
        guard !name.isEmpty else { return }
        
        visit.placeName = name
        visit.hasCustomName = true
        visit.confidence = .high
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to save place name: \(error)")
        }
        
        withAnimation {
            showingInlineEdit = false
        }
        
        // Add to recent places for future suggestions
        addToRecentPlaces(name)
    }
    
    private func addToRecentPlaces(_ place: String) {
        // TODO: Store in UserDefaults or separate model
        if !recentPlaces.contains(place) {
            recentPlaces.insert(place, at: 0)
            if recentPlaces.count > 20 {
                recentPlaces.removeLast()
            }
        }
    }
}

struct PlaceChipButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                }
                Text(title)
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(isSelected ? .white : .blue)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color.blue : Color.blue.opacity(0.1))
            .cornerRadius(14)
        }
    }
}

// Enhanced place name field with smart suggestions
struct SmartPlaceNameField: View {
    @Binding var placeName: String
    let coordinate: CLLocationCoordinate2D
    @State private var suggestions: [PlaceSuggestion] = []
    @State private var isSearching = false
    @Query private var allVisits: [LocationVisit]
    
    struct PlaceSuggestion: Identifiable {
        let id = UUID()
        let name: String
        let type: SuggestionType
        let frequency: Int?
        
        enum SuggestionType {
            case recent
            case frequent
            case nearby
            case history
        }
        
        var icon: String {
            switch type {
            case .recent: return "clock"
            case .frequent: return "star.fill"
            case .nearby: return "location.fill"
            case .history: return "clock.arrow.circlepath"
            }
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Search field with icon
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 14))
                
                TextField("Search or enter place name", text: $placeName)
                    .onChange(of: placeName) { _ in
                        updateSuggestions()
                    }
                
                if !placeName.isEmpty {
                    Button(action: { placeName = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 14))
                    }
                }
            }
            .padding(10)
            .background(Color(.systemGray6))
            .cornerRadius(10)
            
            // Suggestions list
            if !suggestions.isEmpty && placeName.count > 0 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions) { suggestion in
                            Button(action: {
                                placeName = suggestion.name
                                suggestions = []
                            }) {
                                HStack {
                                    Image(systemName: suggestion.icon)
                                        .font(.system(size: 14))
                                        .foregroundColor(iconColor(for: suggestion.type))
                                        .frame(width: 20)
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(suggestion.name)
                                            .font(.system(size: 15))
                                            .foregroundColor(.primary)
                                        
                                        if let frequency = suggestion.frequency {
                                            Text("Visited \(frequency) times")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            if suggestion.id != suggestions.last?.id {
                                Divider()
                                    .padding(.leading, 44)
                            }
                        }
                    }
                }
                .frame(maxHeight: 200)
                .background(Color(.systemBackground))
                .cornerRadius(8)
                .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
            }
        }
    }
    
    private func updateSuggestions() {
        guard !placeName.isEmpty else {
            suggestions = []
            return
        }
        
        var newSuggestions: [PlaceSuggestion] = []
        
        // Get place names from visit history
        let historicalPlaces = Dictionary(grouping: allVisits, by: { $0.placeName })
            .mapValues { $0.count }
            .sorted { $0.value > $1.value }
        
        // Filter and categorize suggestions
        for (place, count) in historicalPlaces {
            if place.lowercased().contains(placeName.lowercased()) {
                let type: PlaceSuggestion.SuggestionType = count > 5 ? .frequent : .history
                newSuggestions.append(PlaceSuggestion(
                    name: place,
                    type: type,
                    frequency: count > 1 ? count : nil
                ))
            }
            
            if newSuggestions.count >= 10 { break }
        }
        
        suggestions = newSuggestions
    }
    
    private func iconColor(for type: PlaceSuggestion.SuggestionType) -> Color {
        switch type {
        case .recent: return .blue
        case .frequent: return .orange
        case .nearby: return .green
        case .history: return .secondary
        }
    }
}