import SwiftUI

enum StatusBarDisplayMode: String, CaseIterable {
    case none = "None"
    case temperature = "Temperature"
    case power = "Power Usage"
    case fanSpeedPercentage = "Fan Speed %"
    
    var description: String {
        self.rawValue
    }
}

enum AutoControlPreset: String, CaseIterable, Identifiable {
    case quiet
    case balanced
    case cool
    case maxCooling
    case custom

    var id: String { rawValue }

    static var selectableCases: [AutoControlPreset] {
        [.quiet, .balanced, .cool, .maxCooling]
    }

    var title: String {
        switch self {
        case .quiet:
            return "Quiet"
        case .balanced:
            return "Balanced"
        case .cool:
            return "Cool"
        case .maxCooling:
            return "Max Cooling"
        case .custom:
            return "Custom"
        }
    }

    var summary: String {
        switch self {
        case .quiet:
            return "Lower baseline, longer burst tolerance, least noise."
        case .balanced:
            return "Stable baseline with measured escalation."
        case .cool:
            return "Cooler chassis with faster sustained ramp."
        case .maxCooling:
            return "Aggressive baseline and short burst tolerance."
        case .custom:
            return "Fine-tuned manual auto profile."
        }
    }

    var baselineStart: Double? {
        switch self {
        case .quiet:
            return 44.0
        case .balanced:
            return 42.0
        case .cool:
            return 40.0
        case .maxCooling:
            return 38.0
        case .custom:
            return nil
        }
    }

    var threshold: Double? {
        switch self {
        case .quiet:
            return 54.0
        case .balanced:
            return 50.0
        case .cool:
            return 48.0
        case .maxCooling:
            return 45.0
        case .custom:
            return nil
        }
    }

    var baselineSpeed: Int? {
        switch self {
        case .quiet:
            return 2400
        case .balanced:
            return 3000
        case .cool:
            return 3400
        case .maxCooling:
            return 3800
        case .custom:
            return nil
        }
    }

    var highRampDelay: Double? {
        switch self {
        case .quiet:
            return 25.0
        case .balanced:
            return 18.0
        case .cool:
            return 12.0
        case .maxCooling:
            return 6.0
        case .custom:
            return nil
        }
    }

    var maxSpeed: Int? {
        switch self {
        case .quiet:
            return 3800
        case .balanced:
            return 4600
        case .cool:
            return 5600
        case .maxCooling:
            return 6500
        case .custom:
            return nil
        }
    }

    var aggressiveness: Double? {
        switch self {
        case .quiet:
            return 0.9
        case .balanced:
            return 1.5
        case .cool:
            return 2.3
        case .maxCooling:
            return 3.4
        case .custom:
            return nil
        }
    }

    static func matching(
        baselineStart: Double,
        threshold: Double,
        baselineSpeed: Int,
        highRampDelay: Double,
        maxSpeed: Int,
        aggressiveness: Double
    ) -> AutoControlPreset {
        for preset in selectableCases {
            guard
                let presetBaselineStart = preset.baselineStart,
                let presetThreshold = preset.threshold,
                let presetBaselineSpeed = preset.baselineSpeed,
                let presetHighRampDelay = preset.highRampDelay,
                let presetMaxSpeed = preset.maxSpeed,
                let presetAggressiveness = preset.aggressiveness
            else {
                continue
            }

            let baselineStartMatches = abs(baselineStart - presetBaselineStart) < 0.5
            let thresholdMatches = abs(threshold - presetThreshold) < 0.5
            let baselineSpeedMatches = abs(baselineSpeed - presetBaselineSpeed) < 50
            let highRampDelayMatches = abs(highRampDelay - presetHighRampDelay) < 0.5
            let maxSpeedMatches = abs(maxSpeed - presetMaxSpeed) < 50
            let aggressivenessMatches = abs(aggressiveness - presetAggressiveness) < 0.05

            if baselineStartMatches && thresholdMatches && baselineSpeedMatches && highRampDelayMatches && maxSpeedMatches && aggressivenessMatches {
                return preset
            }
        }

        return .custom
    }
}

private let autoBaselineStartRange = 35.0...55.0
private let autoThresholdRange = 40.0...85.0
private let autoBaselineSpeedRange = 1800.0...4200.0
private let autoHighRampDelayRange = 0.0...60.0
private let autoMaxSpeedRange = 1400.0...6500.0
private let autoAggressivenessRange = 0.3...4.0

struct AutoPresetSelector: View {
    let selectedPreset: AutoControlPreset
    let onSelect: (AutoControlPreset) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Current: \(selectedPreset.title)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)

                Spacer()

                Text(selectedPreset.summary)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.8))
                    .multilineTextAlignment(.trailing)
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(AutoControlPreset.selectableCases) { preset in
                    Button(action: { onSelect(preset) }) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(preset.title)
                                .font(.system(size: 12, weight: .semibold))
                            Text("\(Int(preset.baselineStart ?? 0))-\(Int(preset.threshold ?? 0))C · \(preset.baselineSpeed ?? 0) RPM · \(Int(preset.highRampDelay ?? 0))s")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                            Text(preset.summary)
                                .font(.system(size: 9))
                                .foregroundColor(.secondary.opacity(0.8))
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(selectedPreset == preset ? Color.blue.opacity(0.18) : Color.primary.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(selectedPreset == preset ? Color.blue.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct SettingsSectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.secondary.opacity(0.85))
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(.secondary.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }
}

// MARK: - Settings Sheet View (for popover)
struct SettingsView: View {
    let viewModel: FanControlViewModel
    @Environment(\.dismiss) var dismiss
    @State private var launchAtLogin = UserDefaults.standard.bool(forKey: "launchAtLogin")
    @State private var statusBarDisplayMode = UserDefaults.standard.string(forKey: "statusBarDisplayMode") ?? "temperature"
    @State private var monitoringInterval = UserDefaults.standard.double(forKey: "monitoringInterval") > 0 ? UserDefaults.standard.double(forKey: "monitoringInterval") : 1.0
    @State private var enableNotifications = UserDefaults.standard.bool(forKey: "enableNotifications")
    @State private var highTempAlert = UserDefaults.standard.double(forKey: "highTempAlert") > 0 ? UserDefaults.standard.double(forKey: "highTempAlert") : 85.0
    @State private var autoSwitchMode = UserDefaults.standard.bool(forKey: "autoSwitchMode")
    @State private var autoBaselineStart = UserDefaults.standard.double(forKey: "autoBaselineStart") > 0 ? UserDefaults.standard.double(forKey: "autoBaselineStart") : 42.0
    @State private var autoThreshold = UserDefaults.standard.double(forKey: "autoThreshold") > 0 ? UserDefaults.standard.double(forKey: "autoThreshold") : 50.0
    @State private var autoBaselineSpeed = UserDefaults.standard.integer(forKey: "autoBaselineSpeed") > 0 ? UserDefaults.standard.integer(forKey: "autoBaselineSpeed") : 3000
    @State private var autoHighRampDelay = UserDefaults.standard.object(forKey: "autoHighRampDelay") != nil ? UserDefaults.standard.double(forKey: "autoHighRampDelay") : 20.0
    @State private var autoMaxSpeed = UserDefaults.standard.integer(forKey: "autoMaxSpeed") > 0 ? UserDefaults.standard.integer(forKey: "autoMaxSpeed") : 4200
    @State private var autoAggressiveness = UserDefaults.standard.double(forKey: "autoAggressiveness") > 0 ? UserDefaults.standard.double(forKey: "autoAggressiveness") : 1.5
    @State private var batteryAutoBehavior = UserDefaultsManager.shared.batteryAutoBehavior
    @State private var autoPreset = AutoControlPreset.custom
    @State private var showBatteryBehaviorExplanation = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.blue)
                
                Text("Settings")
                    .font(.system(size: 16, weight: .bold))
                
                Spacer()
                
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.secondary.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("Close Settings")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            Divider()
                .padding(.horizontal)
            
            ScrollView {
                VStack(spacing: 12) {
                    settingCardContent
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 12)
            }
            
            Divider()
                .padding(.horizontal)
            
            // Footer Info
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary.opacity(0.7))
                
                Text("Changes apply immediately")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.7))
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(width: 380, height: 580)
        .onAppear {
            syncFromViewModel()
        }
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
    }
    
    @ViewBuilder
    private var settingCardContent: some View {
        SettingsSectionHeader(
            title: "Profile",
            subtitle: "Model defaults and validation status for this Mac."
        )

        settingCard(
            icon: viewModel.isCurrentProfileValidated ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
            title: "Model Defaults",
            description: viewModel.currentProfileName
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(viewModel.currentModelName) · \(viewModel.currentModelIdentifier)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.primary)

                Text(viewModel.currentProfileNotes)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Profile v\(viewModel.currentProfileVersion) · \(viewModel.currentProfileSource)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)

                Text(viewModel.isCurrentProfileValidated ? "Validated model profile active" : "Conservative fallback profile active")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(viewModel.isCurrentProfileValidated ? .green : .orange)

                Button("Reapply Profile Defaults") {
                    viewModel.reapplyModelProfileDefaults()
                    syncFromViewModel()
                }
                .font(.system(size: 10, weight: .semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        SettingsSectionHeader(
            title: "App",
            subtitle: "Startup behavior and menu bar presentation."
        )

        // Startup Settings
        settingToggleCard(
            icon: "rectangle.and.paperclip",
            title: "Launch at Login",
            description: "Automatically start the app when you log in",
            isOn: $launchAtLogin
        )
        .onChange(of: launchAtLogin) { oldValue, newValue in
            UserDefaults.standard.set(newValue, forKey: "launchAtLogin")
            viewModel.launchAtLogin = newValue
            updateLaunchAtLogin(newValue)
        }
        
        // Status Bar Display Mode
        settingInlineControlCard(
            icon: "menubar.rectangle",
            title: "Menu Bar Display",
            description: "What information to show in the status bar"
        ) {
            Picker("", selection: $statusBarDisplayMode) {
                Text("None").tag("none")
                Text("Temperature").tag("temperature")
                Text("Power Usage").tag("power")
                Text("Fan Speed %").tag("fanSpeedPercentage")
            }
            .pickerStyle(.segmented)
            .fixedSize(horizontal: true, vertical: false)
        }
        .onChange(of: statusBarDisplayMode) { oldValue, newValue in
            UserDefaults.standard.set(newValue, forKey: "statusBarDisplayMode")
            viewModel.statusBarDisplayMode = newValue
        }
        
        // Monitoring Interval
        settingCard(
            icon: "timer",
            title: "Monitoring Interval",
            description: "How often to check temperatures (seconds)"
        ) {
            HStack {
                Slider(value: $monitoringInterval, in: 0.5...5.0, step: 0.5)
                Text(String(format: "%.1f", monitoringInterval) + "s")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 40)
            }
            .onChange(of: monitoringInterval) { oldValue, newValue in
                viewModel.setMonitoringInterval(newValue)
            }
        }

        SettingsSectionHeader(
            title: "Auto",
            subtitle: "Overall cooling posture and the staged fan curve."
        )

        settingCard(
            icon: "slider.horizontal.3",
            title: "Auto Presets",
            description: "Pick a cooling profile, or fine-tune below"
        ) {
            AutoPresetSelector(selectedPreset: autoPreset, onSelect: applyAutoPreset)
                .padding(.top, 2)
        }

        settingInlineControlCard(
            icon: "battery.100",
            title: "Battery Auto Behavior",
            description: BatteryAutoBehavior.inlineExplanation
        ) {
            VStack(alignment: .trailing, spacing: 6) {
                Picker("", selection: $batteryAutoBehavior) {
                    ForEach(BatteryAutoBehavior.allCases) { behavior in
                        Text(behavior.title).tag(behavior)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)

                Button(action: {
                    showBatteryBehaviorExplanation.toggle()
                }) {
                    HStack(spacing: 4) {
                        Text(showBatteryBehaviorExplanation ? "Hide details" : "What changes?")
                        Image(systemName: showBatteryBehaviorExplanation ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .onChange(of: batteryAutoBehavior) { _, newValue in
            viewModel.setBatteryAutoBehavior(newValue)
        }
        
        if showBatteryBehaviorExplanation {
            batteryBehaviorExplanationCard
        }

        settingCard(
            icon: "thermometer.low",
            title: "Baseline Start",
            description: "Below this, Auto stays near the hardware minimum"
        ) {
            HStack {
                Slider(value: $autoBaselineStart, in: autoBaselineStartRange, step: 1)
                Text(String(format: "%.0f", autoBaselineStart) + "°")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 40)
            }
            .onChange(of: autoBaselineStart) { _, newValue in
                let clampedValue = min(newValue, autoThreshold - 1)
                if clampedValue != autoBaselineStart {
                    autoBaselineStart = clampedValue
                }
                viewModel.setAutoBaselineStart(clampedValue)
                syncAutoPreset()
            }
        }

        settingCard(
            icon: "thermometer.medium",
            title: "High Ramp Threshold",
            description: "Auto holds a fixed RPM until this temperature is sustained"
        ) {
            HStack {
                Slider(value: $autoThreshold, in: autoThresholdRange, step: 1)
                Text(String(format: "%.0f", autoThreshold) + "°")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 40)
            }
            .onChange(of: autoThreshold) { _, newValue in
                let clampedValue = max(newValue, autoBaselineStart + 1)
                if clampedValue != autoThreshold {
                    autoThreshold = clampedValue
                }
                viewModel.setAutoThreshold(clampedValue)
                syncAutoPreset()
            }
        }

        settingCard(
            icon: "fan",
            title: "Baseline RPM",
            description: "Fixed fan speed used between Baseline Start and High Ramp Threshold"
        ) {
            HStack {
                Slider(value: Binding(
                    get: { Double(autoBaselineSpeed) },
                    set: { autoBaselineSpeed = Int($0.rounded()) }
                ), in: autoBaselineSpeedRange, step: 100)
                Text("\(autoBaselineSpeed)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 52)
            }
            .onChange(of: autoBaselineSpeed) { _, newValue in
                viewModel.setAutoBaselineSpeed(newValue)
                syncAutoPreset()
            }
        }

        settingCard(
            icon: "hourglass",
            title: "High Ramp Delay",
            description: "How long temperature must stay above the threshold before fast ramping"
        ) {
            HStack {
                Slider(value: $autoHighRampDelay, in: autoHighRampDelayRange, step: 1)
                Text(String(format: "%.0f", autoHighRampDelay) + "s")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 40)
            }
            .onChange(of: autoHighRampDelay) { _, newValue in
                viewModel.setAutoHighRampDelay(newValue)
                syncAutoPreset()
            }
        }

        settingCard(
            icon: "fan.and.light.max",
            title: "Auto Max RPM",
            description: "Highest target Auto mode will request"
        ) {
            HStack {
                Slider(value: Binding(
                    get: { Double(autoMaxSpeed) },
                    set: { autoMaxSpeed = Int($0.rounded()) }
                ), in: autoMaxSpeedRange, step: 100)
                Text("\(autoMaxSpeed)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 52)
            }
            .onChange(of: autoMaxSpeed) { _, newValue in
                viewModel.setAutoMaxSpeed(newValue)
                syncAutoPreset()
            }
        }

        settingCard(
            icon: "dial.medium.fill",
            title: "Auto Aggressiveness",
            description: "Higher values ramp fan speed sooner and harder"
        ) {
            HStack {
                Slider(value: $autoAggressiveness, in: autoAggressivenessRange, step: 0.1)
                Text(String(format: "%.1f", autoAggressiveness) + "x")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 46)
            }
            .onChange(of: autoAggressiveness) { _, newValue in
                viewModel.setAutoAggressiveness(newValue)
                syncAutoPreset()
            }
        }
        
        SettingsSectionHeader(
            title: "Safety",
            subtitle: "Temperature alerts and automatic protection behaviors."
        )

        // High Temperature Alert
        settingCard(
            icon: "exclamationmark.triangle.fill",
            title: "High Temp Alert",
            description: "Alert threshold temperature (°C)"
        ) {
            HStack {
                Slider(value: $highTempAlert, in: 70...95, step: 1)
                Text(String(format: "%.0f", highTempAlert) + "°")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 40)
            }
            .onChange(of: highTempAlert) { oldValue, newValue in
                UserDefaults.standard.set(newValue, forKey: "highTempAlert")
                viewModel.highTempAlert = newValue
            }
        }
        
        // Enable Notifications
        settingToggleCard(
            icon: "bell.fill",
            title: "Notifications",
            description: "Show alerts for high temperature events",
            isOn: $enableNotifications
        )
        .onChange(of: enableNotifications) { oldValue, newValue in
            UserDefaults.standard.set(newValue, forKey: "enableNotifications")
            viewModel.enableNotifications = newValue
        }
        
        // Auto Switch Mode
        settingToggleCard(
            icon: "arrow.left.arrow.right",
            title: "High Temp Auto Switch",
            description: "Switch manual mode to Auto when temperatures spike",
            isOn: $autoSwitchMode
        )
        .onChange(of: autoSwitchMode) { oldValue, newValue in
            UserDefaults.standard.set(newValue, forKey: "autoSwitchMode")
            viewModel.autoSwitchMode = newValue
        }

        SettingsSectionHeader(
            title: "Support",
            subtitle: "Export diagnostics when something looks wrong."
        )

        settingCard(
            icon: "stethoscope",
            title: "Diagnostics",
            description: "Export a support snapshot or recent controller events"
        ) {
            HStack(spacing: 8) {
                Button("Export Diagnostics") {
                    _ = viewModel.exportDiagnostics()
                }
                Button("Export Events") {
                    _ = viewModel.exportControllerEvents()
                }
            }
            .buttonStyle(.bordered)
        }
        
        Spacer()
            .frame(height: 8)
    }
    
    @ViewBuilder
    private func settingCard<Content: View>(
        icon: String,
        title: String,
        description: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.blue.opacity(0.8))
                    .frame(width: 24, alignment: .center)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Text(description)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary.opacity(0.7))
                }
                
                Spacer()
            }
            
            content()
                .padding(.leading, 34)
        }
        .padding(12)
        .liquidGlass()
    }

    @ViewBuilder
    private func settingInlineControlCard<Content: View>(
        icon: String,
        title: String,
        description: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                settingsCardText(icon: icon, title: title, description: description)
                    .layoutPriority(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                content()
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    settingsCardText(icon: icon, title: title, description: description)
                    Spacer(minLength: 0)
                }

                content()
                    .padding(.leading, 34)
            }
        }
        .padding(12)
        .liquidGlass()
    }

    @ViewBuilder
    private func settingsCardText(
        icon: String,
        title: String,
        description: String
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.blue.opacity(0.8))
                .frame(width: 24, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Text(description)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var batteryBehaviorExplanationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Battery Behavior Details")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.primary)

            Text(BatteryAutoBehavior.detailedExplanation)
                .font(.system(size: 10))
                .foregroundColor(.secondary.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .liquidGlass()
    }

    @ViewBuilder
    private func settingToggleCard(
        icon: String,
        title: String,
        description: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.blue.opacity(0.8))
                .frame(width: 24, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Text(description)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.7))
            }

            Spacer(minLength: 16)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.checkbox)
                .controlSize(.regular)
        }
        .padding(12)
        .liquidGlass()
    }
    
    private func updateLaunchAtLogin(_ enabled: Bool) {
        LaunchAtLoginManager.shared.isEnabled = enabled
    }

    private func syncAutoPreset() {
        autoPreset = AutoControlPreset.matching(
            baselineStart: autoBaselineStart,
            threshold: autoThreshold,
            baselineSpeed: autoBaselineSpeed,
            highRampDelay: autoHighRampDelay,
            maxSpeed: autoMaxSpeed,
            aggressiveness: autoAggressiveness
        )
    }

    private func syncFromViewModel() {
        launchAtLogin = viewModel.launchAtLogin
        statusBarDisplayMode = viewModel.statusBarDisplayMode
        monitoringInterval = viewModel.activeMonitoringInterval
        enableNotifications = viewModel.enableNotifications
        highTempAlert = viewModel.highTempAlert
        autoSwitchMode = viewModel.autoSwitchMode
        autoBaselineStart = viewModel.autoBaselineStart
        autoThreshold = viewModel.autoThreshold
        autoBaselineSpeed = viewModel.autoBaselineSpeed
        autoHighRampDelay = viewModel.autoHighRampDelay
        autoMaxSpeed = viewModel.autoMaxSpeed
        autoAggressiveness = viewModel.autoAggressiveness
        batteryAutoBehavior = viewModel.batteryAutoBehavior
        syncAutoPreset()
    }

    private func applyAutoPreset(_ preset: AutoControlPreset) {
        guard
            let baselineStart = preset.baselineStart,
            let threshold = preset.threshold,
            let baselineSpeed = preset.baselineSpeed,
            let highRampDelay = preset.highRampDelay,
            let maxSpeed = preset.maxSpeed,
            let aggressiveness = preset.aggressiveness
        else {
            return
        }

        autoBaselineStart = baselineStart
        autoThreshold = threshold
        autoBaselineSpeed = baselineSpeed
        autoHighRampDelay = highRampDelay
        autoMaxSpeed = maxSpeed
        autoAggressiveness = aggressiveness
        autoPreset = preset

        viewModel.setAutoBaselineStart(baselineStart)
        viewModel.setAutoThreshold(threshold)
        viewModel.setAutoBaselineSpeed(baselineSpeed)
        viewModel.setAutoHighRampDelay(highRampDelay)
        viewModel.setAutoMaxSpeed(maxSpeed)
        viewModel.setAutoAggressiveness(aggressiveness)
    }
}

// MARK: - Settings Window View (for separate macOS window)
struct SettingsWindowView: View {
    @Binding var isOpen: Bool
    let viewModel: FanControlViewModel
    @State private var launchAtLogin = UserDefaults.standard.bool(forKey: "launchAtLogin")
    @State private var statusBarDisplayMode = UserDefaults.standard.string(forKey: "statusBarDisplayMode") ?? "temperature"
    @State private var monitoringInterval = UserDefaults.standard.double(forKey: "monitoringInterval") > 0 ? UserDefaults.standard.double(forKey: "monitoringInterval") : 1.0
    @State private var enableNotifications = UserDefaults.standard.bool(forKey: "enableNotifications")
    @State private var highTempAlert = UserDefaults.standard.double(forKey: "highTempAlert") > 0 ? UserDefaults.standard.double(forKey: "highTempAlert") : 85.0
    @State private var autoSwitchMode = UserDefaults.standard.bool(forKey: "autoSwitchMode")
    @State private var autoBaselineStart = UserDefaults.standard.double(forKey: "autoBaselineStart") > 0 ? UserDefaults.standard.double(forKey: "autoBaselineStart") : 42.0
    @State private var autoThreshold = UserDefaults.standard.double(forKey: "autoThreshold") > 0 ? UserDefaults.standard.double(forKey: "autoThreshold") : 50.0
    @State private var autoBaselineSpeed = UserDefaults.standard.integer(forKey: "autoBaselineSpeed") > 0 ? UserDefaults.standard.integer(forKey: "autoBaselineSpeed") : 3000
    @State private var autoHighRampDelay = UserDefaults.standard.object(forKey: "autoHighRampDelay") != nil ? UserDefaults.standard.double(forKey: "autoHighRampDelay") : 20.0
    @State private var autoMaxSpeed = UserDefaults.standard.integer(forKey: "autoMaxSpeed") > 0 ? UserDefaults.standard.integer(forKey: "autoMaxSpeed") : 4200
    @State private var autoAggressiveness = UserDefaults.standard.double(forKey: "autoAggressiveness") > 0 ? UserDefaults.standard.double(forKey: "autoAggressiveness") : 1.5
    @State private var batteryAutoBehavior = UserDefaultsManager.shared.batteryAutoBehavior
    @State private var autoPreset = AutoControlPreset.custom
    @State private var showBatteryBehaviorExplanation = false
    
    var body: some View {
        ZStack {
            // Liquid Glass Background
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                
                LinearGradient(
                    colors: [Color.blue.opacity(0.03), Color.purple.opacity(0.02)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header with Title and Close Button
                HStack(spacing: 12) {
                    Image(systemName: "gearshape.2")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.blue)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ffan Settings")
                            .font(.system(size: 18, weight: .bold))
                        Text("Customize your fan control experience")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        NSApplication.shared.windows.first(where: { $0.title == "ffan Settings" })?.close()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.secondary.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .help("Close (Cmd+W)")
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                
                Divider()
                    .padding(.horizontal)
                
                // Settings Content
                ScrollView {
                    VStack(spacing: 14) {
                        SettingsSectionHeader(
                            title: "Profile",
                            subtitle: "Model defaults and validation status for this Mac."
                        )

                        settingWindowCard(
                            icon: viewModel.isCurrentProfileValidated ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
                            title: "Model Defaults",
                            description: viewModel.currentProfileName
                        ) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(viewModel.currentModelName) · \(viewModel.currentModelIdentifier)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.primary)

                                Text(viewModel.currentProfileNotes)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text("Profile v\(viewModel.currentProfileVersion) · \(viewModel.currentProfileSource)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)

                                Text(viewModel.isCurrentProfileValidated ? "Validated model profile active" : "Conservative fallback profile active")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(viewModel.isCurrentProfileValidated ? .green : .orange)

                                Button("Reapply Profile Defaults") {
                                    viewModel.reapplyModelProfileDefaults()
                                    syncFromViewModel()
                                }
                                .font(.system(size: 11, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        SettingsSectionHeader(
                            title: "App",
                            subtitle: "Startup behavior and menu bar presentation."
                        )

                        settingWindowToggleCard(
                            icon: "rectangle.and.paperclip",
                            title: "Launch at Login",
                            description: "Automatically start the app when you log in",
                            isOn: $launchAtLogin
                        )
                        .onChange(of: launchAtLogin) { oldValue, newValue in
                            UserDefaults.standard.set(newValue, forKey: "launchAtLogin")
                            viewModel.launchAtLogin = newValue
                            LaunchAtLoginManager.shared.isEnabled = newValue
                        }
                        
                        settingWindowInlineControlCard(
                            icon: "menubar.rectangle",
                            title: "Menu Bar Display",
                            description: "What information to show in the menu bar"
                        ) {
                            Picker("", selection: $statusBarDisplayMode) {
                                Text("None").tag("none")
                                Text("Temperature").tag("temperature")
                                Text("Power Usage").tag("power")
                                Text("Fan Speed %").tag("fanSpeedPercentage")
                            }
                            .pickerStyle(.segmented)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .onChange(of: statusBarDisplayMode) { oldValue, newValue in
                            UserDefaults.standard.set(newValue, forKey: "statusBarDisplayMode")
                            viewModel.statusBarDisplayMode = newValue
                        }
                        
                        settingWindowCard(
                            icon: "timer",
                            title: "Monitoring Interval",
                            description: "How often to check temperatures (seconds)"
                        ) {
                            HStack {
                                Slider(value: $monitoringInterval, in: 0.5...5.0, step: 0.5)
                                Text(String(format: "%.1f", monitoringInterval) + "s")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 45)
                            }
                            .onChange(of: monitoringInterval) { oldValue, newValue in
                                viewModel.setMonitoringInterval(newValue)
                            }
                        }

                        SettingsSectionHeader(
                            title: "Auto",
                            subtitle: "Overall cooling posture and the staged fan curve."
                        )

                        settingWindowCard(
                            icon: "slider.horizontal.3",
                            title: "Auto Presets",
                            description: "Choose a profile or fine-tune the curve below"
                        ) {
                            AutoPresetSelector(selectedPreset: autoPreset, onSelect: applyAutoPreset)
                                .padding(.top, 2)
                        }

                        settingWindowInlineControlCard(
                            icon: "battery.100",
                            title: "Battery Auto Behavior",
                            description: BatteryAutoBehavior.inlineExplanation
                        ) {
                            VStack(alignment: .trailing, spacing: 6) {
                                Picker("", selection: $batteryAutoBehavior) {
                                    ForEach(BatteryAutoBehavior.allCases) { behavior in
                                        Text(behavior.title).tag(behavior)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 220)

                                Button(action: {
                                    showBatteryBehaviorExplanation.toggle()
                                }) {
                                    HStack(spacing: 4) {
                                        Text(showBatteryBehaviorExplanation ? "Hide details" : "What changes?")
                                        Image(systemName: showBatteryBehaviorExplanation ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 10, weight: .semibold))
                                    }
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .onChange(of: batteryAutoBehavior) { _, newValue in
                            viewModel.setBatteryAutoBehavior(newValue)
                        }

                        if showBatteryBehaviorExplanation {
                            batteryBehaviorExplanationWindowCard
                        }

                        settingWindowCard(
                            icon: "thermometer.low",
                            title: "Baseline Start",
                            description: "Below this, Auto stays near the hardware minimum"
                        ) {
                            HStack {
                                Slider(value: $autoBaselineStart, in: autoBaselineStartRange, step: 1)
                                Text(String(format: "%.0f", autoBaselineStart) + "°C")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 52)
                            }
                            .onChange(of: autoBaselineStart) { _, newValue in
                                let clampedValue = min(newValue, autoThreshold - 1)
                                if clampedValue != autoBaselineStart {
                                    autoBaselineStart = clampedValue
                                }
                                viewModel.setAutoBaselineStart(clampedValue)
                                syncAutoPreset()
                            }
                        }

                        settingWindowCard(
                            icon: "thermometer.medium",
                            title: "High Ramp Threshold",
                            description: "Auto holds a fixed RPM until this temperature is sustained"
                        ) {
                            HStack {
                                Slider(value: $autoThreshold, in: autoThresholdRange, step: 1)
                                Text(String(format: "%.0f", autoThreshold) + "°C")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 52)
                            }
                            .onChange(of: autoThreshold) { _, newValue in
                                let clampedValue = max(newValue, autoBaselineStart + 1)
                                if clampedValue != autoThreshold {
                                    autoThreshold = clampedValue
                                }
                                viewModel.setAutoThreshold(clampedValue)
                                syncAutoPreset()
                            }
                        }

                        settingWindowCard(
                            icon: "fan",
                            title: "Baseline RPM",
                            description: "Fixed fan speed used inside the warm band"
                        ) {
                            HStack {
                                Slider(value: Binding(
                                    get: { Double(autoBaselineSpeed) },
                                    set: { autoBaselineSpeed = Int($0.rounded()) }
                                ), in: autoBaselineSpeedRange, step: 100)
                                Text("\(autoBaselineSpeed)")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 60)
                            }
                            .onChange(of: autoBaselineSpeed) { _, newValue in
                                viewModel.setAutoBaselineSpeed(newValue)
                                syncAutoPreset()
                            }
                        }

                        settingWindowCard(
                            icon: "hourglass",
                            title: "High Ramp Delay",
                            description: "Time above the threshold before fast ramping is allowed"
                        ) {
                            HStack {
                                Slider(value: $autoHighRampDelay, in: autoHighRampDelayRange, step: 1)
                                Text(String(format: "%.0f", autoHighRampDelay) + "s")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 60)
                            }
                            .onChange(of: autoHighRampDelay) { _, newValue in
                                viewModel.setAutoHighRampDelay(newValue)
                                syncAutoPreset()
                            }
                        }

                        settingWindowCard(
                            icon: "fan.and.light.max",
                            title: "Auto Max RPM",
                            description: "Highest RPM target Auto mode will request"
                        ) {
                            HStack {
                                Slider(value: Binding(
                                    get: { Double(autoMaxSpeed) },
                                    set: { autoMaxSpeed = Int($0.rounded()) }
                                ), in: autoMaxSpeedRange, step: 100)
                                Text("\(autoMaxSpeed)")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 60)
                            }
                            .onChange(of: autoMaxSpeed) { _, newValue in
                                viewModel.setAutoMaxSpeed(newValue)
                                syncAutoPreset()
                            }
                        }

                        settingWindowCard(
                            icon: "dial.medium.fill",
                            title: "Auto Aggressiveness",
                            description: "Higher values react sooner and ramp harder"
                        ) {
                            HStack {
                                Slider(value: $autoAggressiveness, in: autoAggressivenessRange, step: 0.1)
                                Text(String(format: "%.1f", autoAggressiveness) + "x")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 52)
                            }
                            .onChange(of: autoAggressiveness) { _, newValue in
                                viewModel.setAutoAggressiveness(newValue)
                                syncAutoPreset()
                            }
                        }
                        
                        SettingsSectionHeader(
                            title: "Safety",
                            subtitle: "Alerts, automatic fallback, and protection behaviors."
                        )

                        settingWindowCard(
                            icon: "exclamationmark.triangle.fill",
                            title: "High Temp Alert Threshold",
                            description: "Temperature that triggers warnings (°C)"
                        ) {
                            HStack {
                                Slider(value: $highTempAlert, in: 70...95, step: 1)
                                Text(String(format: "%.0f", highTempAlert) + "°C")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 50)
                            }
                            .onChange(of: highTempAlert) { oldValue, newValue in
                                UserDefaults.standard.set(newValue, forKey: "highTempAlert")
                                viewModel.highTempAlert = newValue
                            }
                        }
                        
                        settingWindowToggleCard(
                            icon: "bell.fill",
                            title: "Notifications",
                            description: "Show system alerts for high temperature events",
                            isOn: $enableNotifications
                        )
                        .onChange(of: enableNotifications) { oldValue, newValue in
                            UserDefaults.standard.set(newValue, forKey: "enableNotifications")
                            viewModel.enableNotifications = newValue
                        }
                        
                        settingWindowToggleCard(
                            icon: "arrow.left.arrow.right",
                            title: "High Temp Auto Switch",
                            description: "Switch manual mode to Auto when temperatures spike",
                            isOn: $autoSwitchMode
                        )
                        .onChange(of: autoSwitchMode) { oldValue, newValue in
                            UserDefaults.standard.set(newValue, forKey: "autoSwitchMode")
                            viewModel.autoSwitchMode = newValue
                        }

                        SettingsSectionHeader(
                            title: "Support",
                            subtitle: "Export diagnostics when you need to debug a problem."
                        )

                        settingWindowCard(
                            icon: "stethoscope",
                            title: "Diagnostics",
                            description: "Export a support snapshot or recent controller events"
                        ) {
                            HStack(spacing: 8) {
                                Button("Export Diagnostics") {
                                    _ = viewModel.exportDiagnostics()
                                }
                                Button("Export Events") {
                                    _ = viewModel.exportControllerEvents()
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                        
                        Spacer()
                            .frame(height: 8)
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 16)
                }
                
                Divider()
                    .padding(.horizontal)
                
                // Footer Info
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary.opacity(0.7))
                    
                    Text("All changes apply immediately without restarting the app")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.8))
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
        }
        .frame(minWidth: 450, minHeight: 620)
        .onAppear {
            syncFromViewModel()
            if let window = NSApplication.shared.windows.first(where: { $0.title == "ffan Settings" }) {
                window.standardWindowButton(.closeButton)?.isHidden = false
                window.level = .floating
                window.makeKeyAndOrderFront(nil)
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
    }
    
    @ViewBuilder
    private func settingWindowCard<Content: View>(
        icon: String,
        title: String,
        description: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.blue.opacity(0.8))
                    .frame(width: 28, alignment: .center)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.7))
                }
                
                Spacer()
            }
            
            content()
                .padding(.leading, 40)
        }
        .padding(14)
        .liquidGlass()
    }

    @ViewBuilder
    private func settingWindowInlineControlCard<Content: View>(
        icon: String,
        title: String,
        description: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) {
                settingsWindowCardText(icon: icon, title: title, description: description)
                    .layoutPriority(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                content()
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    settingsWindowCardText(icon: icon, title: title, description: description)
                    Spacer(minLength: 0)
                }

                content()
                    .padding(.leading, 40)
            }
        }
        .padding(14)
        .liquidGlass()
    }

    @ViewBuilder
    private func settingsWindowCardText(
        icon: String,
        title: String,
        description: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.blue.opacity(0.8))
                .frame(width: 28, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)

                Text(description)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var batteryBehaviorExplanationWindowCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Battery Behavior Details")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primary)

            Text(BatteryAutoBehavior.detailedExplanation)
                .font(.system(size: 11))
                .foregroundColor(.secondary.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .liquidGlass()
    }

    @ViewBuilder
    private func settingWindowToggleCard(
        icon: String,
        title: String,
        description: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.blue.opacity(0.8))
                .frame(width: 28, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)

                Text(description)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary.opacity(0.7))
            }

            Spacer(minLength: 20)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.checkbox)
                .controlSize(.regular)
        }
        .padding(14)
        .liquidGlass()
    }

    private func syncAutoPreset() {
        autoPreset = AutoControlPreset.matching(
            baselineStart: autoBaselineStart,
            threshold: autoThreshold,
            baselineSpeed: autoBaselineSpeed,
            highRampDelay: autoHighRampDelay,
            maxSpeed: autoMaxSpeed,
            aggressiveness: autoAggressiveness
        )
    }

    private func syncFromViewModel() {
        launchAtLogin = viewModel.launchAtLogin
        statusBarDisplayMode = viewModel.statusBarDisplayMode
        monitoringInterval = viewModel.activeMonitoringInterval
        enableNotifications = viewModel.enableNotifications
        highTempAlert = viewModel.highTempAlert
        autoSwitchMode = viewModel.autoSwitchMode
        autoBaselineStart = viewModel.autoBaselineStart
        autoThreshold = viewModel.autoThreshold
        autoBaselineSpeed = viewModel.autoBaselineSpeed
        autoHighRampDelay = viewModel.autoHighRampDelay
        autoMaxSpeed = viewModel.autoMaxSpeed
        autoAggressiveness = viewModel.autoAggressiveness
        batteryAutoBehavior = viewModel.batteryAutoBehavior
        syncAutoPreset()
    }

    private func applyAutoPreset(_ preset: AutoControlPreset) {
        guard
            let baselineStart = preset.baselineStart,
            let threshold = preset.threshold,
            let baselineSpeed = preset.baselineSpeed,
            let highRampDelay = preset.highRampDelay,
            let maxSpeed = preset.maxSpeed,
            let aggressiveness = preset.aggressiveness
        else {
            return
        }

        autoBaselineStart = baselineStart
        autoThreshold = threshold
        autoBaselineSpeed = baselineSpeed
        autoHighRampDelay = highRampDelay
        autoMaxSpeed = maxSpeed
        autoAggressiveness = aggressiveness
        autoPreset = preset

        viewModel.setAutoBaselineStart(baselineStart)
        viewModel.setAutoThreshold(threshold)
        viewModel.setAutoBaselineSpeed(baselineSpeed)
        viewModel.setAutoHighRampDelay(highRampDelay)
        viewModel.setAutoMaxSpeed(maxSpeed)
        viewModel.setAutoAggressiveness(aggressiveness)
    }
}
