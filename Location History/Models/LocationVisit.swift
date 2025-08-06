//
//  LocationVisit.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation
import SwiftData
import SwiftUI

@Model
final class LocationVisit {
    var id: UUID
    var arrivalDate: Date
    var departureDate: Date?
    var latitude: Double
    var longitude: Double
    var horizontalAccuracy: Double
    var placeName: String
    var placeCategory: String?
    var confidence: PlaceConfidence
    var address: String?
    var trackingMode: String
    var batteryLevel: Float?
    var createdAt: Date
    
    // Additional metadata
    var altitude: Double?
    var verticalAccuracy: Double?
    var speed: Double?
    var course: Double?
    var floor: Int?
    
    // Place resolution metadata
    var placeResolutionMethod: String?
    var placeResolutionTime: TimeInterval?
    var isCloudResolved: Bool
    
    // Categories and Tags
    var category: VisitCategory?
    var tags: [String] = []
    var notes: String?
    var isFavorite: Bool = false
    
    // Activity tracking
    var activityType: String?
    var activityConfidence: String?
    
    // Custom naming
    var hasCustomName: Bool = false
    var originalPlaceName: String?
    
    // Import metadata
    var isImported: Bool = false
    var importSource: String?
    var importDate: Date?
    var dayOneUUID: String?
    
    // Journal-specific properties
    var mood: String? // Emoji representation of mood
    var userMemory: String? // User's journal entry/memory
    var weatherCondition: String? // Weather at the time (sunny, rainy, etc.)
    var weatherTemperature: Double? // Temperature in Fahrenheit
    var companions: [String] = [] // Who the user was with
    
    init(
        latitude: Double,
        longitude: Double,
        horizontalAccuracy: Double,
        arrivalDate: Date = Date(),
        placeName: String = "Unknown Location",
        confidence: PlaceConfidence = .low
    ) {
        self.id = UUID()
        self.latitude = latitude
        self.longitude = longitude
        self.horizontalAccuracy = horizontalAccuracy
        self.arrivalDate = arrivalDate
        self.placeName = placeName
        self.confidence = confidence
        self.trackingMode = "unknown"
        self.createdAt = Date()
        self.isCloudResolved = false
    }
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    var duration: TimeInterval? {
        guard let departure = departureDate else { return nil }
        return departure.timeIntervalSince(arrivalDate)
    }
    
    var isActive: Bool {
        departureDate == nil
    }
}

enum PlaceConfidence: Double, Codable, CaseIterable {
    case high = 0.8
    case medium = 0.5
    case low = 0.2
    
    var color: Color {
        switch self {
        case .high: return .green
        case .medium: return .orange
        case .low: return .red
        }
    }
    
    var label: String {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low"
        }
    }
}

// For visit duration recommendations
enum VisitDurationThreshold {
    static let minimum: TimeInterval = 180 // 3 minutes - recommended minimum
    static let significant: TimeInterval = 300 // 5 minutes - considered a real visit
    static let extended: TimeInterval = 1800 // 30 minutes - extended stay
}