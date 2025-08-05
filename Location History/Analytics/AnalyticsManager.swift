//
//  AnalyticsManager.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import OSLog
import CoreLocation

class AnalyticsManager {
    static let shared = AnalyticsManager()
    
    private let logger = Logger(subsystem: "com.locationhistory", category: "Analytics")
    private var sessionId = UUID()
    private var eventQueue: [AnalyticsEventRecord] = []
    private let maxQueueSize = 100
    
    struct AnalyticsEventRecord: Codable {
        let eventName: String
        let timestamp: Date
        let sessionId: UUID
        let properties: [String: String] // Simplified for encoding
    }
    
    private init() {
        // Load any cached events
        loadCachedEvents()
    }
    
    // MARK: - Public API
    
    func track(_ event: AnalyticsEvent) {
        let record = AnalyticsEventRecord(
            eventName: event.name,
            timestamp: Date(),
            sessionId: sessionId,
            properties: event.properties.mapValues { "\($0)" }
        )
        
        // Log to console for debugging
        logger.info("📊 \(event.name) - \(event.properties)")
        
        // Add to queue
        eventQueue.append(record)
        
        // Trim queue if too large
        if eventQueue.count > maxQueueSize {
            eventQueue.removeFirst(eventQueue.count - maxQueueSize)
        }
        
        // Persist queue
        saveCachedEvents()
    }
    
    func startNewSession() {
        sessionId = UUID()
        track(.sessionStarted(config: "default"))
    }
    
    // MARK: - Metrics Calculation
    
    func calculateAverageAccuracy(from locations: [CLLocation]) -> Double {
        guard !locations.isEmpty else { return 0 }
        let totalAccuracy = locations.reduce(0) { $0 + $1.horizontalAccuracy }
        return totalAccuracy / Double(locations.count)
    }
    
    func calculateBatteryDrain(startLevel: Float, endLevel: Float, duration: TimeInterval) -> Double {
        guard duration > 0 else { return 0 }
        let drain = Double(startLevel - endLevel)
        let hoursElapsed = duration / 3600
        return drain / hoursElapsed * 100 // Percentage per hour
    }
    
    // MARK: - Export
    
    func exportAnalytics() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        
        let exportData = [
            "sessionId": sessionId.uuidString,
            "eventCount": eventQueue.count,
            "events": eventQueue
        ] as [String : Any]
        
        do {
            return try JSONSerialization.data(withJSONObject: exportData)
        } catch {
            logger.error("Failed to export analytics: \(error)")
            return nil
        }
    }
    
    // MARK: - Persistence
    
    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("analytics_events.json")
    }
    
    private func saveCachedEvents() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(eventQueue)
            try data.write(to: cacheURL)
        } catch {
            logger.error("Failed to save analytics: \(error)")
        }
    }
    
    private func loadCachedEvents() {
        guard FileManager.default.fileExists(atPath: cacheURL.path) else { return }
        
        do {
            let data = try Data(contentsOf: cacheURL)
            let decoder = JSONDecoder()
            eventQueue = try decoder.decode([AnalyticsEventRecord].self, from: data)
        } catch {
            logger.error("Failed to load analytics: \(error)")
        }
    }
}