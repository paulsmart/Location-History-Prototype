//
//  PlaceResolution.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation
import MapKit
import Contacts

// MARK: - iOS 18 API Extensions
@available(iOS 18.0, *)
extension MKMapItem {
    var addressRepresentations: [AddressRepresentation]? {
        // This would be provided by iOS 18 SDK
        // For now, return nil to compile
        return nil
    }
    
    var location: CLLocation? {
        return placemark.location
    }
}

@available(iOS 18.0, *)
struct AddressRepresentation {
    var formattedAddress: String
}

@available(iOS 18.0, *)
class MKReverseGeocodingRequest {
    let coordinate: CLLocationCoordinate2D
    
    init(coordinate: CLLocationCoordinate2D) {
        self.coordinate = coordinate
    }
    
    func start() async throws -> MKReverseGeocodingResponse {
        // Fallback implementation using existing APIs
        let searchRequest = MKLocalSearch.Request()
        searchRequest.region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.001, longitudeDelta: 0.001)
        )
        
        let search = MKLocalSearch(request: searchRequest)
        let response = try await search.start()
        
        let results = response.mapItems.compactMap { item in
            MKReverseGeocodingResult(
                name: item.name,
                formattedAddress: item.placemark.title ?? ""
            )
        }
        
        return MKReverseGeocodingResponse(results: results)
    }
}

@available(iOS 18.0, *)
struct MKReverseGeocodingResponse {
    let results: [MKReverseGeocodingResult]
}

@available(iOS 18.0, *)
struct MKReverseGeocodingResult {
    let name: String?
    let formattedAddress: String
}

// MARK: - Protocol
protocol PlaceResolving {
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace?
}

// MARK: - Data Types
struct ResolvedPlace: Codable {
    let name: String
    let category: String?
    let address: String?
    let confidence: PlaceConfidence
    let coordinate: CLLocationCoordinate2D
    let resolutionMethod: String
    let isCloudResolved: Bool
    let resolvedAt: Date
    
    init(name: String, category: String?, address: String?, confidence: PlaceConfidence, 
         coordinate: CLLocationCoordinate2D, resolutionMethod: String, isCloudResolved: Bool) {
        self.name = name
        self.category = category
        self.address = address
        self.confidence = confidence
        self.coordinate = coordinate
        self.resolutionMethod = resolutionMethod
        self.isCloudResolved = isCloudResolved
        self.resolvedAt = Date()
    }
    
    // Custom coding for CLLocationCoordinate2D
    enum CodingKeys: String, CodingKey {
        case name, category, address, confidence, resolutionMethod, isCloudResolved, resolvedAt
        case latitude, longitude
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        category = try container.decodeIfPresent(String.self, forKey: .category)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        confidence = try container.decode(PlaceConfidence.self, forKey: .confidence)
        resolutionMethod = try container.decode(String.self, forKey: .resolutionMethod)
        isCloudResolved = try container.decode(Bool.self, forKey: .isCloudResolved)
        resolvedAt = try container.decode(Date.self, forKey: .resolvedAt)
        
        let latitude = try container.decode(Double.self, forKey: .latitude)
        let longitude = try container.decode(Double.self, forKey: .longitude)
        coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(address, forKey: .address)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(resolutionMethod, forKey: .resolutionMethod)
        try container.encode(isCloudResolved, forKey: .isCloudResolved)
        try container.encode(resolvedAt, forKey: .resolvedAt)
        try container.encode(coordinate.latitude, forKey: .latitude)
        try container.encode(coordinate.longitude, forKey: .longitude)
    }
}

// MARK: - MapKit Place Resolver
class MapKitPlaceResolver: PlaceResolving {
    private let searchRadius: CLLocationDistance = 100 // meters
    
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        let searchRequest = MKLocalPointsOfInterestRequest(center: coordinate, radius: searchRadius)
        searchRequest.pointOfInterestFilter = MKPointOfInterestFilter(including: [
            .restaurant, .cafe, .nightlife, .store, .theater, .museum,
            .hotel, .hospital, .school, .university, .publicTransport,
            .airport, .beach, .nationalPark, .postOffice, .library
        ])
        
        do {
            let search = MKLocalSearch(request: searchRequest)
            let response = try await search.start()
            
            // Find closest POI
            if let closestItem = response.mapItems.min(by: { item1, item2 in
                let dist1 = distance(from: coordinate, to: item1.placemark.coordinate)
                let dist2 = distance(from: coordinate, to: item2.placemark.coordinate)
                return dist1 < dist2
            }) {
                let itemCoordinate = closestItem.placemark.coordinate
                let distance = distance(from: coordinate, to: itemCoordinate)
                let confidence = calculateConfidence(distance: distance)
                
                let placeName = closestItem.name ?? "Unknown Place"
                let category = closestItem.pointOfInterestCategory?.rawValue
                
                // Get address string using modern API
                var address: String? = nil
                if #available(iOS 18.0, *) {
                    // Use new iOS 18 API
                    if let addressRepresentations = closestItem.addressRepresentations {
                        address = addressRepresentations.first?.formattedAddress
                    } else if let location = closestItem.location {
                        address = formatAddressFromLocation(location)
                    }
                } else {
                    // Fallback for older iOS versions
                    if let location = closestItem.placemark.location {
                        address = formatAddressFromLocation(location)
                    }
                }
                
                return ResolvedPlace(
                    name: placeName,
                    category: category,
                    address: address,
                    confidence: confidence,
                    coordinate: itemCoordinate,
                    resolutionMethod: "MapKit POI",
                    isCloudResolved: true
                )
            } else {
                // No POI found, fall back to address lookup
                print("No POI found near \(coordinate), falling back to address lookup")
                return nil
            }
        } catch {
            print("MapKit search error: \(error)")
        }
        
        return nil
    }
    
    private func distance(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> CLLocationDistance {
        let fromLocation = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let toLocation = CLLocation(latitude: to.latitude, longitude: to.longitude)
        return fromLocation.distance(from: toLocation)
    }
    
    private func calculateConfidence(distance: CLLocationDistance) -> PlaceConfidence {
        switch distance {
        case 0..<25: return .high
        case 25..<75: return .medium
        default: return .low
        }
    }
    
    private func formatAddressFromLocation(_ location: CLLocation) -> String? {
        // Simple coordinate-based fallback
        return String(format: "%.6f, %.6f", location.coordinate.latitude, location.coordinate.longitude)
    }
    
    private func formatAddress(from placemark: CLPlacemark) -> String? {
        let formatter = CNPostalAddressFormatter()
        if let postalAddress = placemark.postalAddress {
            return formatter.string(from: postalAddress)
        }
        
        // Fallback to manual formatting
        var components: [String] = []
        if let street = placemark.thoroughfare {
            if let number = placemark.subThoroughfare {
                components.append("\(number) \(street)")
            } else {
                components.append(street)
            }
        }
        if let city = placemark.locality { components.append(city) }
        if let state = placemark.administrativeArea { components.append(state) }
        if let postalCode = placemark.postalCode { components.append(postalCode) }
        
        return components.isEmpty ? nil : components.joined(separator: ", ")
    }
}

// MARK: - Modern MapKit Geocoder
class ModernGeocoder: PlaceResolving {
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        if #available(iOS 18.0, *) {
            // Use new MKReverseGeocodingRequest
            let request = MKReverseGeocodingRequest(coordinate: coordinate)
            do {
                let response = try await request.start()
                if let result = response.results.first {
                    let name = result.name ?? "Unknown Location"
                    let address = result.formattedAddress
                    
                    return ResolvedPlace(
                        name: name,
                        category: nil,
                        address: address,
                        confidence: .medium,
                        coordinate: coordinate,
                        resolutionMethod: "MapKit",
                        isCloudResolved: true
                    )
                }
            } catch {
                print("Reverse geocoding error: \(error)")
            }
        } else {
            // Fallback for older iOS versions - always use this for now
            return await geocodeAddress(for: coordinate)
        }
        
        return nil
    }
    
    private func geocodeAddress(for coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocationWithLogging(location)
            
            if let placemark = placemarks.first {
                // Build a meaningful name from available data
                var name: String
                
                if let areaOfInterest = placemark.areasOfInterest?.first {
                    // Best case: actual place name
                    name = areaOfInterest
                } else if let streetNumber = placemark.subThoroughfare,
                          let street = placemark.thoroughfare {
                    // Good case: street address
                    name = "\(streetNumber) \(street)"
                } else if let street = placemark.thoroughfare {
                    // OK case: just street name
                    name = street
                } else if let neighborhood = placemark.subLocality {
                    // Fallback: neighborhood
                    name = neighborhood
                } else if let city = placemark.locality {
                    // Last resort: city name
                    name = city
                } else {
                    name = "Location"
                }
                
                // Get full address
                let address = formatAddress(from: placemark)
                
                print("Geocoded location: \(name), Address: \(address ?? "No address")")
                
                return ResolvedPlace(
                    name: name,
                    category: nil,
                    address: address,
                    confidence: placemark.areasOfInterest != nil ? .high : .medium,
                    coordinate: coordinate,
                    resolutionMethod: "Address",
                    isCloudResolved: true
                )
            }
        } catch {
            print("Geocoding error: \(error)")
        }
        
        return nil
    }
    
    private func formatStreetAddress(_ placemark: CLPlacemark) -> String? {
        guard let street = placemark.thoroughfare else { return nil }
        if let number = placemark.subThoroughfare {
            return "\(number) \(street)"
        }
        return street
    }
    
    private func formatAddress(from placemark: CLPlacemark) -> String? {
        let formatter = CNPostalAddressFormatter()
        if let postalAddress = placemark.postalAddress {
            return formatter.string(from: postalAddress)
        }
        return nil
    }
}

// MARK: - Composite Resolver
class CompositePlaceResolver: PlaceResolving {
    private let resolvers: [PlaceResolving]
    private var useCloudServices: Bool
    
    init(resolvers: [PlaceResolving], useCloudServices: Bool) {
        self.resolvers = resolvers
        self.useCloudServices = useCloudServices
    }
    
    func setCloudServicesEnabled(_ enabled: Bool) {
        self.useCloudServices = enabled
    }
    
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        // If cloud services disabled, try offline methods first
        if !useCloudServices {
            // Try offline resolution (would need to implement offline database)
            if let offlineResult = await resolveOffline(coordinate: coordinate) {
                return offlineResult
            }
        }
        
        // Try each resolver
        for resolver in resolvers {
            do {
                if let place = try await resolver.resolvePlace(for: coordinate) {
                    return place
                }
            } catch {
                // Continue to next resolver if this one fails
                print("Resolver failed: \(error)")
            }
        }
        
        // Fallback to offline resolution
        let offlineResolver = OfflinePlaceResolver()
        if let offlinePlace = try? await offlineResolver.resolvePlace(for: coordinate) {
            return offlinePlace
        }
        
        // Ultimate fallback
        return ResolvedPlace(
            name: "Location",
            category: nil,
            address: String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude),
            confidence: .low,
            coordinate: coordinate,
            resolutionMethod: "Coordinates",
            isCloudResolved: false
        )
    }
    
    private func resolveOffline(coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        // TODO: Implement offline place database lookup
        // This would use a local database of known places
        return nil
    }
}