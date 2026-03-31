//
//  FanController.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Safe fan control: bundled helper only, no persistent elevation
//

import Foundation
import Combine
import IOKit

enum ControlMode: String, CaseIterable {
    case manual
    case automatic
    case system
}

private struct HelperRunResult {
    let success: Bool
    let output: String
}

class FanController: ObservableObject {
    @Published var mode: ControlMode = .manual
    @Published var manualSpeed: Int = 2000
    @Published var autoBaselineStart: Double = 42.0
    @Published var autoThreshold: Double = 50.0
    @Published var autoBaselineSpeed: Int = 3000
    @Published var autoHighRampDelay: Double = 20.0
    @Published var autoMaxSpeed: Int = 6500
    @Published var autoAggressiveness: Double = 1.5  // Lower is gentler, higher ramps earlier and harder
    @Published var autoTargetSpeed: Int = 0
    @Published var filteredTemperature: Double?
    @Published var autoStateTitle: String = "System"
    @Published var autoStateDetail: String = "macOS controls the fans."
    @Published var autoDelayRemainingSeconds: Int = 0
    @Published var batteryAutoBehavior: BatteryAutoBehavior = .sameAsPluggedIn
    @Published var isControlEnabled = false
    @Published var lastWriteSuccess = false
    @Published var statusMessage: String = ""
    @Published var lastAppliedSpeed: Int = 0  // Track what we last applied
    @Published private(set) var recentEvents: [FanControllerEvent] = []
    
    private weak var systemMonitor: SystemMonitor?
    private var autoControlTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastAutoWriteAt: Date = .distantPast
    private var lastAutoWriteTemperature: Double?
    private var highRampEligibleSince: Date?
    private var resumeSequence: Int = 0
    private let maxEventCount = 60
    
    let minSpeed = 1000
    let maxSpeed = 6500
    private let autoControlInterval: TimeInterval = 2.0
    private let autoMinimumWriteInterval: TimeInterval = 2.0
    private let autoTemperatureHysteresis: Double = 4.0
    private let autoMinimumRPMDelta: Int = 200
    private let autoEMAAlpha: Double = 0.45
    private let emergencyTemperature: Double = 95.0
    
    private var smcHelperURL: URL? {
        let permissions = PermissionsManager.shared
        if permissions.isTrustedHelperInstalled {
            return permissions.trustedHelperURL
        }
        return permissions.bundledHelperURL
    }
    
    init(systemMonitor: SystemMonitor) {
        self.systemMonitor = systemMonitor
        loadSettings()

        Publishers.CombineLatest(
            PermissionsManager.shared.$isTrustedHelperInstalled.removeDuplicates(),
            PermissionsManager.shared.$trustedHelperNeedsUpdate.removeDuplicates()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] isTrustedInstalled, needsUpdate in
            self?.handlePermissionStateChange(
                isTrustedInstalled: isTrustedInstalled,
                needsUpdate: needsUpdate
            )
        }
        .store(in: &cancellables)
        
        // Observe fan detection and apply settings when ready
        systemMonitor.$numberOfFans
            .receive(on: DispatchQueue.main)
            .filter { $0 > 0 }
            .first()
            .sink { [weak self] _ in
                print("FanController: Fans detected, applying initial settings")
                self?.applyInitialSettings()
            }
            .store(in: &cancellables)
    }
    
    deinit {
        stopAutoControl()
    }
    
    private struct AutoDecision {
        let target: Int
        let state: String
        let detail: String
        let delayRemainingSeconds: Int
    }

    struct AutoTuning {
        let baselineStart: Double
        let threshold: Double
        let baselineSpeed: Int
        let highRampDelay: Double
        let maxSpeed: Int
        let aggressiveness: Double
    }

    struct FanControllerEvent: Identifiable, Equatable {
        let id = UUID()
        let timestamp: Date
        let category: String
        let message: String
    }

    private func applyInitialSettings() {
        print("FanController: Applying initial settings - mode: \(mode)")
        logEvent("startup", "Applying initial settings for mode \(mode.rawValue)")
        resetAutoState()

        if mode == .automatic {
            guard canRunAppManagedAuto() else {
                statusMessage = autoUnavailableMessage()
                updateAutoState(title: "Unavailable", detail: autoUnavailableMessage())
                return
            }
            statusMessage = "Auto control active"
            updateAutoState(title: "Starting", detail: "Waiting for the first temperature sample.")
            startAutoControl()
            return
        }

        if mode == .system {
            isControlEnabled = false
            statusMessage = "System fan control active"
            updateAutoState(title: "System", detail: "macOS controls the fans.")
            return
        }

        isControlEnabled = false
        statusMessage = "Manual control selected. Move the slider to apply a speed."
        updateAutoState(title: "Manual", detail: "Move the slider to apply a fixed RPM.")
    }
    
    func reapplySettings() {
        resumeSequence += 1
        let currentResumeSequence = resumeSequence
        logEvent("wake", "Reapplying settings after wake")
        stopAutoControl()
        resetAutoState()
        restoreAutomaticControl()

        guard mode == .automatic, canRunAppManagedAuto() else {
            isControlEnabled = false
            if mode == .manual {
                statusMessage = "Wake detected. System fan control active. Move the slider to reapply manual speed."
                updateAutoState(title: "Manual", detail: "Wake returned fan control to macOS until you move the slider again.")
            } else {
                statusMessage = "Wake detected. System fan control active."
                updateAutoState(title: "System", detail: "Wake returned fan control to macOS.")
            }
            return
        }

        statusMessage = "Wake detected. Resuming auto control."
        updateAutoState(title: "Resuming", detail: "Re-establishing app-managed auto control after wake.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            guard let self, self.mode == .automatic, self.resumeSequence == currentResumeSequence else { return }
            self.startAutoControl()
        }
    }
    
    func setManualSpeed(_ speed: Int) {
        guard mode == .manual else { return }
        
        let clampedSpeed = max(minSpeed, min(maxSpeed, speed))
        manualSpeed = clampedSpeed
        
        _ = applyFanSpeed(clampedSpeed, successMessage: "Fan target speed set to \(clampedSpeed) RPM")
        logEvent("manual", "Requested manual target \(clampedSpeed) RPM")
        
        saveSettings() // Save immediately for UI responsiveness
    }
    
    func setMode(_ newMode: ControlMode) {
        logEvent("mode", "Switching mode from \(mode.rawValue) to \(newMode.rawValue)")
        mode = newMode
        
        if newMode == .automatic {
            resetAutoState()
            guard canRunAppManagedAuto() else {
                restoreAutomaticControl()
                statusMessage = autoUnavailableMessage()
                lastWriteSuccess = false
                updateAutoState(title: "Unavailable", detail: autoUnavailableMessage())
                saveSettings()
                return
            }
            statusMessage = "Auto control active"
            updateAutoState(title: "Starting", detail: "Waiting for the first temperature sample.")
            startAutoControl()
        } else if newMode == .system {
            stopAutoControl()
            resetAutoState()
            restoreAutomaticControl()
            statusMessage = "System fan control active"
            updateAutoState(title: "System", detail: "macOS controls the fans.")
        } else {
            stopAutoControl()
            resetAutoState()
            enableManualMode()
            statusMessage = "Manual control selected. Move the slider to apply a speed."
            updateAutoState(title: "Manual", detail: "Move the slider to apply a fixed RPM.")
        }
        
        saveSettings()
    }
    
    private func enableManualMode() {
        guard systemMonitor != nil else {
            statusMessage = "No system monitor available"
            return
        }
        statusMessage = "Manual control selected"
        print("Fan Control: Manual control selected")
    }
    
    func restoreAutomaticControl() {
        guard let monitor = systemMonitor else { return }
        guard monitor.numberOfFans > 0 else { return }

        let result = runSmcHelper(args: ["autoall"])

        if result.success {
            isControlEnabled = false
            lastAppliedSpeed = 0
            autoTargetSpeed = 0
            statusMessage = "System fan control restored"
            lastWriteSuccess = true
            logEvent("helper", "Returned fan control to macOS")
            print("Fan Control: Automatic mode restored")
        } else {
            statusMessage = helperFailureMessage(from: result.output, fallback: "Failed to restore system fan control")
            lastWriteSuccess = false
            logEvent("helper", "Failed to return fan control to macOS: \(statusMessage)")
            print("Fan Control: Failed to restore auto mode")
        }
    }
    
    @discardableResult
    private func applyFanSpeed(_ speed: Int, successMessage: String? = nil) -> Bool {
        guard let monitor = systemMonitor else {
            statusMessage = "No system monitor"
            lastWriteSuccess = false
            return false
        }
        
        guard monitor.numberOfFans > 0 else {
            statusMessage = "No fans detected"
            lastWriteSuccess = false
            return false
        }

        let result = runSmcHelper(args: ["setall", String(speed)])

        if result.success {
            if let successMessage {
                statusMessage = successMessage
            }
            isControlEnabled = true
            lastAppliedSpeed = speed
            lastWriteSuccess = true
            logEvent("helper", "Applied fan target \(speed) RPM")
            print("Fan Control: Set all fans target = \(speed) RPM")
            return true
        } else {
            statusMessage = helperFailureMessage(
                from: result.output,
                fallback: "Failed to set fan speed"
            )
            lastWriteSuccess = false
            logEvent("helper", "Failed to apply fan target \(speed) RPM: \(statusMessage)")
            return false
        }
    }

    private func runSmcHelper(args: [String]) -> HelperRunResult {
        guard let helperURL = smcHelperURL else {
            statusMessage = "Bundled smc-helper is missing"
            print("Error: bundled smc-helper not found")
            return HelperRunResult(success: false, output: "Bundled smc-helper is missing")
        }
        guard FileManager.default.fileExists(atPath: helperURL.path) else {
            statusMessage = "Bundled smc-helper is missing"
            print("Error: \(helperURL.path) not found")
            return HelperRunResult(success: false, output: "Bundled smc-helper is missing")
        }

        if PermissionsManager.shared.isTrustedHelperInstalled {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
            task.arguments = ["-n", helperURL.path] + args
            task.environment = ["LANG": "C"]
            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            task.standardOutput = stdoutPipe
            task.standardError = stderrPipe

            do {
                try task.run()
                task.waitUntilExit()
                let output = combinedOutput(stdoutPipe: stdoutPipe, stderrPipe: stderrPipe)
                if task.terminationStatus == 0 {
                    return HelperRunResult(success: true, output: output)
                }
                return HelperRunResult(success: false, output: output)
            } catch {
                print("Fan Control: sudo -n failed: \(error)")
            }
        }

        let fullCommand = ([shellEscape(helperURL.path)] + args.map(shellEscape)).joined(separator: " ")
        return runPrivilegedShellCommand(fullCommand)
    }

    private func runPrivilegedShellCommand(_ command: String) -> HelperRunResult {
        let scriptSource = "do shell script \(appleScriptString(command)) with administrator privileges"
        var error: NSDictionary?
        if let scriptObject = NSAppleScript(source: scriptSource) {
            let result = scriptObject.executeAndReturnError(&error)
            if let error = error {
                let errorMsg = error["NSAppleScriptErrorMessage"] as? String ?? "Unknown error"
                print("Fan Control: authorization failed: \(errorMsg)")
                if errorMsg.localizedCaseInsensitiveContains("cancel") {
                    self.statusMessage = "Authentication canceled"
                }
                return HelperRunResult(success: false, output: errorMsg)
            }
            return HelperRunResult(success: true, output: result.stringValue ?? "")
        }
        return HelperRunResult(success: false, output: "Failed to create authorization script")
    }
    
    func startAutoControl() {
        stopAutoControl()
        guard mode == .automatic else { return }
        logEvent("auto", "Starting app-managed auto control")
        
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            // Run immediately
            self.updateAutoControl()
            
            self.autoControlTimer = Timer.scheduledTimer(withTimeInterval: self.autoControlInterval, repeats: true) { [weak self] _ in
                self?.updateAutoControl()
            }
            RunLoop.current.add(self.autoControlTimer!, forMode: .common)
        }
    }
    
    func stopAutoControl() {
        autoControlTimer?.invalidate()
        autoControlTimer = nil
    }
    
    private func updateAutoControl() {
        guard mode == .automatic else { return }
        guard let monitor = systemMonitor else {
            fallbackToSystemControl(reason: "Auto control stopped because the monitor is unavailable.")
            return
        }
        guard canRunAppManagedAuto() else {
            stopAutoControl()
            statusMessage = autoUnavailableMessage()
            lastWriteSuccess = false
            updateAutoState(title: "Unavailable", detail: autoUnavailableMessage())
            logEvent("auto", "Auto control unavailable: \(statusMessage)")
            return
        }
        guard let rawTemperature = hottestTemperature() else {
            fallbackToSystemControl(reason: "Auto control returned fan control to macOS because temperature sensors are unavailable.")
            return
        }

        let filtered = smoothedTemperature(from: rawTemperature)
        let now = Date()
        let decision = autoDecision(for: filtered, monitor: monitor, now: now)
        let target = decision.target
        autoTargetSpeed = target

        let baselineSpeed = lastAppliedSpeed > 0 ? lastAppliedSpeed : (monitor.fanSpeeds.first ?? target)
        let speedDelta = target - baselineSpeed

        if abs(speedDelta) < autoMinimumRPMDelta {
            updateAutoState(title: decision.state, detail: decision.detail, delayRemainingSeconds: decision.delayRemainingSeconds)
            statusMessage = autoStatusMessage(temp: filtered, target: target, state: decision.state)
            return
        }

        if speedDelta < 0,
           let lastTemp = lastAutoWriteTemperature,
           filtered > lastTemp - autoTemperatureHysteresis {
            updateAutoState(title: "Cooling Hold", detail: "Holding RPM briefly to avoid fan hunting during cooldown.")
            statusMessage = autoStatusMessage(temp: filtered, target: target, state: "Cooling Hold")
            return
        }

        if now.timeIntervalSince(lastAutoWriteAt) < autoMinimumWriteInterval {
            updateAutoState(title: "Settling", detail: "Waiting for the last fan write to settle before sending another update.")
            statusMessage = autoStatusMessage(temp: filtered, target: target, state: "Settling")
            return
        }

        let success = applyFanSpeed(target)
        if success {
            lastAutoWriteAt = now
            lastAutoWriteTemperature = filtered
            updateAutoState(title: decision.state, detail: decision.detail, delayRemainingSeconds: decision.delayRemainingSeconds)
            statusMessage = autoStatusMessage(temp: filtered, target: target, state: decision.state)
            logEvent("auto", "State \(decision.state) at \(String(format: "%.1f", filtered))C -> \(target) RPM")
            return
        }

        fallbackToSystemControl(reason: "Auto control failed. Returned fan control to macOS.")
    }
    
    private func loadSettings() {
        let defaults = UserDefaults.standard
        if let storedMode = defaults.string(forKey: "fanControlMode"),
           let savedMode = ControlMode(rawValue: storedMode) {
            mode = savedMode
        } else {
            mode = .system
        }
        
        let savedManualSpeed = defaults.integer(forKey: "manualFanSpeed")
        if savedManualSpeed >= minSpeed && savedManualSpeed <= maxSpeed {
            manualSpeed = savedManualSpeed
        }

        let savedBaselineStart = defaults.double(forKey: "autoBaselineStart")
        if savedBaselineStart >= 35 && savedBaselineStart <= 80 {
            autoBaselineStart = savedBaselineStart
        }
        
        let savedThreshold = defaults.double(forKey: "autoThreshold")
        if savedThreshold >= autoBaselineStart + 1 && savedThreshold <= 90 {
            autoThreshold = savedThreshold
        } else {
            autoThreshold = max(autoBaselineStart + 1, autoThreshold)
        }

        let savedBaselineSpeed = defaults.integer(forKey: "autoBaselineSpeed")
        if savedBaselineSpeed >= minSpeed && savedBaselineSpeed <= maxSpeed {
            autoBaselineSpeed = savedBaselineSpeed
        }

        let savedHighRampDelay = defaults.double(forKey: "autoHighRampDelay")
        if savedHighRampDelay >= 0 && savedHighRampDelay <= 60 {
            autoHighRampDelay = savedHighRampDelay
        }
        
        let savedMaxSpeed = defaults.integer(forKey: "autoMaxSpeed")
        if savedMaxSpeed >= minSpeed && savedMaxSpeed <= maxSpeed {
            autoMaxSpeed = savedMaxSpeed
        }
        
        let savedAggressiveness = defaults.double(forKey: "autoAggressiveness")
        if savedAggressiveness >= 0.3 && savedAggressiveness <= 4.0 {
            autoAggressiveness = savedAggressiveness
        }

        batteryAutoBehavior = UserDefaultsManager.shared.batteryAutoBehavior
    }
    
    // Explicitly return control to system (SMC auto behavior) without app interference
    func resetToSystemControl() {
        print("Fan Control: Resetting to system default...")
        stopAutoControl()
        restoreAutomaticControl()
    }
    
    private func saveSettings() {
        let defaults = UserDefaults.standard
        defaults.set(mode.rawValue, forKey: "fanControlMode")
        defaults.set(manualSpeed, forKey: "manualFanSpeed")
        defaults.set(autoBaselineStart, forKey: "autoBaselineStart")
        defaults.set(autoThreshold, forKey: "autoThreshold")
        defaults.set(autoBaselineSpeed, forKey: "autoBaselineSpeed")
        defaults.set(autoHighRampDelay, forKey: "autoHighRampDelay")
        defaults.set(autoMaxSpeed, forKey: "autoMaxSpeed")
        defaults.set(autoAggressiveness, forKey: "autoAggressiveness")
        defaults.set(batteryAutoBehavior.rawValue, forKey: "batteryAutoBehavior")
    }

    func reloadSettingsFromDefaults() {
        loadSettings()
        logEvent("profile", "Reloaded controller settings from saved defaults")
        if mode == .automatic {
            updateAutoControl()
        }
    }

    func setAutoBaselineStart(_ temperature: Double) {
        autoBaselineStart = max(35, min(80, temperature))
        if autoBaselineStart >= autoThreshold {
            autoThreshold = min(90, autoBaselineStart + 1)
        }
        saveSettings()
        if mode == .automatic {
            updateAutoControl()
        }
    }
    
    func setAutoThreshold(_ threshold: Double) {
        autoThreshold = max(autoBaselineStart + 1, min(90, threshold))
        saveSettings()
        if mode == .automatic {
            updateAutoControl()
        }
    }

    func setAutoBaselineSpeed(_ speed: Int) {
        autoBaselineSpeed = max(minSpeed, min(maxSpeed, speed))
        saveSettings()
        if mode == .automatic {
            updateAutoControl()
        }
    }

    func setAutoHighRampDelay(_ delay: Double) {
        autoHighRampDelay = max(0, min(60, delay))
        saveSettings()
        if mode == .automatic {
            updateAutoControl()
        }
    }
    
    func setAutoMaxSpeed(_ speed: Int) {
        autoMaxSpeed = max(minSpeed, min(maxSpeed, speed))
        saveSettings()
        if mode == .automatic {
            updateAutoControl()
        }
    }
    
    func setAutoAggressiveness(_ value: Double) {
        autoAggressiveness = max(0.3, min(4.0, value))
        saveSettings()
        if mode == .automatic {
            updateAutoControl()
        }
    }

    func setBatteryAutoBehavior(_ behavior: BatteryAutoBehavior) {
        batteryAutoBehavior = behavior
        saveSettings()
        logEvent("battery", "Battery behavior set to \(behavior.rawValue)")
        if mode == .automatic {
            updateAutoControl()
        }
    }

    private func shellEscape(_ string: String) -> String {
        "'" + string.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptString(_ string: String) -> String {
        let escaped = string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private func combinedOutput(stdoutPipe: Pipe, stderrPipe: Pipe) -> String {
        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""
        let combined = [stdout.trimmingCharacters(in: .whitespacesAndNewlines), stderr.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        return combined
    }

    private func helperFailureMessage(from output: String, fallback: String) -> String {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        if trimmed.localizedCaseInsensitiveContains("verification failed") {
            return "This Mac rejected the requested manual fan target."
        }
        if trimmed.localizedCaseInsensitiveContains("authentication canceled") {
            return "Authentication canceled"
        }
        let firstLine = trimmed.components(separatedBy: .newlines).first ?? fallback
        return firstLine
    }

    private func canRunAppManagedAuto() -> Bool {
        let permissions = PermissionsManager.shared
        return permissions.isTrustedHelperInstalled && !permissions.trustedHelperNeedsUpdate
    }

    private func autoUnavailableMessage() -> String {
        let permissions = PermissionsManager.shared
        if permissions.trustedHelperNeedsUpdate {
            return "Auto control requires updating the always-allow helper."
        }
        return "Auto control requires the always-allow helper."
    }

    private func hottestTemperature() -> Double? {
        guard let monitor = systemMonitor else { return nil }
        let temperatures = [monitor.cpuTemperature, monitor.gpuTemperature].compactMap { $0 }
        return temperatures.max()
    }

    private func smoothedTemperature(from rawTemperature: Double) -> Double {
        let nextValue: Double
        if let previous = filteredTemperature {
            nextValue = previous + autoEMAAlpha * (rawTemperature - previous)
        } else {
            nextValue = rawTemperature
        }
        filteredTemperature = nextValue
        return nextValue
    }

    private func autoDecision(for temperature: Double, monitor: SystemMonitor, now: Date) -> AutoDecision {
        let minimum = max(minSpeed, monitor.fanMinSpeeds.first ?? minSpeed)
        let reportedMaximum = monitor.fanMaxSpeeds.first ?? maxSpeed
        let tuning = effectiveAutoTuning(minimum: minimum, reportedMaximum: reportedMaximum)
        let maximum = tuning.maxSpeed
        let baselineTarget = max(minimum, min(maximum, tuning.baselineSpeed))
        let highRampThreshold = max(tuning.baselineStart + 1, tuning.threshold)

        if temperature >= emergencyTemperature {
            highRampEligibleSince = nil
            return AutoDecision(
                target: maximum,
                state: "Emergency",
                detail: "Temperature is in the emergency band. Driving fans to the configured maximum.",
                delayRemainingSeconds: 0
            )
        }

        if temperature < tuning.baselineStart {
            highRampEligibleSince = nil
            return AutoDecision(
                target: minimum,
                state: "Idle",
                detail: "Below the baseline start temperature. Holding near the hardware minimum.",
                delayRemainingSeconds: 0
            )
        }

        if temperature < highRampThreshold {
            highRampEligibleSince = nil
            return AutoDecision(
                target: baselineTarget,
                state: "Baseline",
                detail: "Inside the warm band. Holding the fixed baseline RPM.",
                delayRemainingSeconds: 0
            )
        }

        if highRampEligibleSince == nil {
            highRampEligibleSince = now
        }

        if let eligibleSince = highRampEligibleSince, now.timeIntervalSince(eligibleSince) < tuning.highRampDelay {
            let remaining = max(0, tuning.highRampDelay - now.timeIntervalSince(eligibleSince))
            let remainingSeconds = Int(remaining.rounded(.up))
            return AutoDecision(
                target: baselineTarget,
                state: "Burst Hold",
                detail: "Above the high-ramp threshold. Waiting \(remainingSeconds)s before allowing faster ramping.",
                delayRemainingSeconds: remainingSeconds
            )
        }

        let rampStart = highRampThreshold
        let rampMid = min(rampStart + 12.0, emergencyTemperature - 10.0)
        let rampEnd = min(emergencyTemperature - 2.0, max(rampMid + 16.0, rampStart + 32.0))

        let normalized: Double
        if temperature <= rampStart {
            normalized = 0
        } else if temperature < rampMid {
            normalized = 0.35 * ((temperature - rampStart) / max(1.0, rampMid - rampStart))
        } else if temperature < rampEnd {
            normalized = 0.35 + 0.65 * ((temperature - rampMid) / max(1.0, rampEnd - rampMid))
        } else {
            normalized = 1
        }

        let exponent = max(0.4, min(1.9, 1.95 - tuning.aggressiveness * 0.4))
        let curved = pow(max(0, min(1, normalized)), exponent)
        let rawTarget = Double(baselineTarget) + curved * Double(maximum - baselineTarget)
        let roundedTarget = Int((rawTarget / 100.0).rounded() * 100.0)
        return AutoDecision(
            target: max(baselineTarget, min(maximum, roundedTarget)),
            state: "Dynamic",
            detail: "Sustained heat confirmed. Scaling fan speed along the dynamic ramp.",
            delayRemainingSeconds: 0
        )
    }

    private func fallbackToSystemControl(reason: String) {
        stopAutoControl()
        resetAutoState()
        restoreAutomaticControl()
        mode = .system
        updateAutoState(title: "System", detail: "Auto control returned fan control to macOS.")
        statusMessage = reason
        lastWriteSuccess = false
        logEvent("auto", "Fallback to system control: \(reason)")
        saveSettings()
    }

    private func handlePermissionStateChange(isTrustedInstalled: Bool, needsUpdate: Bool) {
        guard mode == .automatic else { return }
        guard let monitor = systemMonitor, monitor.numberOfFans > 0 else { return }

        if isTrustedInstalled && !needsUpdate {
            if autoControlTimer == nil {
                statusMessage = "Auto control active"
                updateAutoState(title: "Starting", detail: "Helper became available. Starting app-managed auto control.")
                startAutoControl()
            }
            return
        }

        stopAutoControl()
        statusMessage = autoUnavailableMessage()
        updateAutoState(title: "Unavailable", detail: autoUnavailableMessage())
        lastWriteSuccess = false
    }

    private func resetAutoState() {
        filteredTemperature = nil
        autoTargetSpeed = 0
        autoStateTitle = mode == .automatic ? "Starting" : "System"
        autoStateDetail = mode == .automatic ? "Waiting for the first temperature sample." : "macOS controls the fans."
        autoDelayRemainingSeconds = 0
        lastAutoWriteAt = .distantPast
        lastAutoWriteTemperature = nil
        highRampEligibleSince = nil
    }

    private func updateAutoState(title: String, detail: String, delayRemainingSeconds: Int = 0) {
        autoStateTitle = title
        autoStateDetail = detail
        autoDelayRemainingSeconds = max(0, delayRemainingSeconds)
    }

    private func autoStatusMessage(temp: Double, target: Int, state: String) -> String {
        "Auto \(state): \(String(format: "%.1f", temp))C -> \(target) RPM"
    }

    private func effectiveAutoTuning(minimum: Int, reportedMaximum: Int) -> AutoTuning {
        var baselineStart = autoBaselineStart
        var threshold = autoThreshold
        var baselineSpeed = autoBaselineSpeed
        var highRampDelay = autoHighRampDelay
        var maxSpeed = autoMaxSpeed
        var aggressiveness = autoAggressiveness

        if !BatteryMonitor.shared.batteryInfo.isPluggedIn {
            switch batteryAutoBehavior {
            case .sameAsPluggedIn:
                break
            case .quieter:
                baselineStart += 2
                threshold += 2
                baselineSpeed -= 300
                highRampDelay += 6
                maxSpeed -= 500
                aggressiveness -= 0.2
            case .cooler:
                baselineStart -= 2
                threshold -= 2
                baselineSpeed += 300
                highRampDelay -= 4
                maxSpeed += 300
                aggressiveness += 0.2
            }
        }

        return AutoTuning(
            baselineStart: max(35, min(80, baselineStart)),
            threshold: max(baselineStart + 1, min(90, threshold)),
            baselineSpeed: max(minimum, min(maxSpeed, baselineSpeed)),
            highRampDelay: max(0, min(60, highRampDelay)),
            maxSpeed: max(minimum, min(maxSpeed, reportedMaximum, self.maxSpeed)),
            aggressiveness: max(0.3, min(4.0, aggressiveness))
        )
    }

    private func logEvent(_ category: String, _ message: String) {
        let event = FanControllerEvent(timestamp: Date(), category: category, message: message)
        recentEvents.append(event)
        if recentEvents.count > maxEventCount {
            recentEvents.removeFirst(recentEvents.count - maxEventCount)
        }
    }
}
