//
//  GeocodingRetryManager.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import Foundation

/// Manages retry logic for geocoding requests with exponential backoff
actor GeocodingRetryManager {
    private var retryRecords: [String: RetryRecord] = [:]
    private let maxRetries = 3
    private let baseDelay: TimeInterval = 1.0
    
    struct RetryRecord {
        let coordinate: String
        var attemptCount: Int
        var lastAttemptTime: Date
        var nextRetryTime: Date
    }
    
    /// Check if we should retry for this coordinate
    func shouldRetry(for coordinate: String) -> Bool {
        guard let record = retryRecords[coordinate] else {
            return true // First attempt
        }
        
        return record.attemptCount < maxRetries && Date() >= record.nextRetryTime
    }
    
    /// Record a failed attempt
    func recordFailure(for coordinate: String) {
        let now = Date()
        
        if var record = retryRecords[coordinate] {
            record.attemptCount += 1
            record.lastAttemptTime = now
            // Exponential backoff: 1s, 2s, 4s, 8s...
            let delay = baseDelay * pow(2.0, Double(record.attemptCount))
            record.nextRetryTime = now.addingTimeInterval(delay)
            retryRecords[coordinate] = record
            
            print("📊 Retry scheduled for \(coordinate) in \(delay)s (attempt \(record.attemptCount)/\(maxRetries))")
        } else {
            // First failure
            retryRecords[coordinate] = RetryRecord(
                coordinate: coordinate,
                attemptCount: 1,
                lastAttemptTime: now,
                nextRetryTime: now.addingTimeInterval(baseDelay)
            )
            print("📊 First failure for \(coordinate), retry in \(baseDelay)s")
        }
    }
    
    /// Record a successful resolution
    func recordSuccess(for coordinate: String) {
        retryRecords.removeValue(forKey: coordinate)
        print("✅ Cleared retry record for \(coordinate)")
    }
    
    /// Clean up old records
    func cleanup() {
        let cutoffTime = Date().addingTimeInterval(-3600) // 1 hour
        retryRecords = retryRecords.filter { _, record in
            record.lastAttemptTime > cutoffTime
        }
    }
}