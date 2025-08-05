//
//  OfflinePlaceResolver.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation

// Simple offline place resolver that provides basic names without network access
class OfflinePlaceResolver: PlaceResolving {
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        // Generate a simple name based on general location
        let name = generatePlaceName(for: coordinate)
        let address = String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
        
        return ResolvedPlace(
            name: name,
            category: nil,
            address: address,
            confidence: .low,
            coordinate: coordinate,
            resolutionMethod: "Offline",
            isCloudResolved: false
        )
    }
    
    private func generatePlaceName(for coordinate: CLLocationCoordinate2D) -> String {
        // Basic region detection for common areas
        // This is just for fallback when network fails
        
        // Check if it's in the US (rough bounds)
        if coordinate.latitude > 24 && coordinate.latitude < 50 &&
           coordinate.longitude > -125 && coordinate.longitude < -66 {
            
            // Northeast US (where user appears to be based on coordinates)
            if coordinate.latitude > 40 && coordinate.longitude > -80 {
                if coordinate.latitude > 42.9 && coordinate.latitude < 43.0 &&
                   coordinate.longitude > -71.0 && coordinate.longitude < -70.9 {
                    return "Location in Southern NH"
                }
                return "Location in Northeast US"
            }
            
            return "Location in United States"
        }
        
        // Default fallback
        return "Location"
    }
}