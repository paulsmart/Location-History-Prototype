//
//  GeocodingCache.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation

actor GeocodingCache {
    private var cache: [String: CachedPlace] = [:]
    private let maxCacheSize = 1000
    private let cacheExpirationTime: TimeInterval = 86400 * 30 // 30 days
    
    struct CachedPlace: Codable {
        let place: ResolvedPlace
        let timestamp: Date
        
        var isExpired: Bool {
            Date().timeIntervalSince(timestamp) > 86400 * 30
        }
    }
    
    // Round coordinates to ~11 meter precision to create cache key
    private func cacheKey(for coordinate: CLLocationCoordinate2D) -> String {
        let lat = round(coordinate.latitude * 10000) / 10000
        let lon = round(coordinate.longitude * 10000) / 10000
        return "\(lat),\(lon)"
    }
    
    func getCachedPlace(for coordinate: CLLocationCoordinate2D) -> ResolvedPlace? {
        let key = cacheKey(for: coordinate)
        
        guard let cached = cache[key], !cached.isExpired else {
            return nil
        }
        
        return cached.place
    }
    
    func cachePlace(_ place: ResolvedPlace, for coordinate: CLLocationCoordinate2D) {
        let key = cacheKey(for: coordinate)
        cache[key] = CachedPlace(place: place, timestamp: Date())
        
        // Evict old entries if cache is too large
        if cache.count > maxCacheSize {
            evictOldestEntries()
        }
    }
    
    private func evictOldestEntries() {
        let sortedEntries = cache.sorted { $0.value.timestamp < $1.value.timestamp }
        let entriesToRemove = sortedEntries.prefix(cache.count - maxCacheSize + 100)
        
        for (key, _) in entriesToRemove {
            cache.removeValue(forKey: key)
        }
    }
    
    // Persistence
    func saveToDisk() throws {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("geocoding_cache.json")
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(cache)
        try data.write(to: url)
    }
    
    func clearCache() {
        cache.removeAll()
        print("🧹 Cleared geocoding cache")
    }
    
    func loadFromDisk() throws {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("geocoding_cache.json")
        
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        cache = try decoder.decode([String: CachedPlace].self, from: data)
        
        // Remove expired entries
        cache = cache.filter { !$0.value.isExpired }
    }
}