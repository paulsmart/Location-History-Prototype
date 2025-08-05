//
//  SimpleDebugResolver.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import Foundation
import CoreLocation
import MapKit

/// A simpler debug resolver that focuses on what actually works
class SimpleDebugResolver: PlaceResolving {
    
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        print("\n🔍 SimpleDebugResolver: Testing \(coordinate.latitude), \(coordinate.longitude)")
        
        // Test 1: Try MKLocalSearch with the exact coordinates Apple Maps uses
        print("\n1️⃣ Testing MKLocalSearch with coordinate string...")
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "1 Jady Hill Ave"  // Try the exact address first
        request.region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 500,
            longitudinalMeters: 500
        )
        
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            print("   Got \(response.mapItems.count) results")
            for (index, item) in response.mapItems.enumerated() {
                print("   Result \(index + 1): \(item.name ?? "unnamed")")
                if #available(iOS 18.0, *) {
                    if let address = item.addressRepresentations?.first {
                        print("     Address: \(address.formattedAddress)")
                    }
                }
            }
            
            if let firstItem = response.mapItems.first {
                return createPlace(from: firstItem, coordinate: coordinate)
            }
        } catch {
            print("   ❌ Error: \(error)")
        }
        
        // Test 2: Try searching for nearby places
        print("\n2️⃣ Testing nearby places search...")
        let nearbyRequest = MKLocalSearch.Request()
        nearbyRequest.naturalLanguageQuery = "address"
        nearbyRequest.region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 100,
            longitudinalMeters: 100
        )
        
        do {
            let search = MKLocalSearch(request: nearbyRequest)
            let response = try await search.start()
            
            print("   Got \(response.mapItems.count) results")
            if let closestItem = response.mapItems.first {
                return createPlace(from: closestItem, coordinate: coordinate)
            }
        } catch {
            print("   ❌ Error: \(error)")
        }
        
        // Test 3: Basic CLGeocoder
        print("\n3️⃣ Testing CLGeocoder...")
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            print("   Got \(placemarks.count) placemarks")
            
            if let placemark = placemarks.first {
                // Print ALL available data
                print("   📍 Placemark data:")
                let mirror = Mirror(reflecting: placemark)
                for child in mirror.children {
                    if let propertyName = child.label {
                        print("     \(propertyName): \(child.value)")
                    }
                }
                
                // Build address
                let components = [
                    placemark.subThoroughfare,
                    placemark.thoroughfare,
                    placemark.locality,
                    placemark.administrativeArea
                ].compactMap { $0 }
                
                let address = components.joined(separator: ", ")
                let name = [placemark.subThoroughfare, placemark.thoroughfare]
                    .compactMap { $0 }
                    .joined(separator: " ")
                
                return ResolvedPlace(
                    name: name.isEmpty ? (placemark.name ?? "Location") : name,
                    category: nil,
                    address: address,
                    confidence: .high,
                    coordinate: coordinate,
                    resolutionMethod: "CLGeocoder Debug",
                    isCloudResolved: true
                )
            }
        } catch {
            print("   ❌ Error: \(error)")
            if let clError = error as? CLError {
                print("   Error code: \(clError.code.rawValue)")
            }
        }
        
        return nil
    }
    
    private func createPlace(from mapItem: MKMapItem, coordinate: CLLocationCoordinate2D) -> ResolvedPlace {
        var address: String?
        
        if #available(iOS 18.0, *) {
            address = mapItem.addressRepresentations?.first?.formattedAddress
        }
        
        return ResolvedPlace(
            name: mapItem.name ?? "Location",
            category: mapItem.pointOfInterestCategory?.rawValue,
            address: address ?? "No address",
            confidence: .high,
            coordinate: coordinate,
            resolutionMethod: "MKLocalSearch Debug",
            isCloudResolved: true
        )
    }
}