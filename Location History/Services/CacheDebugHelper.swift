//
//  CacheDebugHelper.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import Foundation
import CoreLocation

/// Helper to debug and clear geocoding cache
class CacheDebugHelper {
    static func clearCache() async {
        let cache = GeocodingCache()
        await cache.clearCache()
        print("🧹 Geocoding cache cleared")
    }
    
    static func checkCache(for coordinate: CLLocationCoordinate2D) async {
        let cache = GeocodingCache()
        let key = String(format: "%.4f,%.4f", 
                        round(coordinate.latitude * 10000) / 10000,
                        round(coordinate.longitude * 10000) / 10000)
        
        if let cached = await cache.getCachedPlace(for: coordinate) {
            print("📦 Cache hit for \(key):")
            print("   Name: \(cached.name)")
            print("   Address: \(cached.address ?? "nil")")
            print("   Method: \(cached.resolutionMethod)")
            print("   Cached at: \(cached.resolvedAt)")
        } else {
            print("❌ No cache entry for \(key)")
        }
    }
}