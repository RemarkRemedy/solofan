//
//  UserDefaultsManager.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//

import Foundation

enum BatteryAutoBehavior: String, CaseIterable, Identifiable {
    case sameAsPluggedIn
    case quieter
    case cooler

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sameAsPluggedIn:
            return "Same"
        case .quieter:
            return "Quieter"
        case .cooler:
            return "Cooler"
        }
    }

    var summary: String {
        switch self {
        case .sameAsPluggedIn:
            return "Use the same Auto curve on battery and AC power."
        case .quieter:
            return "Bias Auto mode toward less noise and fewer aggressive fan jumps on battery."
        case .cooler:
            return "Bias Auto mode toward lower temperatures even on battery."
        }
    }

    static var inlineExplanation: String {
        "Same keeps the AC tuning. Quieter uses gentler battery ramping. Cooler favors lower temperatures on battery."
    }

    static var detailedExplanation: String {
        "These adjustments only apply on battery. Same keeps your normal Auto tuning. Quieter raises Baseline Start and High Ramp Threshold by 2C, lowers Baseline RPM by 300, adds 6s of Burst Hold, lowers Auto Max RPM by 500, and reduces aggressiveness by 0.2. Cooler lowers Baseline Start and Threshold by 2C, raises Baseline RPM by 300, shortens Burst Hold by 4s, raises Auto Max RPM by 300, and increases aggressiveness by 0.2."
    }
}

class UserDefaultsManager {
    static let shared = UserDefaultsManager()
    
    private let defaults = UserDefaults.standard
    
    private init() {}
    
    // MARK: - Fan Control Settings
    
    var controlMode: ControlMode {
        get {
            if let mode = defaults.string(forKey: "fanControlMode"),
               let controlMode = ControlMode(rawValue: mode) {
                return controlMode
            }
            return .system
        }
        set {
            defaults.set(newValue.rawValue, forKey: "fanControlMode")
        }
    }
    
    var manualFanSpeed: Int {
        get {
            let speed = defaults.integer(forKey: "manualFanSpeed")
            return speed > 0 ? speed : 2000
        }
        set {
            defaults.set(newValue, forKey: "manualFanSpeed")
        }
    }

    var autoBaselineStart: Double {
        get {
            let baseline = defaults.double(forKey: "autoBaselineStart")
            return baseline > 0 ? baseline : 42.0
        }
        set {
            defaults.set(newValue, forKey: "autoBaselineStart")
        }
    }
    
    var autoThreshold: Double {
        get {
            let threshold = defaults.double(forKey: "autoThreshold")
            return threshold > 0 ? threshold : 50.0
        }
        set {
            defaults.set(newValue, forKey: "autoThreshold")
        }
    }

    var autoBaselineSpeed: Int {
        get {
            let speed = defaults.integer(forKey: "autoBaselineSpeed")
            return speed > 0 ? speed : 3000
        }
        set {
            defaults.set(newValue, forKey: "autoBaselineSpeed")
        }
    }

    var autoHighRampDelay: Double {
        get {
            let delay = defaults.double(forKey: "autoHighRampDelay")
            return delay >= 0 ? delay : 20.0
        }
        set {
            defaults.set(newValue, forKey: "autoHighRampDelay")
        }
    }
    
    var autoMaxSpeed: Int {
        get {
            let speed = defaults.integer(forKey: "autoMaxSpeed")
            return speed > 0 ? speed : 4000
        }
        set {
            defaults.set(newValue, forKey: "autoMaxSpeed")
        }
    }
    
    // MARK: - Launch at Login
    
    var launchAtLogin: Bool {
        get {
            return defaults.bool(forKey: "launchAtLogin")
        }
        set {
            defaults.set(newValue, forKey: "launchAtLogin")
        }
    }
    
    // MARK: - Temperature Units
    
    var useCelsius: Bool {
        get {
            return defaults.object(forKey: "useCelsius") as? Bool ?? true
        }
        set {
            defaults.set(newValue, forKey: "useCelsius")
        }
    }
    
    // MARK: - Monitoring Settings
    
    var monitoringInterval: TimeInterval {
        get {
            let interval = defaults.double(forKey: "monitoringInterval")
            return interval > 0 ? interval : 2.0
        }
        set {
            defaults.set(newValue, forKey: "monitoringInterval")
        }
    }
    
    // MARK: - UI Settings
    
    var statusBarDisplayMode: String {
        get {
            return defaults.string(forKey: "statusBarDisplayMode") ?? "temperature"
        }
        set {
            defaults.set(newValue, forKey: "statusBarDisplayMode")
        }
    }
    
    var enableNotifications: Bool {
        get {
            return defaults.object(forKey: "enableNotifications") as? Bool ?? true
        }
        set {
            defaults.set(newValue, forKey: "enableNotifications")
        }
    }
    
    var highTempAlert: Double {
        get {
            let temp = defaults.double(forKey: "highTempAlert")
            return temp > 0 ? temp : 85.0
        }
        set {
            defaults.set(newValue, forKey: "highTempAlert")
        }
    }
    
    var autoSwitchMode: Bool {
        get {
            return defaults.object(forKey: "autoSwitchMode") as? Bool ?? false
        }
        set {
            defaults.set(newValue, forKey: "autoSwitchMode")
        }
    }

    var batteryAutoBehavior: BatteryAutoBehavior {
        get {
            guard
                let rawValue = defaults.string(forKey: "batteryAutoBehavior"),
                let behavior = BatteryAutoBehavior(rawValue: rawValue)
            else {
                return .sameAsPluggedIn
            }
            return behavior
        }
        set {
            defaults.set(newValue.rawValue, forKey: "batteryAutoBehavior")
        }
    }
    
    // MARK: - Helper Methods
    
    func resetToDefaults() {
        defaults.removeObject(forKey: "fanControlMode")
        defaults.removeObject(forKey: "manualFanSpeed")
        defaults.removeObject(forKey: "autoBaselineStart")
        defaults.removeObject(forKey: "autoThreshold")
        defaults.removeObject(forKey: "autoBaselineSpeed")
        defaults.removeObject(forKey: "autoHighRampDelay")
        defaults.removeObject(forKey: "autoMaxSpeed")
        defaults.removeObject(forKey: "launchAtLogin")
        defaults.removeObject(forKey: "useCelsius")
        defaults.removeObject(forKey: "monitoringInterval")
        defaults.removeObject(forKey: "statusBarDisplayMode")
        defaults.removeObject(forKey: "enableNotifications")
        defaults.removeObject(forKey: "highTempAlert")
        defaults.removeObject(forKey: "autoSwitchMode")
        defaults.removeObject(forKey: "batteryAutoBehavior")
    }
}
