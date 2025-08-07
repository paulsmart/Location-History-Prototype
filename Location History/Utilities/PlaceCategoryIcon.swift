//
//  PlaceCategoryIcon.swift
//  Location History
//
//  Created by Assistant on 12/19/24.
//

import SwiftUI

struct PlaceCategoryIcon {
    
    // Get icon and color for a place based on its name and category
    static func icon(for placeName: String, category: String? = nil) -> (icon: String, color: Color) {
        let nameLower = placeName.lowercased()
        let categoryLower = category?.lowercased() ?? ""
        
        // Check custom places first
        if nameLower == "home" {
            return ("house.fill", .blue)
        }
        if nameLower == "work" || nameLower.contains("office") {
            return ("briefcase.fill", .purple)
        }
        
        // Check category-based icons
        if let categoryIcon = categoryBasedIcon(categoryLower) {
            return categoryIcon
        }
        
        // Check name-based patterns
        if let nameIcon = nameBasedIcon(nameLower) {
            return nameIcon
        }
        
        // Default
        return ("mappin.circle.fill", .gray)
    }
    
    private static func categoryBasedIcon(_ category: String) -> (String, Color)? {
        // Food & Drink
        if category.contains("restaurant") || category.contains("food") {
            return ("fork.knife", .orange)
        }
        if category.contains("cafe") || category.contains("coffee") {
            return ("cup.and.saucer.fill", .brown)
        }
        if category.contains("bar") || category.contains("nightlife") || category.contains("pub") {
            return ("wineglass.fill", .purple)
        }
        if category.contains("bakery") {
            return ("birthday.cake.fill", .pink)
        }
        if category.contains("brewery") || category.contains("beer") {
            return ("mug.fill", .orange)
        }
        
        // Shopping
        if category.contains("store") || category.contains("shop") || category.contains("retail") {
            return ("cart.fill", .green)
        }
        if category.contains("grocery") || category.contains("supermarket") {
            return ("basket.fill", .green)
        }
        if category.contains("mall") || category.contains("shopping") {
            return ("bag.fill", .mint)
        }
        
        // Transportation
        if category.contains("gas") || category.contains("fuel") {
            return ("fuelpump.fill", .red)
        }
        if category.contains("parking") {
            return ("parkingsign.circle.fill", .blue)
        }
        if category.contains("airport") {
            return ("airplane", .indigo)
        }
        if category.contains("train") || category.contains("station") || category.contains("transit") {
            return ("tram.fill", .blue)
        }
        if category.contains("bus") {
            return ("bus.fill", .blue)
        }
        if category.contains("ev") || category.contains("charging") {
            return ("bolt.car.fill", .green)
        }
        
        // Health & Medical
        if category.contains("hospital") || category.contains("medical") {
            return ("cross.fill", .red)
        }
        if category.contains("pharmacy") || category.contains("drugstore") {
            return ("pills.fill", .cyan)
        }
        if category.contains("dentist") || category.contains("dental") {
            return ("mouth.fill", .teal)
        }
        if category.contains("veterinary") || category.contains("vet") {
            return ("pawprint.fill", .brown)
        }
        
        // Education
        if category.contains("school") || category.contains("education") {
            return ("graduationcap.fill", .blue)
        }
        if category.contains("university") || category.contains("college") {
            return ("building.columns.fill", .indigo)
        }
        if category.contains("library") {
            return ("books.vertical.fill", .purple)
        }
        
        // Recreation & Entertainment
        if category.contains("gym") || category.contains("fitness") {
            return ("figure.strengthtraining.traditional", .orange)
        }
        if category.contains("park") || category.contains("garden") {
            return ("tree.fill", .green)
        }
        if category.contains("beach") {
            return ("beach.umbrella.fill", .cyan)
        }
        if category.contains("theater") || category.contains("theatre") || category.contains("cinema") {
            return ("theatermasks.fill", .purple)
        }
        if category.contains("museum") || category.contains("gallery") {
            return ("building.columns.circle.fill", .brown)
        }
        if category.contains("stadium") || category.contains("arena") {
            return ("sportscourt.fill", .green)
        }
        if category.contains("zoo") || category.contains("aquarium") {
            return ("tortoise.fill", .green)
        }
        if category.contains("spa") || category.contains("salon") {
            return ("sparkles", .pink)
        }
        
        // Accommodation
        if category.contains("hotel") || category.contains("motel") {
            return ("bed.double.fill", .blue)
        }
        if category.contains("lodging") || category.contains("inn") {
            return ("house.lodge.fill", .brown)
        }
        
        // Services
        if category.contains("bank") || category.contains("financial") {
            return ("building.columns.fill", .green)
        }
        if category.contains("atm") {
            return ("creditcard.fill", .blue)
        }
        if category.contains("post") || category.contains("mail") {
            return ("envelope.fill", .blue)
        }
        if category.contains("police") {
            return ("shield.fill", .blue)
        }
        if category.contains("fire") {
            return ("flame.fill", .red)
        }
        
        // Religious
        if category.contains("church") || category.contains("cathedral") {
            return ("cross.fill", .purple)
        }
        if category.contains("mosque") {
            return ("moon.stars.fill", .green)
        }
        if category.contains("temple") || category.contains("synagogue") {
            return ("star.fill", .blue)
        }
        
        return nil
    }
    
    private static func nameBasedIcon(_ name: String) -> (String, Color)? {
        // Food & Drink chains/keywords
        if name.contains("starbucks") || name.contains("coffee") {
            return ("cup.and.saucer.fill", .brown)
        }
        if name.contains("mcdonald") || name.contains("burger") {
            return ("fork.knife", .red)
        }
        if name.contains("pizza") {
            return ("fork.knife.circle.fill", .orange)
        }
        if name.contains("sushi") || name.contains("japanese") {
            return ("fork.knife", .red)
        }
        if name.contains("chinese") || name.contains("thai") || name.contains("asian") {
            return ("fork.knife", .orange)
        }
        if name.contains("mexican") || name.contains("taco") {
            return ("fork.knife", .orange)
        }
        
        // Stores
        if name.contains("walmart") || name.contains("target") || name.contains("costco") {
            return ("cart.fill", .blue)
        }
        if name.contains("apple store") {
            return ("applelogo", .gray)
        }
        if name.contains("walgreens") || name.contains("cvs") {
            return ("pills.fill", .red)
        }
        
        // Religious places
        if name.contains("church") || name.contains("chapel") {
            return ("building.columns.circle.fill", .purple)
        }
        if name.contains("temple") && (name.contains("latter-day") || name.contains("lds")) {
            return ("building.columns.circle.fill", .blue)
        }
        
        // Fitness
        if name.contains("gym") || name.contains("fitness") || name.contains("crossfit") {
            return ("figure.strengthtraining.traditional", .orange)
        }
        if name.contains("yoga") || name.contains("pilates") {
            return ("figure.yoga", .purple)
        }
        if name.contains("pool") || name.contains("swim") {
            return ("figure.pool.swim", .cyan)
        }
        
        // Transportation
        if name.contains("airport") {
            return ("airplane", .blue)
        }
        if name.contains("station") {
            return ("tram.fill", .gray)
        }
        
        // Hotels/Accommodation
        if name.contains("hotel") || name.contains("inn") || name.contains("suites") {
            return ("bed.double.fill", .blue)
        }
        if name.contains("airbnb") {
            return ("house.fill", .red)
        }
        
        // Healthcare
        if name.contains("clinic") || name.contains("medical") || name.contains("health") {
            return ("cross.circle.fill", .red)
        }
        
        return nil
    }
    
    // Get a simple category label from complex category strings
    static func simplifyCategory(_ category: String?) -> String? {
        guard let category = category else { return nil }
        
        let cat = category.lowercased()
        
        // Map common categories to simple labels
        if cat.contains("restaurant") { return "Restaurant" }
        if cat.contains("cafe") || cat.contains("coffee") { return "Café" }
        if cat.contains("bar") || cat.contains("nightlife") { return "Bar" }
        if cat.contains("store") || cat.contains("shop") { return "Store" }
        if cat.contains("grocery") { return "Grocery" }
        if cat.contains("gas") { return "Gas Station" }
        if cat.contains("parking") { return "Parking" }
        if cat.contains("gym") || cat.contains("fitness") { return "Gym" }
        if cat.contains("park") { return "Park" }
        if cat.contains("school") { return "School" }
        if cat.contains("hospital") { return "Hospital" }
        if cat.contains("pharmacy") { return "Pharmacy" }
        if cat.contains("bank") { return "Bank" }
        if cat.contains("hotel") { return "Hotel" }
        if cat.contains("church") { return "Church" }
        if cat.contains("temple") { return "Temple" }
        
        // Clean up category string if no match
        return category
            .replacingOccurrences(of: "MKPOICategory", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
}