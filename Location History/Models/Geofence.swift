//
//  Geofence.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import CoreLocation
import SwiftData

@Model
final class Geofence {
    var id: UUID
    var name: String
    var latitude: Double
    var longitude: Double
    var radius: Double // in meters
    var notifyOnEntry: Bool
    var notifyOnExit: Bool
    var isActive: Bool
    var createdAt: Date
    var lastTriggered: Date?
    var triggerCount: Int
    
    // Notification settings
    var entryMessage: String?
    var exitMessage: String?
    var minimumDwellTime: TimeInterval // Minimum time before triggering
    
    init(
        name: String,
        coordinate: CLLocationCoordinate2D,
        radius: Double = 100,
        notifyOnEntry: Bool = true,
        notifyOnExit: Bool = true
    ) {
        self.id = UUID()
        self.name = name
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.radius = radius
        self.notifyOnEntry = notifyOnEntry
        self.notifyOnExit = notifyOnExit
        self.isActive = true
        self.createdAt = Date()
        self.triggerCount = 0
        self.minimumDwellTime = 60 // 1 minute default
    }
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    var clCircularRegion: CLCircularRegion {
        let region = CLCircularRegion(
            center: coordinate,
            radius: radius,
            identifier: id.uuidString
        )
        region.notifyOnEntry = notifyOnEntry
        region.notifyOnExit = notifyOnExit
        return region
    }
    
    func contains(_ location: CLLocation) -> Bool {
        let fenceLocation = CLLocation(latitude: latitude, longitude: longitude)
        return location.distance(from: fenceLocation) <= radius
    }
}

// Predefined geofence templates
extension Geofence {
    static func home(at coordinate: CLLocationCoordinate2D) -> Geofence {
        let fence = Geofence(
            name: "Home",
            coordinate: coordinate,
            radius: 50,
            notifyOnEntry: false,
            notifyOnExit: true
        )
        fence.exitMessage = "You've left home"
        return fence
    }
    
    static func work(at coordinate: CLLocationCoordinate2D) -> Geofence {
        let fence = Geofence(
            name: "Work",
            coordinate: coordinate,
            radius: 100,
            notifyOnEntry: true,
            notifyOnExit: true
        )
        fence.entryMessage = "Welcome to work"
        fence.exitMessage = "Leaving work"
        return fence
    }
    
    static func custom(name: String, at coordinate: CLLocationCoordinate2D, radius: Double) -> Geofence {
        return Geofence(
            name: name,
            coordinate: coordinate,
            radius: radius
        )
    }
}