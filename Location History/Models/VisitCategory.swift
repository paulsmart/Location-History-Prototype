//
//  VisitCategory.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import SwiftUI
import SwiftData

@Model
final class VisitCategory: Identifiable {
    var id: UUID
    var name: String
    var icon: String
    var colorHex: String
    var isSystemCategory: Bool
    var createdAt: Date
    
    // Relationships
    var visits: [LocationVisit]?
    
    init(name: String, icon: String, color: Color, isSystemCategory: Bool = false) {
        self.id = UUID()
        self.name = name
        self.icon = icon
        self.colorHex = color.toHex()
        self.isSystemCategory = isSystemCategory
        self.createdAt = Date()
    }
    
    var color: Color {
        Color(hex: colorHex) ?? .blue
    }
}

// MARK: - System Categories
extension VisitCategory {
    static let systemCategories: [VisitCategory] = [
        VisitCategory(name: "Home", icon: "house.fill", color: .blue, isSystemCategory: true),
        VisitCategory(name: "Work", icon: "briefcase.fill", color: .purple, isSystemCategory: true),
        VisitCategory(name: "Shopping", icon: "cart.fill", color: .green, isSystemCategory: true),
        VisitCategory(name: "Restaurant", icon: "fork.knife", color: .orange, isSystemCategory: true),
        VisitCategory(name: "Entertainment", icon: "ticket.fill", color: .pink, isSystemCategory: true),
        VisitCategory(name: "Exercise", icon: "figure.run", color: .red, isSystemCategory: true),
        VisitCategory(name: "Healthcare", icon: "cross.case.fill", color: .mint, isSystemCategory: true),
        VisitCategory(name: "Education", icon: "graduationcap.fill", color: .indigo, isSystemCategory: true),
        VisitCategory(name: "Transportation", icon: "tram.fill", color: .brown, isSystemCategory: true),
        VisitCategory(name: "Social", icon: "person.2.fill", color: .cyan, isSystemCategory: true),
        VisitCategory(name: "Errands", icon: "checklist", color: .gray, isSystemCategory: true),
        VisitCategory(name: "Travel", icon: "airplane", color: .teal, isSystemCategory: true)
    ]
    
    static func initializeSystemCategories(in context: ModelContext) {
        // Check if system categories already exist
        let descriptor = FetchDescriptor<VisitCategory>(
            predicate: #Predicate { $0.isSystemCategory == true }
        )
        
        do {
            let existingCategories = try context.fetch(descriptor)
            if existingCategories.isEmpty {
                // Insert system categories
                for category in systemCategories {
                    context.insert(category)
                }
                try context.save()
                print("Initialized \(systemCategories.count) system categories")
            }
        } catch {
            print("Failed to initialize system categories: \(error)")
        }
    }
}

// MARK: - Suggested Tags
struct SuggestedTags {
    static let tagsByCategory: [String: [String]] = [
        "Home": ["cleaning", "cooking", "relaxing", "remote work", "family time", "maintenance"],
        "Work": ["meeting", "deep work", "lunch break", "overtime", "presentation", "deadline"],
        "Shopping": ["groceries", "clothes", "electronics", "quick stop", "window shopping", "returns"],
        "Restaurant": ["breakfast", "lunch", "dinner", "coffee", "date night", "business meal", "takeout"],
        "Entertainment": ["movie", "concert", "sports", "museum", "park", "festival", "gaming"],
        "Exercise": ["gym", "running", "cycling", "yoga", "swimming", "hiking", "sports"],
        "Healthcare": ["doctor", "dentist", "pharmacy", "checkup", "emergency", "therapy"],
        "Education": ["class", "lecture", "study", "library", "exam", "workshop", "conference"],
        "Transportation": ["commute", "waiting", "transfer", "delay", "parking", "fuel stop"],
        "Social": ["friends", "family", "party", "meeting", "date", "networking"],
        "Errands": ["bank", "post office", "car wash", "pet care", "pickup", "dropoff"],
        "Travel": ["airport", "hotel", "sightseeing", "road trip", "vacation", "business trip"]
    ]
    
    static func suggestedTags(for category: String) -> [String] {
        return tagsByCategory[category] ?? []
    }
}

// MARK: - Color Extensions
extension Color {
    func toHex() -> String {
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        
        return String(format: "#%02X%02X%02X", 
                     Int(red * 255),
                     Int(green * 255),
                     Int(blue * 255))
    }
    
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        
        let r, g, b: UInt64
        switch hex.count {
        case 6: // RGB (24-bit)
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            return nil
        }
        
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }
}