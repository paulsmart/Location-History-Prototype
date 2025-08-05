//
//  BatteryMonitor.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import UIKit
import Combine

enum BatteryState {
    case unknown
    case unplugged
    case charging
    case full
}

class BatteryMonitor: ObservableObject {
    @Published var batteryLevel: Float = 0
    @Published var batteryState: BatteryState = .unknown
    
    private var timer: Timer?
    private var callback: ((Float, BatteryState) -> Void)?
    
    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        updateBatteryInfo()
        
        // Observe battery state changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(batteryLevelDidChange),
            name: UIDevice.batteryLevelDidChangeNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(batteryStateDidChange),
            name: UIDevice.batteryStateDidChangeNotification,
            object: nil
        )
    }
    
    deinit {
        stopMonitoring()
        NotificationCenter.default.removeObserver(self)
    }
    
    func startMonitoring(callback: @escaping (Float, BatteryState) -> Void) {
        self.callback = callback
        
        // Update immediately
        updateBatteryInfo()
        callback(batteryLevel, batteryState)
        
        // Update periodically
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            self.updateBatteryInfo()
            callback(self.batteryLevel, self.batteryState)
        }
    }
    
    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
        callback = nil
    }
    
    private func updateBatteryInfo() {
        batteryLevel = UIDevice.current.batteryLevel
        
        switch UIDevice.current.batteryState {
        case .unknown:
            batteryState = .unknown
        case .unplugged:
            batteryState = .unplugged
        case .charging:
            batteryState = .charging
        case .full:
            batteryState = .full
        @unknown default:
            batteryState = .unknown
        }
    }
    
    @objc private func batteryLevelDidChange() {
        updateBatteryInfo()
        callback?(batteryLevel, batteryState)
    }
    
    @objc private func batteryStateDidChange() {
        updateBatteryInfo()
        callback?(batteryLevel, batteryState)
    }
    
    // Helper methods
    var isLowBattery: Bool {
        batteryLevel < 0.2 && batteryState == .unplugged
    }
    
    var isCriticalBattery: Bool {
        batteryLevel < 0.1 && batteryState == .unplugged
    }
    
    var batteryPercentage: Int {
        Int(batteryLevel * 100)
    }
}