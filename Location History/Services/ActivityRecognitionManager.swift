//
//  ActivityRecognitionManager.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import Foundation
import CoreMotion
import CoreLocation
import Combine

// MARK: - Activity Type
enum ActivityType: String, CaseIterable {
    case stationary = "Stationary"
    case walking = "Walking"
    case running = "Running"
    case cycling = "Cycling"
    case automotive = "Driving"
    case unknown = "Unknown"
    
    var icon: String {
        switch self {
        case .stationary: return "figure.stand"
        case .walking: return "figure.walk"
        case .running: return "figure.run"
        case .cycling: return "bicycle"
        case .automotive: return "car.fill"
        case .unknown: return "questionmark.circle"
        }
    }
    
    // Suggested location accuracy based on activity
    var suggestedAccuracy: CLLocationAccuracy {
        switch self {
        case .stationary:
            return kCLLocationAccuracyHundredMeters
        case .walking, .running:
            return kCLLocationAccuracyNearestTenMeters
        case .cycling:
            return kCLLocationAccuracyBest
        case .automotive:
            return kCLLocationAccuracyBestForNavigation
        case .unknown:
            return kCLLocationAccuracyNearestTenMeters
        }
    }
    
    // Suggested distance filter based on activity
    var suggestedDistanceFilter: CLLocationDistance {
        switch self {
        case .stationary:
            return 50 // Only significant movements
        case .walking:
            return 10
        case .running:
            return 20
        case .cycling:
            return 30
        case .automotive:
            return 50
        case .unknown:
            return 20
        }
    }
}

// MARK: - Activity Recognition Manager
@MainActor
class ActivityRecognitionManager: ObservableObject {
    private let activityManager = CMMotionActivityManager()
    private let pedometer = CMPedometer()
    
    @Published var currentActivity: ActivityType = .unknown
    @Published var confidence: CMMotionActivityConfidence = .low
    @Published var isMonitoring = false
    @Published var stepCount: Int = 0
    @Published var distance: Double = 0
    
    // Callback for activity changes
    var onActivityChanged: ((ActivityType, CMMotionActivityConfidence) -> Void)?
    
    // Activity history for better detection
    private var activityHistory: [(activity: ActivityType, confidence: CMMotionActivityConfidence, timestamp: Date)] = []
    private let historyLimit = 10
    
    init() {
        checkAuthorization()
    }
    
    // MARK: - Authorization
    
    private func checkAuthorization() {
        guard CMMotionActivityManager.isActivityAvailable() else {
            print("Activity recognition not available on this device")
            return
        }
        
        // Motion activity doesn't require explicit permission, but pedometer does
        if CMPedometer.isStepCountingAvailable() {
            // Start pedometer to trigger permission request if needed
            pedometer.startUpdates(from: Date()) { _, _ in
                // Just to trigger permission
                self.pedometer.stopUpdates()
            }
        }
    }
    
    // MARK: - Monitoring
    
    func startMonitoring() {
        guard CMMotionActivityManager.isActivityAvailable() else { return }
        guard !isMonitoring else { return }
        
        isMonitoring = true
        
        // Start activity updates
        activityManager.startActivityUpdates(to: .main) { [weak self] activity in
            guard let self = self, let activity = activity else { return }
            
            let detectedActivity = self.detectActivity(from: activity)
            self.updateActivity(detectedActivity, confidence: activity.confidence)
        }
        
        // Start pedometer updates if available
        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: Date()) { [weak self] data, error in
                guard let self = self, let data = data else { return }
                
                Task { @MainActor in
                    self.stepCount = data.numberOfSteps.intValue
                    self.distance = data.distance?.doubleValue ?? 0
                }
            }
        }
        
        // Query recent activities for initial state
        queryRecentActivities()
        
        print("Started activity monitoring")
    }
    
    func stopMonitoring() {
        guard isMonitoring else { return }
        
        activityManager.stopActivityUpdates()
        pedometer.stopUpdates()
        isMonitoring = false
        
        print("Stopped activity monitoring")
    }
    
    // MARK: - Activity Detection
    
    private func detectActivity(from activity: CMMotionActivity) -> ActivityType {
        // Priority order matters
        if activity.automotive {
            return .automotive
        } else if activity.cycling {
            return .cycling
        } else if activity.running {
            return .running
        } else if activity.walking {
            return .walking
        } else if activity.stationary {
            return .stationary
        } else {
            return .unknown
        }
    }
    
    private func updateActivity(_ activity: ActivityType, confidence: CMMotionActivityConfidence) {
        // Add to history
        activityHistory.append((activity, confidence, Date()))
        if activityHistory.count > historyLimit {
            activityHistory.removeFirst()
        }
        
        // Use smoothing to avoid rapid changes
        let smoothedActivity = smoothActivity()
        
        if smoothedActivity != currentActivity {
            currentActivity = smoothedActivity
            self.confidence = confidence
            
            // Notify callback
            onActivityChanged?(smoothedActivity, confidence)
            
            // Track analytics
            AnalyticsManager.shared.track(.activityChanged(
                from: currentActivity.rawValue,
                to: smoothedActivity.rawValue,
                confidence: confidence.description
            ))
        }
    }
    
    private func smoothActivity() -> ActivityType {
        guard !activityHistory.isEmpty else { return .unknown }
        
        // Look at recent history (last 30 seconds)
        let recentCutoff = Date().addingTimeInterval(-30)
        let recentActivities = activityHistory.filter { $0.timestamp > recentCutoff }
        
        guard !recentActivities.isEmpty else { return activityHistory.last?.activity ?? .unknown }
        
        // Count occurrences weighted by confidence
        var activityScores: [ActivityType: Double] = [:]
        
        for (activity, confidence, _) in recentActivities {
            let weight = confidence.weight
            activityScores[activity, default: 0] += weight
        }
        
        // Return activity with highest score
        return activityScores.max { $0.value < $1.value }?.key ?? .unknown
    }
    
    // MARK: - Recent Activities Query
    
    private func queryRecentActivities() {
        let now = Date()
        let past = now.addingTimeInterval(-300) // Last 5 minutes
        
        activityManager.queryActivityStarting(from: past, to: now, to: .main) { [weak self] activities, error in
            guard let self = self,
                  let activities = activities,
                  !activities.isEmpty else { return }
            
            // Process recent activities
            for activity in activities.suffix(5) {
                let detectedActivity = self.detectActivity(from: activity)
                self.activityHistory.append((detectedActivity, activity.confidence, activity.startDate))
            }
            
            // Update current activity based on history
            let smoothed = self.smoothActivity()
            if smoothed != self.currentActivity {
                self.currentActivity = smoothed
                self.confidence = activities.last?.confidence ?? .low
                self.onActivityChanged?(smoothed, self.confidence)
            }
        }
    }
    
    // MARK: - Battery Optimization
    
    func recommendedSettings(for activity: ActivityType) -> (accuracy: CLLocationAccuracy, distanceFilter: CLLocationDistance) {
        return (activity.suggestedAccuracy, activity.suggestedDistanceFilter)
    }
}

// MARK: - Extensions

extension CMMotionActivityConfidence {
    var weight: Double {
        switch self {
        case .low: return 0.25
        case .medium: return 0.5
        case .high: return 1.0
        @unknown default: return 0.25
        }
    }
    
    var description: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        @unknown default: return "Unknown"
        }
    }
}

// MARK: - Analytics Event
extension AnalyticsEvent {
    static func activityChanged(from: String, to: String, confidence: String) -> AnalyticsEvent {
        return .trackingModeChanged(from: from, to: to)
    }
}