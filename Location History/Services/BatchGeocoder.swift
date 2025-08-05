//
//  BatchGeocoder.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation

actor BatchGeocoder {
    private let geocodingCache = GeocodingCache()
    private let placeResolver: PlaceResolving
    private var geocodingQueue: [GeocodingRequest] = []
    private var isProcessing = false
    private let retryManager = GeocodingRetryManager()
    
    // Rate limiting
    private let requestsPerMinute = 50
    private let delayBetweenRequests: TimeInterval = 1.2 // 50 requests/minute
    private var lastRequestTime = Date.distantPast
    
    struct GeocodingRequest {
        let id: UUID
        let coordinate: CLLocationCoordinate2D
        let completion: (ResolvedPlace?) -> Void
    }
    
    init(placeResolver: PlaceResolving) {
        self.placeResolver = placeResolver
        
        // Load cache on init
        Task {
            try? await geocodingCache.loadFromDisk()
        }
    }
    
    func resolvePlace(for coordinate: CLLocationCoordinate2D) async throws -> ResolvedPlace? {
        // Check cache first
        if let cached = await geocodingCache.getCachedPlace(for: coordinate) {
            print("📦 BatchGeocoder: Cache hit for \(coordinate.latitude), \(coordinate.longitude)")
            print("   Cached name: \(cached.name)")
            print("   Cached address: \(cached.address ?? "nil")")
            return cached
        } else {
            print("🔍 BatchGeocoder: Cache miss for \(coordinate.latitude), \(coordinate.longitude)")
        }
        
        // Check if we should retry this coordinate
        let coordKey = "\(coordinate.latitude),\(coordinate.longitude)"
        guard await retryManager.shouldRetry(for: coordKey) else {
            print("Skipping coordinate \(coordinate) - max retries exceeded")
            return nil
        }
        
        // Add to queue for batch processing
        return await withCheckedContinuation { continuation in
            let request = GeocodingRequest(
                id: UUID(),
                coordinate: coordinate,
                completion: { place in
                    continuation.resume(returning: place)
                }
            )
            
            addToQueue(request)
        }
    }
    
    private func addToQueue(_ request: GeocodingRequest) {
        geocodingQueue.append(request)
        
        if !isProcessing {
            Task {
                await processQueue()
            }
        }
    }
    
    private func processQueue() async {
        isProcessing = true
        
        while !geocodingQueue.isEmpty {
            let request = geocodingQueue.removeFirst()
            
            // Rate limit enforcement
            let timeSinceLastRequest = Date().timeIntervalSince(lastRequestTime)
            if timeSinceLastRequest < delayBetweenRequests {
                let delay = delayBetweenRequests - timeSinceLastRequest
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            
            // Process request
            lastRequestTime = Date()
            
            do {
                let place = try await placeResolver.resolvePlace(for: request.coordinate)
                
                if let place = place {
                    await geocodingCache.cachePlace(place, for: request.coordinate)
                    let coordKey = "\(request.coordinate.latitude),\(request.coordinate.longitude)"
                    await retryManager.recordSuccess(for: coordKey)
                    request.completion(place)
                } else {
                    // No place found but no error - don't retry
                    request.completion(nil)
                }
            } catch {
                // Record failure for retry logic
                let coordKey = "\(request.coordinate.latitude),\(request.coordinate.longitude)"
                await retryManager.recordFailure(for: coordKey)
                print("Geocoding failed for \(request.coordinate): \(error)")
                request.completion(nil)
            }
        }
        
        // Save cache periodically
        try? await geocodingCache.saveToDisk()
        
        isProcessing = false
    }
    
    // Process pending visits that don't have addresses
    @MainActor
    func processPendingVisits(_ visits: [LocationVisit]) async {
        let visitsNeedingGeocoding = visits.filter { visit in
            visit.address == nil || visit.placeName == "Location"
        }
        
        print("Processing \(visitsNeedingGeocoding.count) visits needing geocoding")
        
        for visit in visitsNeedingGeocoding {
            if let place = try? await resolvePlace(for: visit.coordinate) {
                // Update visit with resolved place
                visit.placeName = place.name
                visit.address = place.address
                visit.placeCategory = place.category
                visit.confidence = place.confidence
                visit.placeResolutionMethod = place.resolutionMethod
                visit.isCloudResolved = place.isCloudResolved
            }
        }
    }
}