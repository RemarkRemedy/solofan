//
//  FanControlViewModel.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Fixed bindings and added proper state management
//

import Foundation
import Combine
import SwiftUI
import AppKit

@MainActor
class FanControlViewModel: ObservableObject {
    // Temperature readings
    @Published var cpuTemperature: Double?
    @Published var gpuTemperature: Double?
    
    // Fan data
    @Published var fanSpeeds: [Int] = []
    @Published var fanMinSpeeds: [Int] = []
    @Published var fanMaxSpeeds: [Int] = []
    @Published var numberOfFans: Int = 0
    @Published var currentFanSpeed: Int = 0
    
    // Control state
    @Published var controlMode: ControlMode = .manual
    @Published var manualSpeed: Int = 2000
    @Published var autoBaselineStart: Double = 42.0
    @Published var autoThreshold: Double = 60.0
    @Published var autoBaselineSpeed: Int = 3000
    @Published var autoHighRampDelay: Double = 20.0
    @Published var autoMaxSpeed: Int = 4000
    @Published var autoAggressiveness: Double = 1.5
    @Published var autoTargetSpeed: Int = 0
    @Published var filteredTemperature: Double?
    @Published var autoStateTitle: String = "System"
    @Published var autoStateDetail: String = "macOS controls the fans."
    @Published var autoDelayRemainingSeconds: Int = 0
    
    // Status
    @Published var isMonitoring = false
    @Published var hasAccess = false
    @Published var lastError: String?
    @Published var statusMessage: String = ""
    @Published var launchAtLogin = false
    @Published var lastWriteSuccess = false
    @Published private(set) var activeMonitoringInterval: TimeInterval = UserDefaultsManager.shared.monitoringInterval
    @Published private(set) var currentModelIdentifier: String = ""
    @Published private(set) var currentModelName: String = ""
    @Published private(set) var currentProfileName: String = ""
    @Published private(set) var currentProfileVersion: Int = 1
    @Published private(set) var currentProfileSource: String = ""
    @Published private(set) var isCurrentProfileValidated = false
    @Published private(set) var currentProfileNotes: String = ""
    @Published private(set) var batteryAutoBehavior: BatteryAutoBehavior = UserDefaultsManager.shared.batteryAutoBehavior
    @Published private(set) var recentControllerEvents: [FanController.FanControllerEvent] = []
    
    // Settings
    @Published var statusBarDisplayMode: String = "temperature"
    @Published var enableNotifications = true
    @Published var highTempAlert: Double = 85.0
    @Published var autoSwitchMode = false
    
    // Demo mode
    @Published var isDemoMode = false
    
    private let systemMonitor = SystemMonitor()
    let fanController: FanController
    private var cancellables = Set<AnyCancellable>()
    private var lastWakeHandledAt: Date = .distantPast
    private var lastSleepHandledAt: Date = .distantPast
    private var didTriggerHighTempNotification = false
    @Published private var isPopoverVisible = false
    private var preferredMonitoringInterval: TimeInterval = UserDefaultsManager.shared.monitoringInterval
    private let wakeEventCoalescingWindow: TimeInterval = 5.0
    private let highTempNotificationResetHysteresis: Double = 3.0
    
    init() {
        ModelProfileManager.shared.bootstrapDefaultsIfNeeded()

        let modelProfile = ModelProfileManager.shared.currentProfile()
        self.currentModelIdentifier = modelProfile.identifier
        self.currentModelName = modelProfile.marketingName
        self.currentProfileName = modelProfile.profileName
        self.currentProfileVersion = modelProfile.profileVersion
        self.currentProfileSource = modelProfile.profileSource
        self.isCurrentProfileValidated = modelProfile.isValidated
        self.currentProfileNotes = modelProfile.notes

        self.fanController = FanController(systemMonitor: systemMonitor)
        self.launchAtLogin = LaunchAtLoginManager.shared.isEnabled
        self.isDemoMode = UserDefaults.standard.bool(forKey: "showDemoData")
        
        // Load settings from UserDefaults
        self.statusBarDisplayMode = UserDefaults.standard.string(forKey: "statusBarDisplayMode") ?? "temperature"
        self.enableNotifications = UserDefaults.standard.object(forKey: "enableNotifications") as? Bool ?? true
        self.highTempAlert = UserDefaults.standard.double(forKey: "highTempAlert") > 0 ? UserDefaults.standard.double(forKey: "highTempAlert") : 85.0
        self.autoSwitchMode = UserDefaults.standard.object(forKey: "autoSwitchMode") as? Bool ?? false
        
        setupBindings()
        setupSettingsObservers()
        setupAdaptiveMonitoringPolicy()
        setupSleepWakeNotifications()
    }

    private func setupSettingsObservers() {
        let hottestTemperaturePublisher = Publishers.CombineLatest($cpuTemperature, $gpuTemperature)
            .map { cpuTemp, gpuTemp in
                max(cpuTemp ?? 0, gpuTemp ?? 0)
            }
            .removeDuplicates()
            .share()

        Publishers.CombineLatest3(
            hottestTemperaturePublisher,
            $enableNotifications.removeDuplicates(),
            $highTempAlert.removeDuplicates()
        )
        .sink { [weak self] hottest, notificationsEnabled, threshold in
            self?.handleHighTemperatureNotification(
                hottest: hottest,
                notificationsEnabled: notificationsEnabled,
                threshold: threshold
            )
        }
        .store(in: &cancellables)

        Publishers.CombineLatest3(
            hottestTemperaturePublisher,
            $autoSwitchMode.removeDuplicates(),
            $highTempAlert.removeDuplicates()
        )
        .sink { [weak self] hottest, autoSwitchEnabled, threshold in
            guard let self = self else { return }
            guard autoSwitchEnabled, hottest > threshold, self.controlMode != .automatic else { return }

            print("Switching to auto fan control due to high temperature: \(hottest)°C")
            self.setControlMode(.automatic)
        }
        .store(in: &cancellables)
    }

    private func setupAdaptiveMonitoringPolicy() {
        let hottestTemperaturePublisher = Publishers.CombineLatest($cpuTemperature, $gpuTemperature)
            .map { cpuTemp, gpuTemp in
                max(cpuTemp ?? 0, gpuTemp ?? 0)
            }
            .removeDuplicates()

        let powerSourcePublisher = BatteryMonitor.shared.$batteryInfo
            .map(\.isPluggedIn)
            .removeDuplicates()

        Publishers.CombineLatest4(
            $controlMode.removeDuplicates(),
            hottestTemperaturePublisher,
            powerSourcePublisher,
            $isPopoverVisible.removeDuplicates()
        )
        .map { [weak self] controlMode, hottest, isPluggedIn, isPopoverVisible in
            self?.adaptiveMonitoringInterval(
                controlMode: controlMode,
                hottestTemperature: hottest,
                isPluggedIn: isPluggedIn,
                isPopoverVisible: isPopoverVisible
            ) ?? UserDefaultsManager.shared.monitoringInterval
        }
        .removeDuplicates()
        .sink { [weak self] interval in
            self?.applyAdaptiveMonitoringInterval(interval)
        }
        .store(in: &cancellables)
    }

    private func adaptiveMonitoringInterval(
        controlMode: ControlMode,
        hottestTemperature: Double,
        isPluggedIn: Bool,
        isPopoverVisible: Bool
    ) -> TimeInterval {
        if controlMode == .automatic {
            return 2.0
        }

        if isPopoverVisible {
            return min(preferredMonitoringInterval, 2.0)
        }

        if hottestTemperature >= 75 {
            return min(preferredMonitoringInterval, 2.0)
        }

        if hottestTemperature >= 60 {
            return max(preferredMonitoringInterval, 3.0)
        }

        if hottestTemperature >= 45 {
            return max(preferredMonitoringInterval, isPluggedIn ? 4.0 : 4.5)
        }

        return max(preferredMonitoringInterval, isPluggedIn ? 4.5 : 5.0)
    }

    private func applyAdaptiveMonitoringInterval(_ interval: TimeInterval) {
        guard abs(activeMonitoringInterval - interval) > 0.001 else { return }

        activeMonitoringInterval = interval
        systemMonitor.setMonitoringInterval(interval)
    }

    private func handleHighTemperatureNotification(hottest: Double, notificationsEnabled: Bool, threshold: Double) {
        guard notificationsEnabled else {
            didTriggerHighTempNotification = false
            return
        }

        if hottest >= threshold {
            guard !didTriggerHighTempNotification else { return }
            didTriggerHighTempNotification = true
            showHighTempNotification(hottest)
            return
        }

        if hottest <= threshold - highTempNotificationResetHysteresis {
            didTriggerHighTempNotification = false
        }
    }
    
    private func showHighTempNotification(_ temperature: Double) {
        NotificationManager.shared.deliverHighTemperatureAlert(temperature)
    }
    
    private func setupBindings() {
        // System monitor bindings
        systemMonitor.$cpuTemperature
            .receive(on: DispatchQueue.main)
            .assign(to: &$cpuTemperature)
        
        systemMonitor.$gpuTemperature
            .receive(on: DispatchQueue.main)
            .assign(to: &$gpuTemperature)
        
        systemMonitor.$fanSpeeds
            .receive(on: DispatchQueue.main)
            .assign(to: &$fanSpeeds)
        
        systemMonitor.$fanMinSpeeds
            .receive(on: DispatchQueue.main)
            .assign(to: &$fanMinSpeeds)
        
        systemMonitor.$fanMaxSpeeds
            .receive(on: DispatchQueue.main)
            .assign(to: &$fanMaxSpeeds)
        
        systemMonitor.$numberOfFans
            .receive(on: DispatchQueue.main)
            .assign(to: &$numberOfFans)
        
        systemMonitor.$isMonitoring
            .receive(on: DispatchQueue.main)
            .assign(to: &$isMonitoring)
        
        systemMonitor.$hasAccess
            .receive(on: DispatchQueue.main)
            .assign(to: &$hasAccess)
        
        systemMonitor.$lastError
            .receive(on: DispatchQueue.main)
            .assign(to: &$lastError)
        
        // Fan controller bindings
        fanController.$mode
            .receive(on: DispatchQueue.main)
            .assign(to: &$controlMode)
        
        fanController.$manualSpeed
            .receive(on: DispatchQueue.main)
            .assign(to: &$manualSpeed)

        fanController.$autoBaselineStart
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoBaselineStart)
        
        fanController.$autoThreshold
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoThreshold)

        fanController.$autoBaselineSpeed
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoBaselineSpeed)

        fanController.$autoHighRampDelay
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoHighRampDelay)
        
        fanController.$autoMaxSpeed
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoMaxSpeed)
        
        fanController.$autoAggressiveness
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoAggressiveness)

        fanController.$autoTargetSpeed
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoTargetSpeed)

        fanController.$filteredTemperature
            .receive(on: DispatchQueue.main)
            .assign(to: &$filteredTemperature)

        fanController.$autoStateTitle
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoStateTitle)

        fanController.$autoStateDetail
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoStateDetail)

        fanController.$autoDelayRemainingSeconds
            .receive(on: DispatchQueue.main)
            .assign(to: &$autoDelayRemainingSeconds)

        fanController.$batteryAutoBehavior
            .receive(on: DispatchQueue.main)
            .assign(to: &$batteryAutoBehavior)

        fanController.$recentEvents
            .receive(on: DispatchQueue.main)
            .assign(to: &$recentControllerEvents)
        
        fanController.$statusMessage
            .receive(on: DispatchQueue.main)
            .assign(to: &$statusMessage)
        
        fanController.$lastWriteSuccess
            .receive(on: DispatchQueue.main)
            .assign(to: &$lastWriteSuccess)
        
        // Current fan speed from first fan
        $fanSpeeds
            .map { $0.first ?? 0 }
            .assign(to: &$currentFanSpeed)
    }
    
    // MARK: - Monitoring Control
    
    private func setupSleepWakeNotifications() {
        // Register for sleep notification
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        
        // Register for wake notification
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        
        // Register for screen lock notification (screen saver/display sleep)
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        
        // Register for screen wake notification
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
        
        // Register for session unlock notification (user logged back in)
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )
        
        // Also register for session active notification
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil
        )
    }
    
    private func removeSleepWakeNotifications() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func tearDown() {
        removeSleepWakeNotifications()
        DistributedNotificationCenter.default().removeObserver(self)
        stopMonitoring()
    }
    
    @objc private func systemWillSleep() {
        let now = Date()
        guard now.timeIntervalSince(lastSleepHandledAt) > wakeEventCoalescingWindow else { return }
        lastSleepHandledAt = now
        fanController.stopAutoControl()
    }
    
    @objc private func systemDidWake() {
        let now = Date()
        guard now.timeIntervalSince(lastWakeHandledAt) > wakeEventCoalescingWindow else { return }
        lastWakeHandledAt = now
        fanController.reapplySettings()
    }
    
    // MARK: - Monitoring Control
    
    func startMonitoring() {
        systemMonitor.startMonitoring()
    }
    
    func stopMonitoring() {
        systemMonitor.stopMonitoring()
    }

    func setMonitoringInterval(_ interval: TimeInterval) {
        let clampedInterval = min(max(interval, 0.5), 5.0)
        UserDefaults.standard.set(clampedInterval, forKey: "monitoringInterval")
        preferredMonitoringInterval = clampedInterval
        applyAdaptiveMonitoringInterval(
            adaptiveMonitoringInterval(
                controlMode: controlMode,
                hottestTemperature: getMaxTemperature(),
                isPluggedIn: BatteryMonitor.shared.batteryInfo.isPluggedIn,
                isPopoverVisible: isPopoverVisible
            )
        )
    }

    func setPopoverVisibility(_ isVisible: Bool) {
        guard isPopoverVisible != isVisible else { return }
        isPopoverVisible = isVisible
        systemMonitor.setPreferFreshTelemetry(isVisible)
        if isVisible {
            refreshVisibleReadings()
        }
        applyAdaptiveMonitoringInterval(
            adaptiveMonitoringInterval(
                controlMode: controlMode,
                hottestTemperature: getMaxTemperature(),
                isPluggedIn: BatteryMonitor.shared.batteryInfo.isPluggedIn,
                isPopoverVisible: isVisible
            )
        )
    }

    func refreshVisibleReadings() {
        systemMonitor.refreshReadings()
        BatteryMonitor.shared.updateBatteryInfo()
    }
    
    // MARK: - Fan Control
    
    func setManualSpeed(_ speed: Int) {
        fanController.setManualSpeed(speed)
    }
    
    func setControlMode(_ mode: ControlMode) {
        fanController.setMode(mode)
    }
    
    func resetToSystemControl() {
        fanController.resetToSystemControl()
    }
    
    func setAutoThreshold(_ threshold: Double) {
        fanController.setAutoThreshold(threshold)
    }

    func setAutoBaselineStart(_ temperature: Double) {
        fanController.setAutoBaselineStart(temperature)
    }

    func setAutoBaselineSpeed(_ speed: Int) {
        fanController.setAutoBaselineSpeed(speed)
    }

    func setAutoHighRampDelay(_ delay: Double) {
        fanController.setAutoHighRampDelay(delay)
    }
    
    func setAutoMaxSpeed(_ speed: Int) {
        fanController.setAutoMaxSpeed(speed)
    }
    
    func setAutoAggressiveness(_ value: Double) {
        fanController.setAutoAggressiveness(value)
    }

    func setBatteryAutoBehavior(_ behavior: BatteryAutoBehavior) {
        fanController.setBatteryAutoBehavior(behavior)
    }

    func reapplyModelProfileDefaults() {
        let profile = ModelProfileManager.shared.forceApplyCurrentProfile()
        currentModelIdentifier = profile.identifier
        currentModelName = profile.marketingName
        currentProfileName = profile.profileName
        currentProfileVersion = profile.profileVersion
        currentProfileSource = profile.profileSource
        isCurrentProfileValidated = profile.isValidated
        currentProfileNotes = profile.notes
        fanController.reloadSettingsFromDefaults()
        statusMessage = "Reapplied \(profile.profileName) defaults."
    }

    func exportDiagnostics() -> URL? {
        do {
            let url = try DiagnosticsExporter.shared.exportDiagnostics(buildDiagnosticsSnapshot())
            NSWorkspace.shared.activateFileViewerSelecting([url])
            statusMessage = "Exported diagnostics to \(url.lastPathComponent)"
            return url
        } catch {
            statusMessage = "Failed to export diagnostics"
            lastError = error.localizedDescription
            return nil
        }
    }

    func exportControllerEvents() -> URL? {
        do {
            let url = try DiagnosticsExporter.shared.exportControllerEvents(recentControllerEvents)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            statusMessage = "Exported controller events to \(url.lastPathComponent)"
            return url
        } catch {
            statusMessage = "Failed to export controller events"
            lastError = error.localizedDescription
            return nil
        }
    }
    
    // MARK: - Access Control
    
    func checkAccess() -> Bool {
        return systemMonitor.checkAccess()
    }
    
    func requestPermissions() {
        // Safe build uses the bundled helper only.
        PermissionsManager.shared.checkInstallation()
    }
    
    // MARK: - Demo Mode
    
    func toggleDemoMode() {
        isDemoMode.toggle()
        UserDefaults.standard.set(isDemoMode, forKey: "showDemoData")
        
        // Restart monitoring to apply demo mode
        stopMonitoring()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.startMonitoring()
        }
    }
    
    // MARK: - Helper Functions
    
    func getMaxTemperature() -> Double {
        return max(cpuTemperature ?? 0, gpuTemperature ?? 0)
    }
    
    func getTemperatureColor() -> Color {
        let maxTemp = getMaxTemperature()
        if maxTemp <= 0 {
            return .gray
        } else if maxTemp < 50 {
            return .blue
        } else if maxTemp < 70 {
            return .yellow
        } else if maxTemp < 85 {
            return .orange
        } else {
            return .red
        }
    }
    
    func getTemperatureStatus() -> String {
        let maxTemp = getMaxTemperature()
        if maxTemp <= 0 {
            return "No data"
        } else if maxTemp < 50 {
            return "Cool"
        } else if maxTemp < 70 {
            return "Normal"
        } else if maxTemp < 85 {
            return "Warm"
        } else {
            return "Hot!"
        }
    }
    
    func getFanSpeedPercent() -> Double {
        guard numberOfFans > 0,
              let minSpeed = fanMinSpeeds.first,
              let maxSpeed = fanMaxSpeeds.first,
              maxSpeed > minSpeed,
              currentFanSpeed >= 0 else {
            return 0
        }
        
        let range = Double(maxSpeed - minSpeed)
        guard range > 0 else { return 0 }
        
        let current = Double(max(0, currentFanSpeed - minSpeed))
        let percent = current / range
        
        // Ensure we return a valid percentage
        if percent.isNaN || percent.isInfinite {
            return 0
        }
        return min(1.0, max(0.0, percent))
    }

    private func buildDiagnosticsSnapshot() -> DiagnosticsSnapshot {
        let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        let batteryInfo = BatteryMonitor.shared.batteryInfo
        let batterySummary = [
            "is_plugged_in: \(batteryInfo.isPluggedIn)",
            "is_charging: \(batteryInfo.isCharging)",
            "percentage: \(batteryInfo.percentage)",
            "condition: \(batteryInfo.condition)",
            "cycle_count: \(batteryInfo.cycleCount)",
            "health_percent: \(batteryInfo.health)",
            "power_watts: \(batteryInfo.powerWatts.map { String(format: "%.1f", $0) } ?? "n/a")"
        ].joined(separator: "\n")

        return DiagnosticsSnapshot(
            generatedAt: Date(),
            appVersion: bundleVersion,
            modelIdentifier: currentModelIdentifier,
            modelName: currentModelName,
            profileName: currentProfileName,
            profileVersion: currentProfileVersion,
            profileSource: currentProfileSource,
            profileNotes: currentProfileNotes,
            profileValidated: isCurrentProfileValidated,
            helperInstalled: PermissionsManager.shared.isHelperInstalled,
            trustedHelperInstalled: PermissionsManager.shared.isTrustedHelperInstalled,
            trustedHelperNeedsUpdate: PermissionsManager.shared.trustedHelperNeedsUpdate,
            controlMode: controlMode.rawValue,
            batteryAutoBehavior: batteryAutoBehavior.rawValue,
            activeMonitoringInterval: activeMonitoringInterval,
            cpuTemperature: cpuTemperature,
            gpuTemperature: gpuTemperature,
            filteredTemperature: filteredTemperature,
            fanSpeeds: fanSpeeds,
            fanMinSpeeds: fanMinSpeeds,
            fanMaxSpeeds: fanMaxSpeeds,
            currentFanSpeed: currentFanSpeed,
            autoTargetSpeed: autoTargetSpeed,
            autoStateTitle: autoStateTitle,
            autoStateDetail: autoStateDetail,
            autoDelayRemainingSeconds: autoDelayRemainingSeconds,
            autoBaselineStart: autoBaselineStart,
            autoThreshold: autoThreshold,
            autoBaselineSpeed: autoBaselineSpeed,
            autoHighRampDelay: autoHighRampDelay,
            autoMaxSpeed: autoMaxSpeed,
            autoAggressiveness: autoAggressiveness,
            batterySummary: batterySummary,
            statusMessage: statusMessage,
            lastError: lastError,
            recentEvents: recentControllerEvents
        )
    }
}
