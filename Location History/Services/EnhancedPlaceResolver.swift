//
//  EnhancedPlaceResolver.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import Foundation
import MapKit
import CoreLocation

/// Enhanced place resolver that tries multiple strategies to get the best place name
class EnhancedPlaceResolver: PlaceResolving {
    private let searchRadii: [CLLocationDistance] = [50, 100, 200, 500] // Try expanding radii
    
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        print("🔍 EnhancedPlaceResolver: Starting resolution for \(coordinate.latitude), \(coordinate.longitude)")
        
        // Strategy 1: Try MKLocalSearch with natural language query
        if let place = await searchNearbyPlaces(at: coordinate) {
            print("✅ Found via natural language search: \(place.name)")
            return place
        }
        
        // Strategy 2: Try POI search with expanding radius
        if let place = await searchPointsOfInterest(at: coordinate) {
            print("✅ Found via POI search: \(place.name)")
            return place
        }
        
        // Strategy 3: Try reverse geocoding with MapKit
        if let place = await reverseGeocodeWithMapKit(at: coordinate) {
            print("✅ Found via MapKit geocoding: \(place.name)")
            return place
        }
        
        // Strategy 4: Try CLGeocoder as last resort
        if let place = await reverseGeocodeWithCoreLocation(at: coordinate) {
            print("✅ Found via CLGeocoder: \(place.name)")
            return place
        }
        
        print("❌ All resolution strategies failed")
        return nil
    }
    
    // MARK: - Strategy 1: Natural Language Search
    private func searchNearbyPlaces(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        for radius in searchRadii {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = "nearby"
            request.region = MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: radius * 2,
                longitudinalMeters: radius * 2
            )
            
            do {
                let search = MKLocalSearch(request: request)
                let response = try await search.start()
                
                if let closestItem = findClosestItem(from: response.mapItems, to: coordinate, maxDistance: radius) {
                    return createPlace(from: closestItem, userCoordinate: coordinate, method: "Natural Language Search")
                }
            } catch {
                print("Natural language search error: \(error)")
            }
        }
        return nil
    }
    
    // MARK: - Strategy 2: POI Search
    private func searchPointsOfInterest(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        for radius in searchRadii {
            let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: radius)
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [
                .restaurant, .cafe, .nightlife, .bakery, .brewery, .winery,
                .store, .gasStation, .evCharger, .parking,
                .theater, .museum, .library, .stadium, .zoo, .aquarium,
                .hotel, .hospital, .pharmacy,
                .school, .university, .postOffice, .police, .fireStation,
                .publicTransport, .airport, .marina,
                .beach, .park, .nationalPark, .campground,
                .spa, .bank, .atm,
                .movieTheater
            ])
            
            do {
                let search = MKLocalSearch(request: request)
                let response = try await search.start()
                
                if let closestItem = findClosestItem(from: response.mapItems, to: coordinate, maxDistance: radius) {
                    return createPlace(from: closestItem, userCoordinate: coordinate, method: "POI Search")
                }
            } catch {
                print("POI search error for radius \(radius): \(error)")
            }
        }
        return nil
    }
    
    // MARK: - Strategy 3: MapKit Reverse Geocoding
    private func reverseGeocodeWithMapKit(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        let request = MKLocalSearch.Request()
        request.region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 100,
            longitudinalMeters: 100
        )
        
        // Try searching for the address at this location
        request.resultTypes = [.address, .pointOfInterest]
        
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            if let firstItem = response.mapItems.first {
                return createPlace(from: firstItem, userCoordinate: coordinate, method: "MapKit Geocode")
            }
        } catch {
            print("MapKit geocoding error: \(error)")
        }
        
        return nil
    }
    
    // MARK: - Strategy 4: Core Location Geocoding
    private func reverseGeocodeWithCoreLocation(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocationWithLogging(location)
            
            if let placemark = placemarks.first {
                var name = "Location"
                var confidence: PlaceConfidence = .low
                
                // Build name from best available data
                if let areaOfInterest = placemark.areasOfInterest?.first {
                    name = areaOfInterest
                    confidence = .high
                } else if let poi = placemark.name, !poi.isEmpty && poi != placemark.thoroughfare {
                    name = poi
                    confidence = .high
                } else if let streetNumber = placemark.subThoroughfare,
                          let street = placemark.thoroughfare {
                    name = "\(streetNumber) \(street)"
                    confidence = .medium
                } else if let street = placemark.thoroughfare {
                    name = street
                    confidence = .medium
                } else if let neighborhood = placemark.subLocality {
                    name = neighborhood
                    confidence = .medium
                } else if let locality = placemark.locality {
                    name = locality
                    confidence = .low
                }
                
                // Format address
                var addressComponents: [String] = []
                if let streetNumber = placemark.subThoroughfare {
                    addressComponents.append(streetNumber)
                }
                if let street = placemark.thoroughfare {
                    addressComponents.append(street)
                }
                if let neighborhood = placemark.subLocality {
                    addressComponents.append(neighborhood)
                }
                if let city = placemark.locality {
                    addressComponents.append(city)
                }
                if let state = placemark.administrativeArea {
                    addressComponents.append(state)
                }
                if let zip = placemark.postalCode {
                    addressComponents.append(zip)
                }
                
                let address = addressComponents.joined(separator: ", ")
                
                return ResolvedPlace(
                    name: name,
                    category: nil,
                    address: address.isEmpty ? nil : address,
                    confidence: confidence,
                    coordinate: coordinate,
                    resolutionMethod: "CLGeocoder",
                    isCloudResolved: true
                )
            }
        } catch {
            print("CLGeocoder error: \(error)")
        }
        
        return nil
    }
    
    // MARK: - Helper Methods
    private func findClosestItem(from items: [MKMapItem], to coordinate: CLLocationCoordinate2D, maxDistance: CLLocationDistance) -> MKMapItem? {
        var closestItem: MKMapItem?
        var closestDistance = Double.infinity
        
        for item in items {
            let itemCoordinate: CLLocationCoordinate2D
            if #available(iOS 26.0, *) {
                itemCoordinate = item.location?.coordinate ?? item.placemark.coordinate
            } else {
                itemCoordinate = item.placemark.coordinate
            }
            let distance = distance(from: coordinate, to: itemCoordinate)
            
            if distance < closestDistance && distance <= maxDistance {
                closestDistance = distance
                closestItem = item
            }
        }
        
        return closestItem
    }
    
    private func createPlace(from mapItem: MKMapItem, userCoordinate: CLLocationCoordinate2D, method: String) -> ResolvedPlace {
        let itemCoordinate: CLLocationCoordinate2D
        if #available(iOS 26.0, *) {
            itemCoordinate = mapItem.location?.coordinate ?? mapItem.placemark.coordinate
        } else {
            itemCoordinate = mapItem.placemark.coordinate
        }
        let distance = distance(from: userCoordinate, to: itemCoordinate)
        
        // Determine name
        var name = mapItem.name ?? "Unknown Place"
        
        // If the name is just a street address, try to enhance it
        if name.first?.isNumber == true, let poi = mapItem.pointOfInterestCategory {
            let poiName = formatPOICategory(poi)
            name = "\(poiName) at \(name)"
        }
        
        // Get address
        var address: String?
        if #available(iOS 18.0, *) {
            if let representations = mapItem.addressRepresentations?.first {
                address = representations.formattedAddress
            }
        } else {
            // Build address from placemark
            let placemark = mapItem.placemark
            var components: [String] = []
            if let street = placemark.thoroughfare {
                if let number = placemark.subThoroughfare {
                    components.append("\(number) \(street)")
                } else {
                    components.append(street)
                }
            }
            if let city = placemark.locality {
                components.append(city)
            }
            if let state = placemark.administrativeArea {
                components.append(state)
            }
            if let zip = placemark.postalCode {
                components.append(zip)
            }
            address = components.isEmpty ? nil : components.joined(separator: ", ")
        }
        
        return ResolvedPlace(
            name: name,
            category: mapItem.pointOfInterestCategory?.rawValue,
            address: address,
            confidence: calculateConfidence(distance: distance),
            coordinate: userCoordinate,
            resolutionMethod: method,
            isCloudResolved: true
        )
    }
    
    private func formatPOICategory(_ category: MKPointOfInterestCategory) -> String {
        let rawValue = category.rawValue
        return rawValue
            .replacingOccurrences(of: "MKPOICategory", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
    
    private func distance(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> CLLocationDistance {
        let fromLocation = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let toLocation = CLLocation(latitude: to.latitude, longitude: to.longitude)
        return fromLocation.distance(from: toLocation)
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<25: return .high
        case 25..<100: return .medium
        default: return .low
        }
    }
}