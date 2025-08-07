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
        
        // Strategy 1: Try MultiServiceGeocoder first for high-confidence POIs
        if let place = await searchWithMultiServiceGeocoder(at: coordinate) {
            print("✅ Found via MultiServiceGeocoder: \(place.name) (confidence: \(place.confidence))")
            return place
        }
        
        // Strategy 2: Try MKLocalSearch with natural language query
        if let place = await searchNearbyPlaces(at: coordinate) {
            print("✅ Found via natural language search: \(place.name)")
            return place
        }
        
        // Strategy 3: Try POI search with expanding radius
        if let place = await searchPointsOfInterest(at: coordinate) {
            print("✅ Found via POI search: \(place.name)")
            return place
        }
        
        // Strategy 4: Try reverse geocoding with MapKit
        if let place = await reverseGeocodeWithMapKit(at: coordinate) {
            print("✅ Found via MapKit geocoding: \(place.name)")
            return place
        }
        
        // Strategy 5: Try CLGeocoder as last resort
        if let place = await reverseGeocodeWithCoreLocation(at: coordinate) {
            print("✅ Found via CLGeocoder: \(place.name)")
            return place
        }
        
        print("❌ All resolution strategies failed")
        return nil
    }
    
    // MARK: - Strategy 1: MultiServiceGeocoder for high-confidence POIs
    private func searchWithMultiServiceGeocoder(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        let geocoder = MultiServiceGeocoder()
        let groupedPlaces = await geocoder.searchNearbyGrouped(
            coordinate: coordinate,
            radius: 100 // Use a reasonable radius for exact matches
        )
        
        // Get the visit's address for comparison
        let visitAddress = await getAddress(for: coordinate)
        
        // Look for exact address matches first
        if let visitAddress = visitAddress {
            for place in groupedPlaces {
                // Get address for this POI
                let poiAddress = await getAddress(for: place.coordinate)
                
                if let poiAddress = poiAddress, 
                   addressesMatch(visitAddress, poiAddress) {
                    // Exact address match - use this place with HIGH confidence
                    print("🎯 Found exact address match: \(place.primaryName)")
                    return ResolvedPlace(
                        name: place.primaryName,
                        category: place.category,
                        address: poiAddress,
                        confidence: .high, // Always high for exact address matches
                        coordinate: coordinate,
                        resolutionMethod: "MultiServiceGeocoder (exact address)",
                        isCloudResolved: true
                    )
                }
            }
        }
        
        // If no exact address match, use the highest confidence place if it's very close
        if let bestPlace = groupedPlaces.first(where: { $0.confidence == .high && $0.distance < 25 }) {
            return ResolvedPlace(
                name: bestPlace.primaryName,
                category: bestPlace.category,
                address: visitAddress,
                confidence: bestPlace.confidence,
                coordinate: coordinate,
                resolutionMethod: "MultiServiceGeocoder (proximity)",
                isCloudResolved: true
            )
        }
        
        return nil
    }
    
    // MARK: - Address Helper Methods
    private func getAddress(for coordinate: CLLocationCoordinate2D) async -> String? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            if let placemark = placemarks.first {
                var components: [String] = []
                
                // Build street address
                if let number = placemark.subThoroughfare {
                    components.append(number)
                }
                if let street = placemark.thoroughfare {
                    components.append(street)
                }
                
                return components.isEmpty ? nil : components.joined(separator: " ")
            }
        } catch {
            print("Failed to get address: \(error)")
        }
        
        return nil
    }
    
    private func addressesMatch(_ address1: String, _ address2: String) -> Bool {
        // Normalize addresses for comparison
        let normalized1 = address1.lowercased()
            .replacingOccurrences(of: "street", with: "st")
            .replacingOccurrences(of: "avenue", with: "ave")
            .replacingOccurrences(of: "road", with: "rd")
            .replacingOccurrences(of: "lane", with: "ln")
            .replacingOccurrences(of: "drive", with: "dr")
            .replacingOccurrences(of: "boulevard", with: "blvd")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        let normalized2 = address2.lowercased()
            .replacingOccurrences(of: "street", with: "st")
            .replacingOccurrences(of: "avenue", with: "ave")
            .replacingOccurrences(of: "road", with: "rd")
            .replacingOccurrences(of: "lane", with: "ln")
            .replacingOccurrences(of: "drive", with: "dr")
            .replacingOccurrences(of: "boulevard", with: "blvd")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        return normalized1 == normalized2
    }
    
    // MARK: - Strategy 2: Natural Language Search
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
                
                if let closestItem = await findBestItem(from: response.mapItems, at: coordinate, maxDistance: radius) {
                    return createPlace(from: closestItem, userCoordinate: coordinate, method: "Natural Language Search")
                }
            } catch {
                print("Natural language search error: \(error)")
            }
        }
        return nil
    }
    
    // MARK: - Strategy 3: POI Search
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
                
                if let bestItem = await findBestItem(from: response.mapItems, at: coordinate, maxDistance: radius) {
                    return createPlace(from: bestItem, userCoordinate: coordinate, method: "POI Search")
                }
            } catch {
                print("POI search error for radius \(radius): \(error)")
            }
        }
        return nil
    }
    
    // MARK: - Strategy 4: MapKit Reverse Geocoding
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
    
    // MARK: - Strategy 5: Core Location Geocoding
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
                    // Use street address as name when no POI found (Google Maps style)
                    name = "\(streetNumber) \(street)"
                    confidence = .medium
                } else if let street = placemark.thoroughfare {
                    name = street
                    confidence = .medium
                } else if let neighborhood = placemark.subLocality {
                    name = neighborhood
                    confidence = .low
                } else if let locality = placemark.locality {
                    name = locality
                    confidence = .low
                }
                
                // Format address Google-style: "123 Main St, City, ST 12345" (no country)
                let address = formatGoogleStyleAddress(from: placemark) ?? ""
                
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
    private func findBestItem(from items: [MKMapItem], at coordinate: CLLocationCoordinate2D, maxDistance: CLLocationDistance) async -> MKMapItem? {
        // Get the visit's address
        let visitAddress = await getAddress(for: coordinate)
        
        var bestItem: MKMapItem?
        var bestScore = -1.0
        
        for item in items {
            let itemCoordinate: CLLocationCoordinate2D
            if #available(iOS 26.0, *) {
                itemCoordinate = item.location?.coordinate ?? item.placemark.coordinate
            } else {
                itemCoordinate = item.placemark.coordinate
            }
            
            let distance = distance(from: coordinate, to: itemCoordinate)
            
            // Skip if too far
            if distance > maxDistance { continue }
            
            // Calculate score based on distance and address match
            var score = (maxDistance - distance) / maxDistance // 0 to 1 based on proximity
            
            // Check for address match
            if let visitAddress = visitAddress {
                let itemAddress = await getAddress(for: itemCoordinate)
                if let itemAddress = itemAddress, addressesMatch(visitAddress, itemAddress) {
                    score += 2.0 // Heavy bonus for address match
                }
            }
            
            // Check if it's a POI (not just an address)
            if item.name != nil && item.pointOfInterestCategory != nil {
                score += 0.5 // Bonus for being a named POI
            }
            
            if score > bestScore {
                bestScore = score
                bestItem = item
            }
        }
        
        return bestItem
    }
    
    private func createPlace(from mapItem: MKMapItem, userCoordinate: CLLocationCoordinate2D, method: String) -> ResolvedPlace {
        let itemCoordinate: CLLocationCoordinate2D
        if #available(iOS 26.0, *) {
            itemCoordinate = mapItem.location?.coordinate ?? mapItem.placemark.coordinate
        } else {
            itemCoordinate = mapItem.placemark.coordinate
        }
        let distance = distance(from: userCoordinate, to: itemCoordinate)
        
        // Get address first
        var address: String?
        if #available(iOS 18.0, *) {
            if let representations = mapItem.addressRepresentations?.first {
                address = representations.formattedAddress
            }
        } else {
            // Build address from placemark
            address = formatGoogleStyleAddress(from: mapItem.placemark)
        }
        
        // Determine name - use POI name if available, otherwise use address
        var name: String
        
        if let poiName = mapItem.name, !poiName.isEmpty {
            // Has a POI name
            name = poiName
        } else {
            // No POI name - use street address as name (Google Maps style)
            if let streetAddress = address?.components(separatedBy: ",").first {
                name = streetAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                name = "Unknown Place"
            }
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
    
    // Format address Google Maps style: "123 Main St, City, ST 12345" (no country)
    private func formatGoogleStyleAddress(from placemark: CLPlacemark) -> String? {
        var components: [String] = []
        
        // Street address
        if let number = placemark.subThoroughfare,
           let street = placemark.thoroughfare {
            components.append("\(number) \(street)")
        } else if let street = placemark.thoroughfare {
            components.append(street)
        }
        
        // City
        if let city = placemark.locality {
            components.append(city)
        }
        
        // State and ZIP together
        var stateZip: [String] = []
        if let state = placemark.administrativeArea {
            stateZip.append(state)
        }
        if let zip = placemark.postalCode {
            stateZip.append(zip)
        }
        if !stateZip.isEmpty {
            components.append(stateZip.joined(separator: " "))
        }
        
        return components.isEmpty ? nil : components.joined(separator: ", ")
    }
}