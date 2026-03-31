//
//  ffanApp.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Fixed app lifecycle for menu bar app
//

import SwiftUI
import AppKit
import Combine

private struct StatusBarSnapshot: Equatable {
    let displayMode: String
    let fanSpeed: Int
    let roundedTemperature: Int?
    let roundedPowerTenths: Int?
    let fanPercentage: Int

    var displayTemperature: Double? {
        roundedTemperature.map(Double.init)
    }

    var displayPowerWatts: Double? {
        roundedPowerTenths.map { Double($0) / 10.0 }
    }

    static func == (lhs: StatusBarSnapshot, rhs: StatusBarSnapshot) -> Bool {
        guard lhs.displayMode == rhs.displayMode else { return false }

        switch lhs.displayMode {
        case "none":
            return true
        case "temperature":
            return lhs.roundedTemperature == rhs.roundedTemperature
        case "power":
            return lhs.roundedPowerTenths == rhs.roundedPowerTenths && lhs.fanPercentage == rhs.fanPercentage
        case "fanSpeedPercentage":
            return lhs.fanPercentage == rhs.fanPercentage
        default:
            return lhs.roundedTemperature == rhs.roundedTemperature
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarManager: StatusBarManager?
    private var cancellables = Set<AnyCancellable>()
    private let statusBarMinimumRefreshInterval: TimeInterval = 2.0
    private let statusBarSafetyRefreshInterval: TimeInterval = 30.0
    private var viewModel: FanControlViewModel {
        AppState.shared.viewModel
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide dock icon - MUST be called early
        NSApp.setActivationPolicy(.accessory)
        
        // Initialize components immediately
        setupApplication()
    }
    
    private func setupApplication() {
        // Initialize and setup status bar immediately
        let statusBarManager = StatusBarManager()
        self.statusBarManager = statusBarManager
        statusBarManager.setupStatusBar()
        
        // Set initial display mode
        let initialMode = UserDefaults.standard.string(forKey: "statusBarDisplayMode") ?? "temperature"
        statusBarManager.setDisplayMode(initialMode)
        
        // Create popover content after a brief delay to ensure status bar is ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self,
                  let statusBarManager = self.statusBarManager else { return }
            
            statusBarManager.setPopoverContent {
                PopoverView(viewModel: self.viewModel, statusBarManager: statusBarManager)
            }
            self.bindStatusBarUpdates(viewModel: self.viewModel, statusBarManager: statusBarManager)
            
            // Initialize monitoring
            self.initializeMonitoring()
        }
    }
    
    private func initializeMonitoring() {
        // Start monitoring regardless of permission check
        // SMC read operations typically work without special privileges
        BatteryMonitor.shared.startMonitoring()
        viewModel.startMonitoring()
    }
    
    private func bindStatusBarUpdates(viewModel: FanControlViewModel, statusBarManager: StatusBarManager) {
        cancellables.removeAll()

        let maxTemperaturePublisher = Publishers.CombineLatest(
            viewModel.$cpuTemperature,
            viewModel.$gpuTemperature
        )
        .map { cpuTemp, gpuTemp -> Double? in
            let hottest = max(cpuTemp ?? 0, gpuTemp ?? 0)
            return hottest > 0 ? hottest : nil
        }

        let powerPublisher = BatteryMonitor.shared.$batteryInfo
            .map(\.powerWatts)

        let liveSnapshotPublisher = Publishers.CombineLatest4(
            viewModel.$statusBarDisplayMode.removeDuplicates(),
            viewModel.$currentFanSpeed.removeDuplicates(),
            maxTemperaturePublisher,
            powerPublisher
        )
        .map { displayMode, fanSpeed, maxTemp, power in
            StatusBarSnapshot(
                displayMode: displayMode,
                fanSpeed: fanSpeed,
                roundedTemperature: maxTemp.map { Int($0.rounded()) },
                roundedPowerTenths: power.map { Int(($0 * 10).rounded()) },
                fanPercentage: Int((Double(fanSpeed) / 6500.0 * 100.0).rounded())
            )
        }
        .share()

        let wakePublisher = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .map { _ in () }
        let sessionActivePublisher = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)
            .map { _ in () }
        let safetyTimerPublisher = Timer.publish(every: statusBarSafetyRefreshInterval, on: .main, in: .common)
            .autoconnect()
            .map { _ in () }

        let liveUpdates = liveSnapshotPublisher
        .removeDuplicates()
        .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
        .throttle(for: .seconds(statusBarMinimumRefreshInterval), scheduler: DispatchQueue.main, latest: true)

        let safetyRefreshes = Publishers.CombineLatest(
            liveSnapshotPublisher,
            Publishers.Merge3(wakePublisher, sessionActivePublisher, safetyTimerPublisher)
        )
        .map(\.0)

        Publishers.Merge(liveUpdates, safetyRefreshes)
        .receive(on: DispatchQueue.main)
        .sink { [weak statusBarManager] snapshot in
            statusBarManager?.setDisplayMode(snapshot.displayMode)
            statusBarManager?.updateIcon(
                fanSpeed: snapshot.fanSpeed,
                temperature: snapshot.displayTemperature,
                powerWatts: snapshot.displayPowerWatts
            )
        }
        .store(in: &cancellables)

        statusBarManager.$isPopoverVisible
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak viewModel] isVisible in
                viewModel?.setPopoverVisibility(isVisible)
            }
            .store(in: &cancellables)
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        cancellables.removeAll()
        BatteryMonitor.shared.stopMonitoring()
        viewModel.tearDown()
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
}

// SwiftUI App entry point
@main
struct ffanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState.shared
    @State private var showSettingsWindow = false
    
    var body: some Scene {
        // Use MenuBarExtra for macOS 13+ or Settings with empty content
        Settings {
            Text("ffan - Fan Control")
                .frame(width: 0, height: 0)
                .hidden()
        }
        
        // Settings Window Scene
        Window("ffan Settings", id: "settings") {
            SettingsWindowView(isOpen: $showSettingsWindow, viewModel: appState.viewModel)
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}
