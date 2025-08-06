//
//  PlaceSuggestionChips.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData

struct PlaceSuggestionChips: View {
    let visit: LocationVisit
    let suggestions: [String]
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        HStack(spacing: 6) {
            ForEach(suggestions.prefix(3), id: \.self) { suggestion in
                Button(action: {
                    confirmPlace(suggestion)
                }) {
                    Text(suggestion)
                        .font(.system(size: 13))
                        .foregroundColor(.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color.blue.opacity(0.1))
                                .overlay(
                                    Capsule()
                                        .stroke(Color.blue.opacity(0.3), lineWidth: 0.5)
                                )
                        )
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            Spacer()
        }
    }
    
    private func confirmPlace(_ placeName: String) {
        // Update the visit with confirmed place name and increase confidence
        visit.placeName = placeName
        visit.hasCustomName = true
        visit.originalPlaceName = visit.placeName
        visit.confidence = .high
        
        // Save the change
        do {
            try modelContext.save()
        } catch {
            print("Failed to save confirmed place: \(error)")
        }
    }
}

// Simplified version for inline display without actions
struct PlaceUncertaintyIndicator: View {
    let confidence: PlaceConfidence
    let placeName: String
    
    var body: some View {
        HStack(spacing: 4) {
            Text(placeName)
                .font(.system(size: 16))
                .foregroundColor(textColor)
            
            if confidence == .medium {
                Text("(?)")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private var textColor: Color {
        switch confidence {
        case .high:
            return .primary
        case .medium:
            return .primary.opacity(0.9)
        case .low:
            return .secondary
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        PlaceUncertaintyIndicator(confidence: .high, placeName: "Starbucks")
        PlaceUncertaintyIndicator(confidence: .medium, placeName: "Blue Bottle Coffee")
        PlaceUncertaintyIndicator(confidence: .low, placeName: "1234 Market St")
    }
    .padding()
}