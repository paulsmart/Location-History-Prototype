//
//  ThirdPartyGeocoding.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import CoreLocation
import MapKit

// MARK: - Service Types
enum GeocodingService: String, CaseIterable {
    case apple = "Apple"
    case google = "Google"
    case foursquare = "Foursquare"
    case openStreetMap = "OSM"
    case here = "HERE"
    case mapbox = "Mapbox"
    
    var icon: String {
        switch self {
        case .apple: return "apple.logo"
        case .google: return "g.circle"
        case .foursquare: return "4.square"
        case .openStreetMap: return "map"
        case .here: return "h.circle"
        case .mapbox: return "m.circle"
        }
    }
    
    var color: String {
        switch self {
        case .apple: return "#007AFF"
        case .google: return "#4285F4"
        case .foursquare: return "#F94877"
        case .openStreetMap: return "#7EBC6F"
        case .here: return "#00AFAA"
        case .mapbox: return "#4264FB"
        }
    }
}

// MARK: - Unified Place Result
struct UnifiedPlace: Identifiable {
    let id = UUID()
    let name: String
    let address: String?
    let category: String?
    let coordinate: CLLocationCoordinate2D
    let distance: Double
    let confidence: PlaceConfidence
    let source: GeocodingService
    let placeId: String? // Service-specific ID
    let types: [String]? // Service-specific types/categories
    let rating: Double? // If available
    let priceLevel: String? // Google now returns string values like "PRICE_LEVEL_MODERATE"
    let phoneNumber: String? // If available
    let website: String? // If available
    let photos: [String]? // URLs if available
}

// MARK: - Grouped Place Result
struct GroupedPlace: Identifiable {
    let id = UUID()
    let primaryName: String
    let address: String?
    let category: String?
    let coordinate: CLLocationCoordinate2D
    let distance: Double
    let confidence: PlaceConfidence
    let sourcesFound: Set<GeocodingService> // Which services found this place
    let allNames: [String] // All name variations
    let placesBySource: [GeocodingService: UnifiedPlace] // Original places by source
}

// MARK: - API Keys Manager
class APIKeysManager {
    static let shared = APIKeysManager()
    
    // Store these in a secure way - not in code!
    // For production, use environment variables or keychain
    var googleAPIKey: String? {
        // Load from UserDefaults or Keychain
        let key = UserDefaults.standard.string(forKey: "googlePlacesAPIKey")
        if let key = key {
            print("Google API key retrieved: \(String(key.prefix(10)))...")
        } else {
            print("No Google API key found in UserDefaults")
        }
        return key
    }
    
    var foursquareAPIKey: String? {
        let key = UserDefaults.standard.string(forKey: "foursquareAPIKey")
        if let key = key {
            print("Foursquare API key retrieved: \(String(key.prefix(10)))...")
        } else {
            print("No Foursquare API key found in UserDefaults")
        }
        return key
    }
    
    var hereAPIKey: String? {
        let key = UserDefaults.standard.string(forKey: "hereAPIKey")
        if let key = key {
            print("HERE API key retrieved: \(String(key.prefix(10)))...")
        } else {
            print("No HERE API key found in UserDefaults")
        }
        return key
    }
    
    var mapboxAPIKey: String? {
        let key = UserDefaults.standard.string(forKey: "mapboxAPIKey")
        if let key = key {
            print("Mapbox API key retrieved: \(String(key.prefix(10)))...")
        } else {
            print("No Mapbox API key found in UserDefaults")
        }
        return key
    }
    
    func setAPIKey(_ key: String, for service: GeocodingService) {
        let userDefaults = UserDefaults.standard
        // Trim whitespace and newlines from the key
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        
        switch service {
        case .google:
            userDefaults.set(trimmedKey, forKey: "googlePlacesAPIKey")
            print("Set Google API key: \(String(trimmedKey.prefix(10)))... (length: \(trimmedKey.count))")
        case .foursquare:
            userDefaults.set(trimmedKey, forKey: "foursquareAPIKey")
            print("Set Foursquare API key: \(String(trimmedKey.prefix(10)))... (length: \(trimmedKey.count))")
        case .here:
            userDefaults.set(trimmedKey, forKey: "hereAPIKey")
            print("Set HERE API key: \(String(trimmedKey.prefix(10)))... (length: \(trimmedKey.count))")
        case .mapbox:
            userDefaults.set(trimmedKey, forKey: "mapboxAPIKey")
            print("Set Mapbox API key: \(String(trimmedKey.prefix(10)))... (length: \(trimmedKey.count))")
        case .apple, .openStreetMap:
            // These don't need API keys
            break
        }
        // Force immediate synchronization
        userDefaults.synchronize()
    }
}

// MARK: - Base Geocoding Protocol
protocol ThirdPartyGeocoder {
    var service: GeocodingService { get }
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace]
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace?
}

// MARK: - Google Places Implementation (New API)
/**
 * Modernized Google Places API implementation using Places API (New).
 * 
 * Key changes from legacy API:
 * - Uses POST requests instead of GET
 * - Requires field masking for cost optimization
 * - New endpoint: https://places.googleapis.com/v1/places:searchNearby
 * - Improved response structure with consistent place data
 * - Better performance and more reliable service
 */
class GooglePlacesGeocoder: ThirdPartyGeocoder {
    let service = GeocodingService.google
    private let baseURL = "https://places.googleapis.com/v1"
    
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        guard let apiKey = APIKeysManager.shared.googleAPIKey else {
            print("Google: No API key available")
            throw GeocodingError.missingAPIKey(service: service)
        }
        
        print("Google: Starting nearby search with key: \(String(apiKey.prefix(10)))...")
        let url = URL(string: "\(baseURL)/places:searchNearby")!
        
        // Prepare the request body for the new API
        let requestBody: [String: Any] = [
            "locationRestriction": [
                "circle": [
                    "center": [
                        "latitude": coordinate.latitude,
                        "longitude": coordinate.longitude
                    ],
                    "radius": radius
                ]
            ],
            "maxResultCount": 20,
            "rankPreference": "DISTANCE"
        ]
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        // Field masking is required - specify only the fields you need
        request.setValue("places.id,places.displayName,places.formattedAddress,places.location,places.types,places.rating,places.priceLevel,places.nationalPhoneNumber,places.websiteUri,places.photos", forHTTPHeaderField: "X-Goog-FieldMask")
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
        } catch {
            throw GeocodingError.networkError(error)
        }
        
        let (data, httpResponse) = try await URLSession.shared.data(for: request)
        
        print("Google Places API (New) URL: \(url)")
        if let httpResp = httpResponse as? HTTPURLResponse {
            print("Google response status: \(httpResp.statusCode)")
            if httpResp.statusCode != 200 {
                print("Google error response: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
                throw GeocodingError.invalidResponse
            }
        }
        
        let response = try JSONDecoder().decode(GooglePlacesNewResponse.self, from: data)
        print("Google found \(response.places?.count ?? 0) places")
        
        let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        return response.places?.map { place in
            let placeLocation = CLLocation(
                latitude: place.location.latitude,
                longitude: place.location.longitude
            )
            let distance = currentLocation.distance(from: placeLocation)
            
            return UnifiedPlace(
                name: place.displayName?.text ?? "Unknown Place",
                address: place.formattedAddress,
                category: place.types?.first,
                coordinate: CLLocationCoordinate2D(
                    latitude: place.location.latitude,
                    longitude: place.location.longitude
                ),
                distance: distance,
                confidence: self.calculateConfidence(distance: distance),
                source: service,
                placeId: place.id,
                types: place.types,
                rating: place.rating,
                priceLevel: parsePriceLevel(place.priceLevel),
                phoneNumber: place.nationalPhoneNumber,
                website: place.websiteUri,
                photos: place.photos?.map { photo in
                    // New photo reference format
                    "\(baseURL)/\(photo.name)/media?maxWidthPx=400&key=\(apiKey)"
                }
            )
        } ?? []
    }
    
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        // For reverse geocoding, use a very small radius nearby search as the new API
        // doesn't have a dedicated reverse geocoding endpoint
        let places = try await searchNearby(coordinate: coordinate, radius: 50)
        return places.first
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50: return .high
        case 50..<200: return .medium
        default: return .low
        }
    }
    
    private func parsePriceLevel(_ priceLevel: String?) -> String? {
        // Convert Google's new price level format to a simple string representation
        guard let priceLevel = priceLevel else { return nil }
        
        switch priceLevel {
        case "PRICE_LEVEL_FREE": return "Free"
        case "PRICE_LEVEL_INEXPENSIVE": return "$"
        case "PRICE_LEVEL_MODERATE": return "$$"
        case "PRICE_LEVEL_EXPENSIVE": return "$$$"
        case "PRICE_LEVEL_VERY_EXPENSIVE": return "$$$$"
        default: return priceLevel // Return as-is if unknown format
        }
    }
}

// MARK: - Apple Maps Implementation
class AppleMapsGeocoder: ThirdPartyGeocoder {
    let service = GeocodingService.apple
    
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        // Use MKLocalPointsOfInterestRequest for POI search
        let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: radius)
        
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            return response.mapItems.compactMap { mapItem -> UnifiedPlace? in
                guard let location = mapItem.placemark.location else { return nil }
                
                let distance = currentLocation.distance(from: location)
                
                // Extract category from pointOfInterestCategory
                let category = mapItem.pointOfInterestCategory?.rawValue
                    .replacingOccurrences(of: "MKPOICategory", with: "")
                    .replacingOccurrences(of: "_", with: " ")
                    .capitalized
                
                return UnifiedPlace(
                    name: mapItem.name ?? "Unknown Place",
                    address: formatAddress(from: mapItem.placemark),
                    category: category,
                    coordinate: location.coordinate,
                    distance: distance,
                    confidence: calculateConfidence(distance: distance),
                    source: service,
                    placeId: mapItem.placemark.region?.identifier,
                    types: category.map { [$0] },
                    rating: nil,
                    priceLevel: nil,
                    phoneNumber: mapItem.phoneNumber,
                    website: mapItem.url?.absoluteString,
                    photos: nil
                )
            }
        } catch {
            // Fallback to natural language search if POI search fails
            return try await searchWithNaturalLanguage(coordinate: coordinate, radius: radius)
        }
    }
    
    private func searchWithNaturalLanguage(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "businesses"
        request.region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(
                latitudeDelta: radius * 2 / 111000, // Convert meters to degrees (rough approximation)
                longitudeDelta: radius * 2 / 111000
            )
        )
        
        let search = MKLocalSearch(request: request)
        let response = try await search.start()
        
        let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        return response.mapItems.compactMap { mapItem -> UnifiedPlace? in
            guard let location = mapItem.placemark.location else { return nil }
            
            let distance = currentLocation.distance(from: location)
            
            let category = mapItem.pointOfInterestCategory?.rawValue
                .replacingOccurrences(of: "MKPOICategory", with: "")
                .replacingOccurrences(of: "_", with: " ")
                .capitalized
            
            return UnifiedPlace(
                name: mapItem.name ?? "Unknown Place",
                address: formatAddress(from: mapItem.placemark),
                category: category,
                coordinate: location.coordinate,
                distance: distance,
                confidence: calculateConfidence(distance: distance),
                source: service,
                placeId: mapItem.placemark.region?.identifier,
                types: category.map { [$0] },
                rating: nil,
                priceLevel: nil,
                phoneNumber: mapItem.phoneNumber,
                website: mapItem.url?.absoluteString,
                photos: nil
            )
        }
    }
    
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            guard let placemark = placemarks.first else { return nil }
            
            return UnifiedPlace(
                name: placemark.name ?? formatAddress(from: placemark) ?? "Unknown Location",
                address: formatAddress(from: placemark),
                category: nil,
                coordinate: coordinate,
                distance: 0,
                confidence: .high,
                source: service,
                placeId: nil,
                types: nil,
                rating: nil,
                priceLevel: nil,
                phoneNumber: nil,
                website: nil,
                photos: nil
            )
        } catch {
            throw GeocodingError.invalidResponse
        }
    }
    
    private func formatAddress(from placemark: CLPlacemark) -> String? {
        var components: [String] = []
        
        if let subThoroughfare = placemark.subThoroughfare {
            components.append(subThoroughfare)
        }
        if let thoroughfare = placemark.thoroughfare {
            components.append(thoroughfare)
        }
        if let locality = placemark.locality {
            components.append(locality)
        }
        if let administrativeArea = placemark.administrativeArea {
            components.append(administrativeArea)
        }
        if let postalCode = placemark.postalCode {
            components.append(postalCode)
        }
        
        return components.isEmpty ? nil : components.joined(separator: ", ")
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50: return .high
        case 50..<200: return .medium
        default: return .low
        }
    }
}

// MARK: - Foursquare Implementation (Places API)
/**
 * Foursquare Places API implementation (2025 version).
 * 
 * Key points:
 * - New endpoint: https://places-api.foursquare.com/places/search
 * - Authorization: Bearer <Service Key>
 * - Required header: X-Places-Api-Version: 2025-06-17
 * - Uses 'll' and 'radius' parameters for location-based search
 * - Service Keys are obtained from the Developer Console
 */
class FoursquareGeocoder: ThirdPartyGeocoder {
    let service = GeocodingService.foursquare
    private let baseURL = "https://places-api.foursquare.com/places"
    
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        guard let apiKey = APIKeysManager.shared.foursquareAPIKey else {
            throw GeocodingError.missingAPIKey(service: service)
        }
        
        let url = URL(string: "\(baseURL)/search")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "ll", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            URLQueryItem(name: "radius", value: "\(Int(radius))"),
            URLQueryItem(name: "limit", value: "20")
        ]
        
        var request = URLRequest(url: components.url!)
        // Foursquare Places API uses Bearer token with Service Key
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("2025-06-17", forHTTPHeaderField: "X-Places-Api-Version")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        print("Foursquare Places API URL: \(components.url!)")
        if let httpResponse = response as? HTTPURLResponse {
            print("Foursquare response status: \(httpResponse.statusCode)")
            if httpResponse.statusCode != 200 {
                print("Foursquare error response: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
                // Don't return empty array, throw error to help with debugging
                throw GeocodingError.invalidResponse
            }
        }
        
        do {
            // Parse nearby response
            let decodedResponse = try JSONDecoder().decode(FoursquareV3Response.self, from: data)
            let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            print("Foursquare found \(decodedResponse.results.count) places")
            
            // Map places from the nearby response
            return decodedResponse.results.compactMap { place in
                // Handle both geocodes format and direct lat/lon
                let latitude: Double
                let longitude: Double
                
                if let geocodes = place.geocodes {
                    latitude = geocodes.main.latitude
                    longitude = geocodes.main.longitude
                } else if let lat = place.latitude, let lon = place.longitude {
                    latitude = lat
                    longitude = lon
                } else {
                    // Skip if no location data
                    return nil
                }
                
                let placeLocation = CLLocation(
                    latitude: latitude,
                    longitude: longitude
                )
                let distance = currentLocation.distance(from: placeLocation)
                
                return UnifiedPlace(
                    name: place.name,
                    address: place.location?.formattedAddress,
                    category: place.categories.first?.name,
                    coordinate: CLLocationCoordinate2D(
                        latitude: latitude,
                        longitude: longitude
                    ),
                    distance: distance,
                    confidence: self.calculateConfidence(distance: distance),
                    source: service,
                    placeId: place.fsqId,
                    types: place.categories.map { $0.name },
                    rating: place.rating,
                    priceLevel: place.price.map { String(repeating: "$", count: min($0, 4)) },
                    phoneNumber: place.tel,
                    website: place.website,
                    photos: nil // Photos require separate API call in v3
                )
            }
        } catch {
            print("Foursquare Places API decoding error: \(error)")
            print("Response data: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
            throw GeocodingError.networkError(error)
        }
    }
    
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        // Use nearby search for reverse geocoding
        let places = try await searchNearby(coordinate: coordinate, radius: 50)
        return places.first
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50: return .high
        case 50..<200: return .medium
        default: return .low
        }
    }
}

// MARK: - OpenStreetMap Implementation
class OpenStreetMapGeocoder: ThirdPartyGeocoder {
    let service = GeocodingService.openStreetMap
    private let baseURL = "https://nominatim.openstreetmap.org"
    
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        // Use Overpass API for better POI search
        let overpassURL = "https://overpass-api.de/api/interpreter"
        let radiusMeters = Int(radius)
        
        // Query for various amenities near the coordinate
        let query = """
        [out:json][timeout:25];
        (
          node["amenity"](around:\(radiusMeters),\(coordinate.latitude),\(coordinate.longitude));
          node["shop"](around:\(radiusMeters),\(coordinate.latitude),\(coordinate.longitude));
          node["tourism"](around:\(radiusMeters),\(coordinate.latitude),\(coordinate.longitude));
        );
        out body;
        """
        
        var request = URLRequest(url: URL(string: overpassURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "data=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")".data(using: .utf8)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                print("OSM Overpass response status: \(httpResponse.statusCode)")
            }
            
            let overpassResponse = try JSONDecoder().decode(OverpassResponse.self, from: data)
            print("OSM Overpass found \(overpassResponse.elements.count) places")
            
            let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            return overpassResponse.elements.compactMap { element in
                guard let name = element.tags?.name else { return nil }
                
                let placeLocation = CLLocation(latitude: element.lat, longitude: element.lon)
                let distance = currentLocation.distance(from: placeLocation)
                
                let category = element.tags?.amenity ?? element.tags?.shop ?? element.tags?.tourism ?? "Place"
                
                return UnifiedPlace(
                    name: name,
                    address: formatOSMAddress(element.tags),
                    category: category,
                    coordinate: CLLocationCoordinate2D(latitude: element.lat, longitude: element.lon),
                    distance: distance,
                    confidence: self.calculateConfidence(distance: distance),
                    source: service,
                    placeId: "\(element.id)",
                    types: [category],
                    rating: nil,
                    priceLevel: nil,
                    phoneNumber: element.tags?.phone,
                    website: element.tags?.website,
                    photos: nil
                )
            }
        } catch {
            print("OSM Overpass error: \(error)")
            // Fallback to Nominatim search
            return try await searchNearbyNominatim(coordinate: coordinate, radius: radius)
        }
    }
    
    private func formatOSMAddress(_ tags: OSMTags?) -> String? {
        guard let tags = tags else { return nil }
        var parts: [String] = []
        if let houseNumber = tags.addrHousenumber { parts.append(houseNumber) }
        if let street = tags.addrStreet { parts.append(street) }
        if let city = tags.addrCity { parts.append(city) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
    
    private func searchNearbyNominatim(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        // Original Nominatim search as fallback
        let url = URL(string: "\(baseURL)/search")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        
        // Calculate bounding box
        let latDelta = radius / 111000.0 // rough conversion
        let lonDelta = radius / (111000.0 * cos(coordinate.latitude * .pi / 180))
        
        components.queryItems = [
            URLQueryItem(name: "q", value: "*"), // Search for everything
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "limit", value: "20"),
            URLQueryItem(name: "bounded", value: "1"),
            URLQueryItem(name: "viewbox", value: "\(coordinate.longitude - lonDelta),\(coordinate.latitude + latDelta),\(coordinate.longitude + lonDelta),\(coordinate.latitude - latDelta)"),
            URLQueryItem(name: "extratags", value: "1"),
            URLQueryItem(name: "addressdetails", value: "1")
        ]
        
        var request = URLRequest(url: components.url!)
        request.setValue("Location History iOS App", forHTTPHeaderField: "User-Agent")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        print("OSM URL: \(components.url!)")
        if let httpResponse = response as? HTTPURLResponse {
            print("OSM response status: \(httpResponse.statusCode)")
        }
        
        let places = try JSONDecoder().decode([OSMSearchResult].self, from: data)
        print("OSM found \(places.count) places")
        
        let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        return places.compactMap { place in
            guard let lat = Double(place.lat),
                  let lon = Double(place.lon) else { return nil }
            
            let placeLocation = CLLocation(latitude: lat, longitude: lon)
            let distance = currentLocation.distance(from: placeLocation)
            
            return UnifiedPlace(
                name: place.displayName.components(separatedBy: ", ").first ?? place.displayName,
                address: place.displayName,
                category: place.type ?? place.osmClass,
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                distance: distance,
                confidence: self.calculateConfidence(distance: distance),
                source: service,
                placeId: place.osmId,
                types: [place.type, place.osmClass].compactMap { $0 },
                rating: nil,
                priceLevel: nil,
                phoneNumber: place.extratags?.phone,
                website: place.extratags?.website,
                photos: nil
            )
        }
    }
    
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        return try await reverseGeocodeWithDetails(coordinate: coordinate)
    }
    
    private func reverseGeocodeWithDetails(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        let url = URL(string: "\(baseURL)/reverse")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "lat", value: "\(coordinate.latitude)"),
            URLQueryItem(name: "lon", value: "\(coordinate.longitude)"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "addressdetails", value: "1"),
            URLQueryItem(name: "extratags", value: "1")
        ]
        
        var request = URLRequest(url: components.url!)
        request.setValue("Location History iOS App", forHTTPHeaderField: "User-Agent")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(OSMPlace.self, from: data)
        
        return UnifiedPlace(
            name: response.displayName,
            address: response.displayName,
            category: response.type,
            coordinate: coordinate,
            distance: 0,
            confidence: .medium,
            source: service,
            placeId: response.osmId,
            types: [response.type].compactMap { $0 },
            rating: nil,
            priceLevel: nil,
            phoneNumber: response.extratags?.phone,
            website: response.extratags?.website,
            photos: nil
        )
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50: return .high
        case 50..<200: return .medium
        default: return .low
        }
    }
}

// MARK: - HERE Maps Implementation
class HEREGeocoder: ThirdPartyGeocoder {
    let service = GeocodingService.here
    private let baseURL = "https://discover.search.hereapi.com/v1"
    
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        guard let apiKey = APIKeysManager.shared.hereAPIKey else {
            throw GeocodingError.missingAPIKey(service: service)
        }
        
        // Use browse endpoint which doesn't require a search query
        let url = URL(string: "\(baseURL)/browse")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "at", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            URLQueryItem(name: "circle", value: "\(coordinate.latitude),\(coordinate.longitude);r=\(Int(radius))"),
            URLQueryItem(name: "limit", value: "20"),
            URLQueryItem(name: "apiKey", value: apiKey)
        ]
        
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        
        // Debug print
        if let httpResponse = response as? HTTPURLResponse {
            print("HERE response status: \(httpResponse.statusCode)")
            if httpResponse.statusCode != 200 {
                print("HERE error response: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
                return []
            }
        }
        
        // Try to decode the response
        do {
            let decodedResponse = try JSONDecoder().decode(HEREDiscoverResponse.self, from: data)
            let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            let places = decodedResponse.items.map { item in
                let itemCoordinate = CLLocationCoordinate2D(
                    latitude: item.position.lat,
                    longitude: item.position.lng
                )
                let itemLocation = CLLocation(latitude: item.position.lat, longitude: item.position.lng)
                let distance = currentLocation.distance(from: itemLocation)
                
                let place = UnifiedPlace(
                    name: item.title,
                    address: item.address?.label,
                    category: item.categories?.first?.name,
                    coordinate: itemCoordinate,
                    distance: distance,
                    confidence: self.calculateConfidence(distance: distance),
                    source: service,
                    placeId: item.id,
                    types: item.categories?.map { $0.name },
                    rating: nil,
                    priceLevel: nil,
                    phoneNumber: item.contacts?.first?.phone?.first?.value,
                    website: item.contacts?.first?.www?.first?.value,
                    photos: nil
                )
                
                print("HERE place created: \(place.name) at \(place.coordinate.latitude),\(place.coordinate.longitude) - distance: \(place.distance)m")
                return place
            }
            
            print("HERE: Successfully fetched \(places.count) places")
            return places
        } catch {
            print("HERE decoding error: \(error)")
            print("Response data: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
            return []
        }
    }
    
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        guard let apiKey = APIKeysManager.shared.hereAPIKey else {
            throw GeocodingError.missingAPIKey(service: service)
        }
        
        let url = URL(string: "https://revgeocode.search.hereapi.com/v1/revgeocode")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "at", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            URLQueryItem(name: "apiKey", value: apiKey)
        ]
        
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        let response = try JSONDecoder().decode(HERERevGeocodeResponse.self, from: data)
        
        guard let item = response.items.first else { return nil }
        
        return UnifiedPlace(
            name: item.title,
            address: item.address?.label,
            category: nil,
            coordinate: coordinate,
            distance: 0,
            confidence: .high,
            source: service,
            placeId: item.id,
            types: nil,
            rating: nil,
            priceLevel: nil,
            phoneNumber: nil,
            website: nil,
            photos: nil
        )
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50: return .high
        case 50..<200: return .medium
        default: return .low
        }
    }
}

// MARK: - Mapbox Implementation
class MapboxGeocoder: ThirdPartyGeocoder {
    let service = GeocodingService.mapbox
    private let geocodingURL = "https://api.mapbox.com/geocoding/v5/mapbox.places"
    private let searchURL = "https://api.mapbox.com/search/searchbox/v1"
    
    func searchNearby(coordinate: CLLocationCoordinate2D, radius: Double) async throws -> [UnifiedPlace] {
        guard let apiKey = APIKeysManager.shared.mapboxAPIKey else {
            throw GeocodingError.missingAPIKey(service: service)
        }
        
        // Mapbox doesn't have a direct "find all POIs nearby" endpoint
        // We'll use the Geocoding API with POI type to find nearby places
        // This is a workaround since Search API requires specific queries
        let url = URL(string: "\(geocodingURL)/\(coordinate.longitude),\(coordinate.latitude).json")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "access_token", value: apiKey),
            URLQueryItem(name: "types", value: "poi"),
            URLQueryItem(name: "limit", value: "10")
        ]
        
        do {
            let (data, response) = try await URLSession.shared.data(from: components.url!)
            
            if let httpResponse = response as? HTTPURLResponse {
                if httpResponse.statusCode != 200 {
                    print("Mapbox geocoding response: \(httpResponse.statusCode)")
                    // Note: Mapbox Geocoding API doesn't really support POI discovery
                    // It's designed for address lookup, not finding nearby places
                    print("Mapbox: Geocoding API doesn't support POI discovery. Search API subscription required.")
                    return []
                }
            }
            
            // Parse geocoding response - this will mostly return addresses, not POIs
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let features = json["features"] as? [[String: Any]] {
                
                var places: [UnifiedPlace] = []
                let currentLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                
                for feature in features {
                    if let placeName = feature["place_name"] as? String,
                       let text = feature["text"] as? String,
                       let center = feature["center"] as? [Double],
                       center.count >= 2,
                       let placeTypes = feature["place_type"] as? [String],
                       placeTypes.contains("poi") {
                        
                        let placeLocation = CLLocation(latitude: center[1], longitude: center[0])
                        let distance = currentLocation.distance(from: placeLocation)
                        
                        // Only include if within radius
                        if distance <= radius {
                            let properties = feature["properties"] as? [String: Any] ?? [:]
                            
                            let place = UnifiedPlace(
                                name: text,
                                address: placeName,
                                category: properties["category"] as? String,
                                coordinate: CLLocationCoordinate2D(latitude: center[1], longitude: center[0]),
                                distance: distance,
                                confidence: calculateConfidence(distance: distance),
                                source: service,
                                placeId: feature["id"] as? String,
                                types: placeTypes,
                                rating: nil,
                                priceLevel: nil,
                                phoneNumber: nil,
                                website: nil,
                                photos: nil
                            )
                            places.append(place)
                        }
                    }
                }
                
                if !places.isEmpty {
                    print("Mapbox: Found \(places.count) POIs via Geocoding API")
                    return places.sorted { $0.distance < $1.distance }
                }
            }
        } catch {
            print("Mapbox error: \(error)")
        }
        
        // Mapbox Geocoding API doesn't really support POI discovery
        // For proper POI search, you need Mapbox Search API which is a paid add-on
        print("Mapbox: No POIs found. Note: Mapbox Search API subscription required for POI discovery.")
        return []
    }
    
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async throws -> UnifiedPlace? {
        guard let apiKey = APIKeysManager.shared.mapboxAPIKey else {
            throw GeocodingError.missingAPIKey(service: service)
        }
        
        let url = URL(string: "\(geocodingURL)/\(coordinate.longitude),\(coordinate.latitude).json")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "access_token", value: apiKey),
            URLQueryItem(name: "types", value: "poi,address"),
            URLQueryItem(name: "limit", value: "1")
        ]
        
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        let response = try JSONDecoder().decode(MapboxGeocodeResponse.self, from: data)
        
        guard let feature = response.features.first else { return nil }
        
        return UnifiedPlace(
            name: feature.text,
            address: feature.placeName,
            category: feature.properties?.category,
            coordinate: coordinate,
            distance: 0,
            confidence: .high,
            source: service,
            placeId: feature.id,
            types: feature.placeType,
            rating: nil,
            priceLevel: nil,
            phoneNumber: nil,
            website: nil,
            photos: nil
        )
    }
    
    private func calculateConfidence(distance: Double) -> PlaceConfidence {
        switch distance {
        case 0..<50: return .high
        case 50..<200: return .medium
        default: return .low
        }
    }
}

// MARK: - Multi-Service Aggregator
class MultiServiceGeocoder {
    private let services: [ThirdPartyGeocoder]
    
    init() {
        var availableServices: [ThirdPartyGeocoder] = []
        
        // Always include Apple Maps (no API key needed)
        availableServices.append(AppleMapsGeocoder())
        
        // Always include OSM (no API key needed)
        availableServices.append(OpenStreetMapGeocoder())
        
        // Add other services if API keys are available
        if APIKeysManager.shared.googleAPIKey != nil {
            availableServices.append(GooglePlacesGeocoder())
        }
        
        if APIKeysManager.shared.foursquareAPIKey != nil {
            availableServices.append(FoursquareGeocoder())
        }
        
        if APIKeysManager.shared.hereAPIKey != nil {
            availableServices.append(HEREGeocoder())
        }
        
        if APIKeysManager.shared.mapboxAPIKey != nil {
            availableServices.append(MapboxGeocoder())
        }
        
        self.services = availableServices
        
        // Debug logging to see which services are active
        print("=== MultiServiceGeocoder Initialization ===")
        print("Total services: \(availableServices.count)")
        print("Active services: \(availableServices.map { $0.service.rawValue }.joined(separator: ", "))")
        print("Google API key present: \(APIKeysManager.shared.googleAPIKey != nil)")
        print("Foursquare API key present: \(APIKeysManager.shared.foursquareAPIKey != nil)")
        print("HERE API key present: \(APIKeysManager.shared.hereAPIKey != nil)")
        print("Mapbox API key present: \(APIKeysManager.shared.mapboxAPIKey != nil)")
        print("===========================================")
    }
    
    func searchNearbyAll(coordinate: CLLocationCoordinate2D, radius: Double) async -> [UnifiedPlace] {
        await withTaskGroup(of: [UnifiedPlace].self) { group in
            for service in services {
                group.addTask {
                    do {
                        let results = try await service.searchNearby(coordinate: coordinate, radius: radius)
                        if !results.isEmpty {
                            print("\(service.service.rawValue): Successfully fetched \(results.count) places")
                        } else {
                            print("\(service.service.rawValue): No places found (but no error)")
                        }
                        return results
                    } catch {
                        print("ERROR - \(service.service.rawValue) failed: \(error)")
                        if let geoError = error as? GeocodingError {
                            print("  Details: \(geoError)")
                        }
                        return []
                    }
                }
            }
            
            var allPlaces: [UnifiedPlace] = []
            for await places in group {
                allPlaces.append(contentsOf: places)
            }
            
            // Sort by distance and deduplicate similar places
            return deduplicateAndSort(places: allPlaces)
        }
    }
    
    func searchNearbyGrouped(coordinate: CLLocationCoordinate2D, radius: Double) async -> [GroupedPlace] {
        // Get all places WITHOUT deduplication for grouping
        let allPlaces = await withTaskGroup(of: [UnifiedPlace].self) { group in
            for service in services {
                group.addTask {
                    do {
                        let results = try await service.searchNearby(coordinate: coordinate, radius: radius)
                        if !results.isEmpty {
                            print("\(service.service.rawValue): Successfully fetched \(results.count) places")
                        } else {
                            print("\(service.service.rawValue): No places found (but no error)")
                        }
                        return results
                    } catch {
                        print("ERROR - \(service.service.rawValue) failed: \(error)")
                        if let geoError = error as? GeocodingError {
                            print("  Details: \(geoError)")
                        }
                        return []
                    }
                }
            }
            
            var places: [UnifiedPlace] = []
            for await servicePlaces in group {
                places.append(contentsOf: servicePlaces)
            }
            
            return places
        }
        
        let grouped = groupPlacesByLocation(places: allPlaces)
        print("MultiServiceGeocoder: Found \(allPlaces.count) total places, grouped into \(grouped.count) locations")
        
        // Debug: Check which services are represented in grouped results
        var sourcesInGroups: Set<GeocodingService> = []
        for group in grouped {
            sourcesInGroups.formUnion(group.sourcesFound)
        }
        print("Services represented in grouped results: \(sourcesInGroups)")
        
        return grouped
    }
    
    private func groupPlacesByLocation(places: [UnifiedPlace]) -> [GroupedPlace] {
        var groups: [GroupedPlace] = []
        let groupingRadius: Double = 25 // meters - group places within this radius
        
        // Debug: Count places by source
        var placesBySource: [GeocodingService: Int] = [:]
        for place in places {
            placesBySource[place.source, default: 0] += 1
        }
        print("Places by source before grouping: \(placesBySource)")
        
        for place in places {
            var foundGroup = false
            
            for i in 0..<groups.count {
                let group = groups[i]
                let groupLocation = CLLocation(
                    latitude: group.coordinate.latitude,
                    longitude: group.coordinate.longitude
                )
                let placeLocation = CLLocation(
                    latitude: place.coordinate.latitude,
                    longitude: place.coordinate.longitude
                )
                
                let distance = groupLocation.distance(from: placeLocation)
                
                // Group if very close or same name
                if distance < groupingRadius || 
                   group.primaryName.lowercased() == place.name.lowercased() ||
                   group.allNames.contains(where: { $0.lowercased() == place.name.lowercased() }) {
                    // Update existing group
                    var updatedSourcesFound = group.sourcesFound
                    updatedSourcesFound.insert(place.source)
                    
                    // Debug HERE specifically
                    if place.source == .here {
                        print("HERE: Adding to existing group '\(group.primaryName)' - distance: \(distance)m")
                        print("HERE: Updated sources for '\(group.primaryName)': \(updatedSourcesFound)")
                    }
                    
                    var updatedPlacesBySource = group.placesBySource
                    updatedPlacesBySource[place.source] = place
                    
                    var updatedAllNames = group.allNames
                    if !updatedAllNames.contains(place.name) {
                        updatedAllNames.append(place.name)
                    }
                    
                    groups[i] = GroupedPlace(
                        primaryName: group.primaryName,
                        address: group.address ?? place.address,
                        category: group.category ?? place.category,
                        coordinate: group.coordinate,
                        distance: min(group.distance, place.distance),
                        confidence: group.confidence,
                        sourcesFound: updatedSourcesFound,
                        allNames: updatedAllNames,
                        placesBySource: updatedPlacesBySource
                    )
                    
                    foundGroup = true
                    break
                }
            }
            
            if !foundGroup {
                // Create new group
                
                // Debug HERE specifically
                if place.source == .here {
                    print("HERE: Creating new group for '\(place.name)' at distance \(place.distance)m")
                }
                
                let newGroup = GroupedPlace(
                    primaryName: place.name,
                    address: place.address,
                    category: place.category,
                    coordinate: place.coordinate,
                    distance: place.distance,
                    confidence: place.confidence,
                    sourcesFound: [place.source],
                    allNames: [place.name],
                    placesBySource: [place.source: place]
                )
                groups.append(newGroup)
            }
        }
        
        // Sort by distance
        return groups.sorted { $0.distance < $1.distance }
    }
    
    private func deduplicateAndSort(places: [UnifiedPlace]) -> [UnifiedPlace] {
        // Group places that are very close together (likely the same place)
        var uniquePlaces: [UnifiedPlace] = []
        let threshold: Double = 5 // meters - very tight threshold
        
        for place in places.sorted(by: { $0.distance < $1.distance }) {
            let isDuplicate = uniquePlaces.contains { existing in
                let existingLocation = CLLocation(
                    latitude: existing.coordinate.latitude,
                    longitude: existing.coordinate.longitude
                )
                let placeLocation = CLLocation(
                    latitude: place.coordinate.latitude,
                    longitude: place.coordinate.longitude
                )
                let distance = existingLocation.distance(from: placeLocation)
                
                // More sophisticated deduplication
                if distance < threshold {
                    // Very close - check name similarity
                    let name1 = existing.name.lowercased()
                    let name2 = place.name.lowercased()
                    return name1 == name2 || name1.contains(name2) || name2.contains(name1)
                } else if distance < 20 {
                    // Nearby - only dedupe if exact name match
                    return existing.name.lowercased() == place.name.lowercased()
                }
                return false
            }
            
            if !isDuplicate {
                uniquePlaces.append(place)
            }
        }
        
        return uniquePlaces
    }
}

// MARK: - Supporting Types
enum GeocodingError: LocalizedError {
    case missingAPIKey(service: GeocodingService)
    case invalidResponse
    case networkError(Error)
    
    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let service):
            return "Missing API key for \(service.rawValue)"
        case .invalidResponse:
            return "Invalid response from geocoding service"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Response Models

// MARK: - Google Places API (New) Response Models
struct GooglePlacesNewResponse: Codable {
    let places: [GooglePlaceNew]?
}

struct GooglePlaceNew: Codable {
    let id: String
    let displayName: GoogleDisplayName?
    let formattedAddress: String?
    let location: GoogleLocationNew
    let types: [String]?
    let rating: Double?
    let priceLevel: String? // Changed from Int? to String? - Google now returns "PRICE_LEVEL_MODERATE" etc
    let nationalPhoneNumber: String?
    let websiteUri: String?
    let photos: [GooglePhotoNew]?
}

struct GoogleDisplayName: Codable {
    let text: String
    let languageCode: String?
}

struct GoogleLocationNew: Codable {
    let latitude: Double
    let longitude: Double
}

struct GooglePhotoNew: Codable {
    let name: String
    let widthPx: Int?
    let heightPx: Int?
}

// MARK: - Foursquare v3 Response Models
struct FoursquareV3Response: Codable {
    let results: [FoursquareV3Place]
}

struct FoursquareV3Place: Codable {
    let fsqId: String
    let name: String
    let geocodes: FoursquareGeocodes? // Now optional - API sometimes returns direct lat/lon
    let latitude: Double? // Direct latitude when geocodes is missing
    let longitude: Double? // Direct longitude when geocodes is missing
    let location: FoursquareV3Location?
    let categories: [FoursquareV3Category]
    let rating: Double?
    let price: Int?
    let tel: String?
    let website: String?
    
    enum CodingKeys: String, CodingKey {
        case fsqId = "fsq_place_id"  // Changed from fsq_id to fsq_place_id
        case name, geocodes, latitude, longitude, location, categories, rating, price, tel, website
    }
}

struct FoursquareV3Location: Codable {
    let formattedAddress: String?
    
    enum CodingKeys: String, CodingKey {
        case formattedAddress = "formatted_address"
    }
}

struct FoursquareV3Category: Codable {
    let fsqCategoryId: String  // Changed from id: Int to fsqCategoryId: String
    let name: String
    
    enum CodingKeys: String, CodingKey {
        case fsqCategoryId = "fsq_category_id"
        case name
    }
}

// MARK: - Legacy Response Models (kept for compatibility)
struct GooglePlacesResponse: Codable {
    let results: [GooglePlace]
}

struct GooglePlace: Codable {
    let name: String
    let vicinity: String?
    let geometry: GoogleGeometry
    let placeId: String
    let types: [String]?
    let rating: Double?
    let priceLevel: String? // Changed from Int? to String? for consistency
    let photos: [GooglePhoto]?
    
    enum CodingKeys: String, CodingKey {
        case name, vicinity, geometry, types, rating, photos
        case placeId = "place_id"
        case priceLevel = "price_level"
    }
}

struct GoogleGeometry: Codable {
    let location: GoogleLocation
}

struct GoogleLocation: Codable {
    let lat: Double
    let lng: Double
}

struct GooglePhoto: Codable {
    let photoReference: String
    
    enum CodingKeys: String, CodingKey {
        case photoReference = "photo_reference"
    }
}

struct GoogleGeocodeResponse: Codable {
    let results: [GoogleGeocodeResult]
}

struct GoogleGeocodeResult: Codable {
    let formattedAddress: String
    let placeId: String
    let types: [String]
    
    enum CodingKeys: String, CodingKey {
        case formattedAddress = "formatted_address"
        case placeId = "place_id"
        case types
    }
}

struct OSMPlace: Codable {
    let displayName: String
    let type: String?
    let osmId: String?
    let address: OSMAddress?
    let extratags: OSMExtraTags?
    
    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case type
        case osmId = "osm_id"
        case address
        case extratags
    }
}

struct OSMAddress: Codable {
    let houseNumber: String?
    let road: String?
    let city: String?
    let state: String?
    let country: String?
    
    enum CodingKeys: String, CodingKey {
        case houseNumber = "house_number"
        case road, city, state, country
    }
}

struct OSMExtraTags: Codable {
    let phone: String?
    let website: String?
}

// MARK: - HERE Response Models
struct HEREDiscoverResponse: Codable {
    let items: [HEREItem]
}

struct HERERevGeocodeResponse: Codable {
    let items: [HEREItem]
}

struct HEREItem: Codable {
    let title: String
    let id: String
    let position: HEREPosition
    let address: HEREAddress?
    let categories: [HERECategory]?
    let contacts: [HEREContacts]?  // Changed to array to match API response
}

struct HEREPosition: Codable {
    let lat: Double
    let lng: Double
}

struct HEREAddress: Codable {
    let label: String
}

struct HERECategory: Codable {
    let id: String
    let name: String
}

struct HEREContacts: Codable {
    let phone: [HEREContact]?
    let www: [HEREContact]?
}

struct HEREContact: Codable {
    let value: String
}

// MARK: - Mapbox Response Models
struct MapboxGeocodeResponse: Codable {
    let features: [MapboxFeature]
}

struct MapboxFeature: Codable {
    let id: String
    let text: String
    let placeName: String
    let placeType: [String]
    let center: [Double]?
    let properties: MapboxProperties?
    
    enum CodingKeys: String, CodingKey {
        case id, text, properties, center
        case placeName = "place_name"
        case placeType = "place_type"
    }
}

struct MapboxProperties: Codable {
    let category: String?
}

// MARK: - Foursquare Response Models
struct FoursquareResponse: Codable {
    let results: [FoursquarePlace]
}

// Autocomplete API response
struct FoursquareAutocompleteResponse: Codable {
    let results: [FoursquareAutocompleteResult]
}

struct FoursquareAutocompleteResult: Codable {
    let type: String
    let place: FoursquarePlace?
}

struct FoursquarePlace: Codable {
    let fsqId: String
    let name: String
    let geocodes: FoursquareGeocodes
    let location: FoursquareLocation
    let categories: [FoursquareCategory]
}

struct FoursquareGeocodes: Codable {
    let main: FoursquareCoordinate
}

struct FoursquareCoordinate: Codable {
    let latitude: Double
    let longitude: Double
}

struct FoursquareLocation: Codable {
    let formattedAddress: String?
    
    enum CodingKeys: String, CodingKey {
        case formattedAddress = "formatted_address"
    }
}

struct FoursquareCategory: Codable {
    let id: Int
    let name: String
}

// MARK: - OSM Search Models
struct OSMSearchResult: Codable {
    let osmId: String?
    let osmClass: String?
    let type: String?
    let lat: String
    let lon: String
    let displayName: String
    let extratags: OSMExtraTags?
    let address: OSMAddress?
    
    enum CodingKeys: String, CodingKey {
        case osmId = "osm_id"
        case osmClass = "class"
        case type, lat, lon
        case displayName = "display_name"
        case extratags, address
    }
}

// MARK: - Overpass API Models
struct OverpassResponse: Codable {
    let elements: [OverpassElement]
}

struct OverpassElement: Codable {
    let id: Int
    let lat: Double
    let lon: Double
    let tags: OSMTags?
}

struct OSMTags: Codable {
    let name: String?
    let amenity: String?
    let shop: String?
    let tourism: String?
    let phone: String?
    let website: String?
    let addrHousenumber: String?
    let addrStreet: String?
    let addrCity: String?
    
    enum CodingKeys: String, CodingKey {
        case name, amenity, shop, tourism, phone, website
        case addrHousenumber = "addr:housenumber"
        case addrStreet = "addr:street"
        case addrCity = "addr:city"
    }
}