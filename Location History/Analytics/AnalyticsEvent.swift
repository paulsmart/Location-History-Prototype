//
//  AnalyticsEvent.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import CoreLocation

enum AnalyticsEvent {
    // Session Management
    case sessionStarted(config: String)
    case sessionPaused
    case sessionResumed
    case sessionEnded(duration: TimeInterval, locationsRecorded: Int)
    
    // Location Tracking
    case locationUpdateReceived(accuracy: Double, method: String)
    case locationAccuracyMeasured(meters: Double)
    case locationUpdateSkipped(reason: String)
    case trackingModeChanged(from: String, to: String)
    
    // Place Detection
    case placeVisitStarted(confidence: String)
    case placeVisitEnded(duration: TimeInterval, placeName: String)
    case placeIdentified(name: String, method: String, confidence: String)
    case placeResolutionFailed(error: String)
    
    // Performance
    case batteryImpactMeasured(drainPerHour: Double)
    case accuracyBenchmarkCompleted(averageAccuracy: Double)
    case geocodingCacheHit(coordinate: String)
    case geocodingCacheMiss(coordinate: String)
    
    // Errors
    case trackingError(error: String)
    case permissionDenied(type: String)
    case backgroundTaskExpired
    
    // Geofencing
    case geofenceTriggered(name: String, event: String)
    
    var name: String {
        switch self {
        case .sessionStarted: return "session_started"
        case .sessionPaused: return "session_paused"
        case .sessionResumed: return "session_resumed"
        case .sessionEnded: return "session_ended"
        case .locationUpdateReceived: return "location_update_received"
        case .locationAccuracyMeasured: return "location_accuracy_measured"
        case .locationUpdateSkipped: return "location_update_skipped"
        case .trackingModeChanged: return "tracking_mode_changed"
        case .placeVisitStarted: return "place_visit_started"
        case .placeVisitEnded: return "place_visit_ended"
        case .placeIdentified: return "place_identified"
        case .placeResolutionFailed: return "place_resolution_failed"
        case .batteryImpactMeasured: return "battery_impact_measured"
        case .accuracyBenchmarkCompleted: return "accuracy_benchmark_completed"
        case .geocodingCacheHit: return "geocoding_cache_hit"
        case .geocodingCacheMiss: return "geocoding_cache_miss"
        case .trackingError: return "tracking_error"
        case .permissionDenied: return "permission_denied"
        case .backgroundTaskExpired: return "background_task_expired"
        case .geofenceTriggered: return "geofence_triggered"
        }
    }
    
    var properties: [String: Any] {
        switch self {
        case .sessionStarted(let config):
            return ["config": config]
            
        case .sessionEnded(let duration, let locationsRecorded):
            return [
                "duration_seconds": Int(duration),
                "locations_recorded": locationsRecorded
            ]
            
        case .locationUpdateReceived(let accuracy, let method):
            return [
                "accuracy_meters": accuracy,
                "tracking_method": method
            ]
            
        case .locationAccuracyMeasured(let meters):
            return ["accuracy_meters": meters]
            
        case .locationUpdateSkipped(let reason):
            return ["reason": reason]
            
        case .trackingModeChanged(let from, let to):
            return ["from_mode": from, "to_mode": to]
            
        case .placeVisitStarted(let confidence):
            return ["confidence": confidence]
            
        case .placeVisitEnded(let duration, let placeName):
            return [
                "duration_seconds": Int(duration),
                "place_name": placeName
            ]
            
        case .placeIdentified(let name, let method, let confidence):
            return [
                "place_name": name,
                "resolution_method": method,
                "confidence": confidence
            ]
            
        case .placeResolutionFailed(let error):
            return ["error": error]
            
        case .batteryImpactMeasured(let drainPerHour):
            return ["drain_per_hour": drainPerHour]
            
        case .accuracyBenchmarkCompleted(let averageAccuracy):
            return ["average_accuracy_meters": averageAccuracy]
            
        case .geocodingCacheHit(let coordinate):
            return ["coordinate": coordinate]
            
        case .geocodingCacheMiss(let coordinate):
            return ["coordinate": coordinate]
            
        case .trackingError(let error):
            return ["error": error]
            
        case .permissionDenied(let type):
            return ["permission_type": type]
            
        case .sessionPaused, .sessionResumed, .backgroundTaskExpired:
            return [:]
            
        case .geofenceTriggered(let name, let event):
            return ["geofence_name": name, "event_type": event]
        }
    }
}