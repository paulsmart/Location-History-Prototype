//
//  ResidentialAddressResolver.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import Foundation
import CoreLocation
import MapKit

/// Specialized resolver for residential addresses (homes, apartments, etc.)
class ResidentialAddressResolver: PlaceResolving {
    
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        print("🏠 ResidentialAddressResolver: Attempting to resolve \(coordinate.latitude), \(coordinate.longitude)")
        
        // First try MKLocalSearch with proper configuration for addresses
        if let place = await searchForAddress(at: coordinate) {
            return place
        }
        
        // Fallback to CLGeocoder with better error handling
        if let place = await geocodeAddress(at: coordinate) {
            return place
        }
        
        return nil
    }
    
    private func searchForAddress(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        let request = MKLocalSearch.Request()
        
        // Set up for address search, not POI search
        request.resultTypes = [.address]
        request.region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 50, // Very tight radius for exact address
            longitudinalMeters: 50
        )
        
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            // Find the closest result
            let sortedItems = response.mapItems.sorted { item1, item2 in
                let coord1: CLLocationCoordinate2D
                let coord2: CLLocationCoordinate2D
                
                if #available(iOS 26.0, *) {
                    coord1 = item1.location?.coordinate ?? item1.placemark.coordinate
                    coord2 = item2.location?.coordinate ?? item2.placemark.coordinate
                } else {
                    coord1 = item1.placemark.coordinate
                    coord2 = item2.placemark.coordinate
                }
                
                let dist1 = distance(from: coordinate, to: coord1)
                let dist2 = distance(from: coordinate, to: coord2)
                return dist1 < dist2
            }
            
            if let closestItem = sortedItems.first {
                let itemCoord: CLLocationCoordinate2D
                if #available(iOS 26.0, *) {
                    itemCoord = closestItem.location?.coordinate ?? closestItem.placemark.coordinate
                } else {
                    itemCoord = closestItem.placemark.coordinate
                }
                
                let distance = distance(from: coordinate, to: itemCoord)
                
                // Only accept very close matches for residential addresses
                if distance < 50 { // 50 meters
                    return createPlace(from: closestItem, userCoordinate: coordinate)
                }
            }
        } catch {
            print("   MKLocalSearch error: \(error)")
        }
        
        return nil
    }
    
    private func geocodeAddress(at coordinate: CLLocationCoordinate2D) async -> ResolvedPlace? {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            
            if let placemark = placemarks.first {
                // Build address components
                var nameComponents: [String] = []
                if let number = placemark.subThoroughfare {
                    nameComponents.append(number)
                }
                if let street = placemark.thoroughfare {
                    nameComponents.append(street)
                }
                
                let name = nameComponents.isEmpty ? 
                    (placemark.name ?? placemark.locality ?? "Location") : 
                    nameComponents.joined(separator: " ")
                
                // Build full address
                let addressComponents = [
                    placemark.subThoroughfare,
                    placemark.thoroughfare,
                    placemark.locality,
                    placemark.administrativeArea,
                    placemark.postalCode
                ].compactMap { $0 }
                
                let address = addressComponents.joined(separator: ", ")
                
                print("   ✅ Geocoded: \(name) - \(address)")
                
                return ResolvedPlace(
                    name: name,
                    category: "Residential",
                    address: address.isEmpty ? nil : address,
                    confidence: nameComponents.isEmpty ? .low : .high,
                    coordinate: coordinate,
                    resolutionMethod: "Residential Geocoder",
                    isCloudResolved: true
                )
            }
        } catch {
            print("   ❌ Geocoding error: \(error)")
            if let clError = error as? CLError {
                print("   Error code: \(clError.code.rawValue) - \(clError.localizedDescription)")
            }
        }
        
        return nil
    }
    
    private func createPlace(from mapItem: MKMapItem, userCoordinate: CLLocationCoordinate2D) -> ResolvedPlace {
        var address: String?
        var name = mapItem.name ?? "Location"
        
        if #available(iOS 18.0, *) {
            if let addressRep = mapItem.addressRepresentations?.first {
                address = addressRep.formattedAddress
                // Use the formatted address as name if we don't have a better one
                if name == "Location" || name.isEmpty {
                    name = address ?? "Location"
                }
            }
        } else {
            // Build from placemark
            let placemark = mapItem.placemark
            let components = [
                placemark.subThoroughfare,
                placemark.thoroughfare
            ].compactMap { $0 }
            
            if !components.isEmpty {
                name = components.joined(separator: " ")
            }
            
            let fullComponents = [
                placemark.subThoroughfare,
                placemark.thoroughfare,
                placemark.locality,
                placemark.administrativeArea,
                placemark.postalCode
            ].compactMap { $0 }
            
            address = fullComponents.isEmpty ? nil : fullComponents.joined(separator: ", ")
        }
        
        return ResolvedPlace(
            name: name,
            category: "Residential",
            address: address,
            confidence: .high,
            coordinate: userCoordinate,
            resolutionMethod: "MKLocalSearch Address",
            isCloudResolved: true
        )
    }
    
    private func distance(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> CLLocationDistance {
        let fromLocation = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let toLocation = CLLocation(latitude: to.latitude, longitude: to.longitude)
        return fromLocation.distance(from: toLocation)
    }
}