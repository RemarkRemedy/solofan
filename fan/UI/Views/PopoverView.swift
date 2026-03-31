//
//  PopoverView.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Clean, organized UI with battery info
//

import SwiftUI

struct PopoverView: View {
    let viewModel: FanControlViewModel
    var statusBarManager: StatusBarManager?
    @State private var showingQuitConfirm = false
    @Environment(\.openWindow) var openWindow
    @State private var helperInstallError: String?
    @State private var helperInstallBusy = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView
            
            Divider()
                .padding(.horizontal)
            
            ScrollView {
                VStack(spacing: 14) {
                    SafeModeNoticeView(
                        helperInstallError: helperInstallError,
                        helperInstallBusy: helperInstallBusy,
                        installTrustedHelper: installTrustedHelper
                    )

                    PopoverBodyContent(viewModel: viewModel)
                }
                .padding(.vertical, 12)
            }
            
            Divider()
                .padding(.horizontal)
            
            // Footer
            footerView
        }
        .frame(width: 340, height: 580)
        .background {
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                
                LinearGradient(
                    colors: [Color.blue.opacity(0.03), Color.purple.opacity(0.02)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .onAppear {
            if viewModel.hasAccess && !viewModel.isMonitoring {
                viewModel.startMonitoring()
            }
        }
        .alert("Quit Fan Control?", isPresented: $showingQuitConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Quit", role: .destructive) {
                quitApp()
            }
        } message: {
            Text("If needed, the app will ask once to return fan control to macOS before quitting.")
        }
    }
    
    // MARK: - Header
    
    private var headerView: some View {
        PopoverHeaderView(
            viewModel: viewModel,
            openSettings: { openWindow(id: "settings") },
            quit: { showingQuitConfirm = true }
        )
    }
    
    // MARK: - Footer
    
    private var footerView: some View {
        PopoverFooterView(viewModel: viewModel)
    }
    
    // MARK: - Quit Function
    
    private func quitApp() {
        // Return control to system before quitting
        viewModel.resetToSystemControl()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApplication.shared.terminate(nil)
        }
    }

    private func installTrustedHelper() {
        helperInstallError = nil
        helperInstallBusy = true
        PermissionsManager.shared.installTrustedHelper { success, error in
            helperInstallBusy = false
            if !success {
                helperInstallError = error ?? "Failed to install the always-allow helper."
            }
        }
    }
    
}

private struct PopoverHeaderView: View {
    @ObservedObject var viewModel: FanControlViewModel
    let openSettings: () -> Void
    let quit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(viewModel.getTemperatureColor().opacity(0.15))
                    .frame(width: 36, height: 36)

                Image(systemName: "fan.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(viewModel.getTemperatureColor())
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Fan Control")
                    .font(.system(size: 16, weight: .bold))

                Text(viewModel.getTemperatureStatus())
                    .font(.system(size: 11))
                    .foregroundColor(viewModel.getTemperatureColor())
            }

            Spacer()

            Button(action: openSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .buttonStyle(.plain)
            .help("Settings")

            Button(action: quit) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .buttonStyle(.plain)
            .help("Quit App")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct SafeModeNoticeView: View {
    @ObservedObject private var permissions = PermissionsManager.shared
    let helperInstallError: String?
    let helperInstallBusy: Bool
    let installTrustedHelper: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.green)
                Text("Safe Build")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
            }

            Text("Manual changes use the bundled helper. App-managed Auto mode requires the always-allow helper so it can adjust fans in the background without repeated prompts.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.leading)

            HStack {
                if permissions.isTrustedHelperInstalled {
                    Label("Always-allow helper enabled", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.green)
                } else {
                    Button(action: installTrustedHelper) {
                        if helperInstallBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text(permissions.trustedHelperNeedsUpdate ? "Update Always Allow" : "Enable Always Allow")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                Spacer()
            }

            if permissions.trustedHelperNeedsUpdate {
                Text("The installed always-allow helper is outdated. Reinstall it once so the app and helper use the same command set.")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
                    .multilineTextAlignment(.leading)
            }

            if let helperInstallError {
                Text(helperInstallError)
                    .font(.system(size: 10))
                    .foregroundColor(.red)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(12)
        .liquidGlass()
        .padding(.horizontal)
    }
}

private struct PopoverBodyContent: View {
    @ObservedObject var viewModel: FanControlViewModel
    @ObservedObject private var permissions = PermissionsManager.shared
    @ObservedObject private var battery = BatteryMonitor.shared

    var body: some View {
        Group {
            if !permissions.isHelperInstalled {
                HelperMissingView()
            } else if !viewModel.hasAccess {
                NoAccessView(viewModel: viewModel)
            } else {
                if viewModel.cpuTemperature == nil {
                    NoDataView()
                } else {
                    TemperatureSectionView(viewModel: viewModel)
                }

                FanSpeedView(viewModel: viewModel)
                    .padding(.horizontal)

                if battery.hasBattery {
                    BatteryInfoSectionView()
                }

                SystemInfoSectionView(viewModel: viewModel)
            }
        }
    }
}

private struct HelperMissingView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundColor(.orange)

            Text("Bundled Helper Missing")
                .font(.system(size: 14, weight: .semibold))

            Text("This build expects `smc-helper` inside the app bundle. Rebuild the app after compiling `tools/smc-helper` from source.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .padding()
        .liquidGlass()
        .padding(.horizontal)
    }
}

private struct NoAccessView: View {
    @ObservedObject var viewModel: FanControlViewModel

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundColor(.orange)

            Text("System Access Required")
                .font(.system(size: 14, weight: .semibold))

            Text("The app needs to access the System Management Controller (SMC) to read temperatures.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            if let error = viewModel.lastError {
                Text(error)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(.secondary)
                    .padding(.top, 4)
            }
        }
        .padding()
        .liquidGlass()
        .padding(.horizontal)
    }
}

private struct NoDataView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "thermometer.medium.slash")
                .font(.system(size: 32))
                .foregroundColor(.orange)

            Text("Limited Telemetry")
                .font(.system(size: 14, weight: .semibold))

            Text("CPU and GPU temperature keys were not found on this Mac. Fan controls and battery data may still work.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .liquidGlass()
        .padding(.horizontal)
    }
}

private struct TemperatureSectionView: View {
    @ObservedObject var viewModel: FanControlViewModel
    @ObservedObject private var battery = BatteryMonitor.shared

    var body: some View {
        HStack(spacing: 12) {
            TemperatureView(
                label: "CPU",
                temperature: viewModel.cpuTemperature,
                color: Self.temperatureColor(viewModel.cpuTemperature)
            )

            PowerCardView(
                powerWatts: battery.batteryInfo.powerWatts,
                isCharging: battery.batteryInfo.isCharging,
                isPluggedIn: battery.batteryInfo.isPluggedIn
            )
        }
        .padding(.horizontal)
    }

    private static func temperatureColor(_ temp: Double?) -> Color {
        guard let temp else { return .gray }
        if temp < 50 { return .blue }
        if temp < 70 { return .yellow }
        if temp < 85 { return .orange }
        return .red
    }
}

private struct BatteryInfoSectionView: View {
    @ObservedObject private var battery = BatteryMonitor.shared

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: batteryIcon)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Text("Battery")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(battery.batteryInfo.percentage)%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.primary.opacity(0.8))
            }

            Divider().opacity(0.5)

            VStack(spacing: 4) {
                HStack(spacing: 16) {
                    CompactInfoItem(label: "Health", value: "\(battery.batteryInfo.health)%")
                    CompactInfoItem(label: "Cycles", value: "\(battery.batteryInfo.cycleCount)")
                    CompactInfoItem(label: "Status", value: battery.batteryInfo.condition)
                }

                HStack(spacing: 16) {
                    if let temp = battery.batteryInfo.temperature {
                        CompactInfoItem(label: "Temp", value: String(format: "%.1f°", temp))
                    }
                    if let voltage = battery.batteryInfo.voltage {
                        CompactInfoItem(label: "Voltage", value: String(format: "%.2fV", voltage))
                    }
                    if let power = battery.batteryInfo.powerWatts, power > 0.1 {
                        CompactInfoItem(label: "Power", value: String(format: "%.1fW", power))
                    }
                }

                if let maxCap = battery.batteryInfo.maxCapacity, let designCap = battery.batteryInfo.designCapacity {
                    HStack(spacing: 16) {
                        CompactInfoItem(label: "Capacity", value: "\(maxCap)/\(designCap)mAh")
                        CompactInfoItem(label: "Source", value: battery.batteryInfo.isPluggedIn ? "AC" : "Battery")
                        if let timeStr = battery.batteryInfo.formattedTimeRemaining {
                            CompactInfoItem(label: battery.batteryInfo.isCharging ? "Full in" : "Left", value: timeStr)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.03))
        .cornerRadius(8)
        .padding(.horizontal)
    }

    private var batteryIcon: String {
        let pct = battery.batteryInfo.percentage
        if battery.batteryInfo.isCharging { return "battery.100.bolt" }
        if pct > 75 { return "battery.100" }
        if pct > 50 { return "battery.75" }
        if pct > 25 { return "battery.50" }
        return "battery.25"
    }
}

private struct SystemInfoSectionView: View {
    @ObservedObject var viewModel: FanControlViewModel

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "info.circle")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Text("System")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
            }

            Divider().opacity(0.5)

            VStack(spacing: 4) {
                HStack(spacing: 16) {
                    if let cpuTemp = viewModel.cpuTemperature {
                        CompactInfoItem(label: "CPU", value: String(format: "%.0f°", cpuTemp))
                    }
                    if let gpuTemp = viewModel.gpuTemperature {
                        CompactInfoItem(label: "GPU", value: String(format: "%.0f°", gpuTemp))
                    }
                    CompactInfoItem(label: "Fans", value: "\(viewModel.numberOfFans)")
                    CompactInfoItem(label: "RPM", value: "\(viewModel.currentFanSpeed)")
                }

                HStack(spacing: 16) {
                    if let minSpeed = viewModel.fanMinSpeeds.first, let maxSpeed = viewModel.fanMaxSpeeds.first {
                        CompactInfoItem(label: "Range", value: "\(minSpeed)-\(maxSpeed)")
                    }
                    CompactInfoItem(label: "Mode", value: modeLabel)
                }
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.03))
        .cornerRadius(8)
        .padding(.horizontal)
    }

    private var modeLabel: String {
        switch viewModel.controlMode {
        case .manual:
            return "Manual"
        case .automatic:
            return "Auto"
        case .system:
            return "System"
        }
    }
}

private struct PopoverFooterView: View {
    @ObservedObject var viewModel: FanControlViewModel

    var body: some View {
        HStack(spacing: 8) {
            Picker("", selection: Binding(
                get: { viewModel.controlMode },
                set: { viewModel.setControlMode($0) }
            )) {
                Text("Manual").tag(ControlMode.manual)
                Text("Auto").tag(ControlMode.automatic)
                Text("System").tag(ControlMode.system)
            }
            .pickerStyle(.segmented)
            .frame(width: 200)

            Spacer()

            Toggle(isOn: Binding(
                get: { viewModel.launchAtLogin },
                set: { newValue in
                    viewModel.launchAtLogin = newValue
                    LaunchAtLoginManager.shared.isEnabled = newValue
                }
            )) {
                Text("Startup?")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .help("Launch at Login")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// MARK: - Info Row Helper View

struct InfoRow: View {
    let icon: String
    let label: String
    let value: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9))
                .foregroundColor(color)
                .frame(width: 12)
            
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundColor(.primary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Compact Info Item (Cold, Minimal)

struct CompactInfoItem: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 8))
                .foregroundColor(.secondary.opacity(0.7))
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(.primary.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Power Card View

struct PowerCardView: View {
    let powerWatts: Double?
    let isCharging: Bool
    let isPluggedIn: Bool
    
    private var displayValue: String {
        if let power = powerWatts, power > 0.01 {
            return String(format: "%.1f", power)
        }
        return "--"
    }
    
    private var color: Color {
        if isCharging {
            return .green
        } else if let power = powerWatts {
            if power > 30 {
                return .red
            } else if power > 20 {
                return .orange
            } else if power > 10 {
                return .yellow
            }
        }
        return .blue
    }
    
    private var statusText: String {
        if isCharging {
            return "Charging"
        } else if isPluggedIn {
            return "Plugged In"
        } else {
            return "Battery"
        }
    }
    
    var body: some View {
        VStack(spacing: 10) {
            // Header - matches TemperatureView
            HStack(spacing: 6) {
                Image(systemName: isCharging ? "bolt.fill" : "power")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(color.opacity(0.8))
                
                Text("Power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text(statusText)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(color)
            }
            
            // Power value - matches TemperatureView font sizes
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(displayValue)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [color, color.opacity(0.7)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                
                Text("W")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(color.opacity(0.6))
                
                Spacer()
            }
            
            // Progress bar (power level 0-50W range)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 4)
                    
                    if let power = powerWatts, power > 0, geo.size.width > 0 {
                        let progress = min(1, power / 50.0)
                        let calculatedWidth = max(0, geo.size.width * progress)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                LinearGradient(
                                    colors: [color.opacity(0.6), color],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: calculatedWidth, height: 4)
                    }
                }
            }
            .frame(height: 4)
        }
        .padding(12)
        .liquidGlass()
    }
}

#Preview {
    PopoverView(viewModel: FanControlViewModel())
        .background(Color.black)
}
