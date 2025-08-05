//
//  BackgroundTaskManager.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import Foundation
import BackgroundTasks
import SwiftData

class BackgroundTaskManager {
    static let shared = BackgroundTaskManager()
    static let geocodingTaskIdentifier = "com.locationhistory.geocoding"
    static let cleanupTaskIdentifier = "com.locationhistory.cleanup"
    
    private var modelContainer: ModelContainer?
    private var batchGeocoder: BatchGeocoder?
    
    private init() {}
    
    func configure(modelContainer: ModelContainer, batchGeocoder: BatchGeocoder) {
        self.modelContainer = modelContainer
        self.batchGeocoder = batchGeocoder
        
        // Register background tasks
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.geocodingTaskIdentifier,
            using: nil
        ) { task in
            self.handleGeocodingTask(task as! BGProcessingTask)
        }
        
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.cleanupTaskIdentifier,
            using: nil
        ) { task in
            self.handleCleanupTask(task as! BGProcessingTask)
        }
    }
    
    // MARK: - Scheduling
    
    func scheduleGeocodingTask() {
        let request = BGProcessingTaskRequest(identifier: Self.geocodingTaskIdentifier)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 3600) // 1 hour
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("Scheduled background geocoding task")
        } catch {
            print("Could not schedule geocoding task: \(error)")
        }
    }
    
    func scheduleCleanupTask() {
        let request = BGProcessingTaskRequest(identifier: Self.cleanupTaskIdentifier)
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 86400) // 24 hours
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("Scheduled background cleanup task")
        } catch {
            print("Could not schedule cleanup task: \(error)")
        }
    }
    
    // MARK: - Task Handlers
    
    private func handleGeocodingTask(_ task: BGProcessingTask) {
        // Schedule next task
        scheduleGeocodingTask()
        
        task.expirationHandler = {
            // Clean up if iOS is about to terminate
            task.setTaskCompleted(success: false)
        }
        
        Task {
            do {
                guard let modelContainer = modelContainer,
                      let batchGeocoder = batchGeocoder else {
                    task.setTaskCompleted(success: false)
                    return
                }
                
                // Fetch visits needing geocoding
                let context = ModelContext(modelContainer)
                let descriptor = FetchDescriptor<LocationVisit>(
                    predicate: #Predicate { visit in
                        visit.address == nil || visit.placeName == "Location"
                    },
                    sortBy: [SortDescriptor(\.arrivalDate, order: .reverse)]
                )
                
                let pendingVisits = try context.fetch(descriptor)
                print("Found \(pendingVisits.count) visits needing geocoding")
                
                // Process in batches
                let batchSize = 20
                for i in stride(from: 0, to: pendingVisits.count, by: batchSize) {
                    let batch = Array(pendingVisits[i..<min(i + batchSize, pendingVisits.count)])
                    await batchGeocoder.processPendingVisits(batch)
                    
                    // Check if task is about to expire
                    if task.expirationHandler != nil {
                        break
                    }
                }
                
                // Save changes
                try context.save()
                task.setTaskCompleted(success: true)
                
            } catch {
                print("Background geocoding error: \(error)")
                task.setTaskCompleted(success: false)
            }
        }
    }
    
    private func handleCleanupTask(_ task: BGProcessingTask) {
        // Schedule next task
        scheduleCleanupTask()
        
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }
        
        Task {
            do {
                guard let modelContainer = modelContainer else {
                    task.setTaskCompleted(success: false)
                    return
                }
                
                let context = ModelContext(modelContainer)
                
                // Delete old visits (optional - based on user preference)
                let cutoffDate = Date().addingTimeInterval(-365 * 86400) // 1 year
                
                let descriptor = FetchDescriptor<LocationVisit>(
                    predicate: #Predicate { visit in
                        visit.arrivalDate < cutoffDate
                    }
                )
                
                let oldVisits = try context.fetch(descriptor)
                print("Found \(oldVisits.count) visits older than 1 year")
                
                // For now, just log - don't actually delete
                // for visit in oldVisits {
                //     context.delete(visit)
                // }
                
                task.setTaskCompleted(success: true)
                
            } catch {
                print("Background cleanup error: \(error)")
                task.setTaskCompleted(success: false)
            }
        }
    }
}