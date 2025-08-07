//
//  SmartPlaceDetector.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import Foundation
import SwiftData
import CoreLocation

@MainActor
class SmartPlaceDetector {
    private let modelContext: ModelContext
    private let homeStartHour = 22  // 10 PM
    private let homeEndHour = 6     // 6 AM
    private let workTimeRange = 9...17  // 9 AM to 5 PM
    private let minVisitsForSuggestion = 3
    private let locationRadius: Double = 100 // meters
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    func shouldSuggestAsHome(coordinate: CLLocationCoordinate2D) async -> Bool {
        // Check if already has a "Home" nickname nearby
        if await hasNicknameNearby("Home", coordinate: coordinate) {
            return false
        }
        
        // Get visits near this location
        let nearbyVisits = await getVisitsNearLocation(coordinate: coordinate)
        
        // Count overnight visits
        let overnightVisits = nearbyVisits.filter { visit in
            isOvernightVisit(visit)
        }
        
        // Need at least 3 overnight visits to suggest as home
        guard overnightVisits.count >= minVisitsForSuggestion else {
            return false
        }
        
        // Check if this is the most frequent overnight location
        let allOvernightVisits = await getAllOvernightVisits()
        let locationGroups = groupVisitsByLocation(allOvernightVisits)
        
        // Find the most frequent overnight location
        let mostFrequent = locationGroups.max { $0.visits.count < $1.visits.count }
        
        // Check if this location is the most frequent
        if let mostFrequent = mostFrequent {
            let distance = distanceBetween(coordinate, mostFrequent.coordinate)
            return distance < locationRadius
        }
        
        return false
    }
    
    func shouldSuggestAsWork(coordinate: CLLocationCoordinate2D) async -> Bool {
        // Check if already has a "Work" or "Office" nickname nearby
        let hasWork = await hasNicknameNearby("Work", coordinate: coordinate)
        let hasOffice = await hasNicknameNearby("Office", coordinate: coordinate)
        if hasWork || hasOffice {
            return false
        }
        
        // Get visits near this location
        let nearbyVisits = await getVisitsNearLocation(coordinate: coordinate)
        
        // Count weekday daytime visits
        let workdayVisits = nearbyVisits.filter { visit in
            isWorkdayVisit(visit)
        }
        
        // Need at least 3 workday visits to suggest as work
        guard workdayVisits.count >= minVisitsForSuggestion else {
            return false
        }
        
        // Check if this is the most frequent workday location
        let allWorkdayVisits = await getAllWorkdayVisits()
        let locationGroups = groupVisitsByLocation(allWorkdayVisits)
        
        // Find the most frequent workday location (excluding home if detected)
        let homeCoordinate = await getHomeCoordinate()
        let workLocations = locationGroups.filter { group in
            if let home = homeCoordinate {
                return distanceBetween(group.coordinate, home) > locationRadius * 2
            }
            return true
        }
        
        let mostFrequent = workLocations.max { $0.visits.count < $1.visits.count }
        
        // Check if this location is the most frequent
        if let mostFrequent = mostFrequent {
            let distance = distanceBetween(coordinate, mostFrequent.coordinate)
            return distance < locationRadius
        }
        
        return false
    }
    
    // MARK: - Helper Methods
    
    private func hasNicknameNearby(_ nickname: String, coordinate: CLLocationCoordinate2D) async -> Bool {
        let descriptor = FetchDescriptor<CustomLocationName>(
            predicate: #Predicate { name in
                name.name.localizedStandardContains(nickname)
            }
        )
        
        guard let customNames = try? modelContext.fetch(descriptor) else {
            return false
        }
        
        for customName in customNames {
            let customCoordinate = CLLocationCoordinate2D(
                latitude: customName.latitude,
                longitude: customName.longitude
            )
            if distanceBetween(coordinate, customCoordinate) < locationRadius {
                return true
            }
        }
        
        return false
    }
    
    private func getVisitsNearLocation(coordinate: CLLocationCoordinate2D) async -> [LocationVisit] {
        let allVisits = try? modelContext.fetch(FetchDescriptor<LocationVisit>())
        guard let allVisits = allVisits else { return [] }
        
        return allVisits.filter { visit in
            distanceBetween(visit.coordinate, coordinate) < locationRadius
        }
    }
    
    private func getAllOvernightVisits() async -> [LocationVisit] {
        let allVisits = try? modelContext.fetch(FetchDescriptor<LocationVisit>())
        guard let allVisits = allVisits else { return [] }
        
        return allVisits.filter { isOvernightVisit($0) }
    }
    
    private func getAllWorkdayVisits() async -> [LocationVisit] {
        let allVisits = try? modelContext.fetch(FetchDescriptor<LocationVisit>())
        guard let allVisits = allVisits else { return [] }
        
        return allVisits.filter { isWorkdayVisit($0) }
    }
    
    private func getHomeCoordinate() async -> CLLocationCoordinate2D? {
        let descriptor = FetchDescriptor<CustomLocationName>(
            predicate: #Predicate { name in
                name.name.localizedStandardContains("Home")
            }
        )
        
        guard let customNames = try? modelContext.fetch(descriptor),
              let home = customNames.first else {
            return nil
        }
        
        return CLLocationCoordinate2D(
            latitude: home.latitude,
            longitude: home.longitude
        )
    }
    
    private func isOvernightVisit(_ visit: LocationVisit) -> Bool {
        let calendar = Calendar.current
        let arrivalHour = calendar.component(.hour, from: visit.arrivalDate)
        
        // Check if visit includes overnight hours
        if let departureDate = visit.departureDate {
            let departureHour = calendar.component(.hour, from: departureDate)
            
            // Check if the visit spans overnight hours
            if arrivalHour >= homeStartHour || arrivalHour <= homeEndHour || 
               departureHour >= homeStartHour || departureHour <= homeEndHour {
                return true
            }
            
            // Check if visit spans across midnight
            if arrivalHour > departureHour {
                return true
            }
        } else {
            // Ongoing visit during overnight hours
            if arrivalHour >= homeStartHour || arrivalHour <= homeEndHour {
                return true
            }
        }
        
        return false
    }
    
    private func isWorkdayVisit(_ visit: LocationVisit) -> Bool {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: visit.arrivalDate)
        let arrivalHour = calendar.component(.hour, from: visit.arrivalDate)
        
        // Check if it's a weekday (Monday = 2, Friday = 6)
        guard weekday >= 2 && weekday <= 6 else {
            return false
        }
        
        // Check if visit is during work hours
        if arrivalHour >= 9 && arrivalHour <= 17 {
            return true
        }
        
        if let departureDate = visit.departureDate {
            let departureHour = calendar.component(.hour, from: departureDate)
            // Check if visit overlaps with work hours
            if (arrivalHour < 17 && departureHour > 9) {
                return true
            }
        }
        
        return false
    }
    
    private func groupVisitsByLocation(_ visits: [LocationVisit]) -> [(coordinate: CLLocationCoordinate2D, visits: [LocationVisit])] {
        var groups: [(coordinate: CLLocationCoordinate2D, visits: [LocationVisit])] = []
        
        for visit in visits {
            var addedToGroup = false
            
            // Check if this visit belongs to an existing group
            for i in 0..<groups.count {
                if distanceBetween(visit.coordinate, groups[i].coordinate) < locationRadius {
                    groups[i].visits.append(visit)
                    addedToGroup = true
                    break
                }
            }
            
            // Create new group if not added to existing
            if !addedToGroup {
                groups.append((coordinate: visit.coordinate, visits: [visit]))
            }
        }
        
        return groups
    }
    
    private func distanceBetween(_ coord1: CLLocationCoordinate2D, _ coord2: CLLocationCoordinate2D) -> Double {
        let location1 = CLLocation(latitude: coord1.latitude, longitude: coord1.longitude)
        let location2 = CLLocation(latitude: coord2.latitude, longitude: coord2.longitude)
        return location1.distance(from: location2)
    }
}

// MARK: - Analytics Extension

extension SmartPlaceDetector {
    struct PlacePattern {
        let coordinate: CLLocationCoordinate2D
        let visitCount: Int
        let totalDuration: TimeInterval
        let mostCommonTimeOfDay: String
        let confidence: Double
    }
    
    func analyzeVisitPatterns() async -> (home: PlacePattern?, work: PlacePattern?) {
        let overnightVisits = await getAllOvernightVisits()
        let workdayVisits = await getAllWorkdayVisits()
        
        let homePattern = analyzePattern(for: overnightVisits, type: .home)
        let workPattern = analyzePattern(for: workdayVisits, type: .work)
        
        return (homePattern, workPattern)
    }
    
    private enum PlaceType {
        case home, work
    }
    
    private func analyzePattern(for visits: [LocationVisit], type: PlaceType) -> PlacePattern? {
        guard !visits.isEmpty else { return nil }
        
        let groups = groupVisitsByLocation(visits)
        guard let mostFrequent = groups.max(by: { $0.visits.count < $1.visits.count }) else {
            return nil
        }
        
        let totalDuration = mostFrequent.visits.reduce(0) { total, visit in
            total + (visit.duration ?? 0)
        }
        
        let confidence = Double(mostFrequent.visits.count) / Double(visits.count)
        
        return PlacePattern(
            coordinate: mostFrequent.coordinate,
            visitCount: mostFrequent.visits.count,
            totalDuration: totalDuration,
            mostCommonTimeOfDay: type == .home ? "Night" : "Day",
            confidence: confidence
        )
    }
}