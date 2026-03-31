//
//  FanSpeedView.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Enhanced UI with debounced slider
//

import SwiftUI
import Combine

struct FanSpeedView: View {
    @ObservedObject var viewModel: FanControlViewModel
    @State private var localSpeed: Double = 2000
    @State private var isApplying: Bool = false
    @State private var debounceTask: Task<Void, Never>?
    
    // Use computed properties for safe bounds
    private var sliderMin: Double { 1000 }
    private var sliderMax: Double { 6500 }
    
    var body: some View {
        VStack(spacing: 14) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "fan.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.blue.opacity(0.7))
                    
                    Text("Fan Speed")
                        .font(.system(size: 14, weight: .semibold))
                }
                
                Spacer()
                
                if viewModel.numberOfFans > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 6))
                            .foregroundColor(.green)
                        Text("\(viewModel.numberOfFans) fan\(viewModel.numberOfFans > 1 ? "s" : "")")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            // Current speed display
            HStack(alignment: .center, spacing: 16) {
                // RPM Display
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(viewModel.currentFanSpeed)")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.primary, .primary.opacity(0.7)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    
                    Text("RPM")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Speed gauge
                SpeedGauge(percentage: safePercentage)
                    .frame(width: 56, height: 56)
            }
            
            // Speed slider (manual mode only)
            if viewModel.controlMode == .manual {
                VStack(spacing: 10) {
                    // Slider with debounce
                    Slider(
                        value: $localSpeed,
                        in: sliderMin...sliderMax,
                        step: 100
                    )
                    .accentColor(.blue)
                    .onChange(of: localSpeed) { _, newValue in
                        // Cancel previous debounce task
                        debounceTask?.cancel()
                        
                        // Start new debounce (1 second delay)
                        debounceTask = Task {
                            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
                            
                            if !Task.isCancelled && Int(newValue) != viewModel.manualSpeed {
                                await MainActor.run {
                                    isApplying = true
                                    viewModel.setManualSpeed(Int(newValue))
                                }
                            }
                        }
                    }
                    .onChange(of: viewModel.manualSpeed) { _, newValue in
                        // Only update if significantly different to avoid layout loops
                        let clampedValue = Double(max(Int(sliderMin), min(Int(sliderMax), newValue)))
                        if abs(localSpeed - clampedValue) > 1 {
                            localSpeed = clampedValue
                        }
                        isApplying = false
                    }
                    .onChange(of: viewModel.controlMode) { _, newMode in
                        guard newMode != .manual else { return }
                        debounceTask?.cancel()
                        debounceTask = nil
                        isApplying = false
                    }
                    .task {
                        // Initialize localSpeed after view is set up (safer than onAppear)
                        localSpeed = Double(max(Int(sliderMin), min(Int(sliderMax), viewModel.manualSpeed)))
                    }
                    .onDisappear {
                        debounceTask?.cancel()
                        debounceTask = nil
                        isApplying = false
                    }
                    
                    // Labels
                    HStack {
                        Text("\(Int(sliderMin))")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        HStack(spacing: 4) {
                            if isApplying {
                                ProgressView()
                                    .scaleEffect(0.6)
                                    .frame(width: 10, height: 10)
                            }
                            Text("Target: \(Int(localSpeed)) RPM")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Int(localSpeed) != viewModel.manualSpeed ? .orange : .secondary)
                        }
                        
                        Spacer()
                        
                        Text("\(Int(sliderMax))")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
                }
            } else if viewModel.controlMode == .automatic {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.15))
                                .frame(width: 32, height: 32)
                            
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 14))
                                .foregroundColor(.green)
                        }
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto Control")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(viewModel.autoStateTitle + autoDelaySuffix)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.green.opacity(0.85))
                            Text(viewModel.autoStateDetail)
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Image(systemName: "bolt.shield.fill")
                            .foregroundColor(.green.opacity(0.75))
                            .font(.system(size: 16))
                    }
                    
                    HStack(spacing: 12) {
                        autoMetric(title: "State", value: viewModel.autoStateTitle)
                        autoMetric(title: "Filtered", value: filteredTemperatureText)
                        autoMetric(title: "Target", value: autoTargetText)
                        autoMetric(title: "Baseline", value: "\(viewModel.autoBaselineSpeed)")
                        autoMetric(title: "Delay", value: delayMetricText)
                    }
                }
                .padding(10)
                .background(Color.green.opacity(0.08))
                .cornerRadius(10)
            } else {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color.secondary.opacity(0.12))
                            .frame(width: 32, height: 32)

                        Image(systemName: "gearshape.2.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("System Control")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                        Text("macOS controls the fans with no background writes from this app.")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(.secondary.opacity(0.7))
                        .font(.system(size: 16))
                }
                .padding(10)
                .background(Color.secondary.opacity(0.08))
                .cornerRadius(10)
            }
        }
        .padding(14)
        .liquidGlass()
        .onDisappear {
            debounceTask?.cancel()
            debounceTask = nil
            isApplying = false
        }
    }
    
    // Safe percentage calculation
    private var safePercentage: Double {
        let percent = viewModel.getFanSpeedPercent()
        if percent.isNaN || percent.isInfinite {
            return 0
        }
        return max(0, min(1, percent))
    }

    private var filteredTemperatureText: String {
        guard let filtered = viewModel.filteredTemperature else { return "--" }
        return String(format: "%.1f°C", filtered)
    }

    private var autoTargetText: String {
        let target = viewModel.autoTargetSpeed
        return target > 0 ? "\(target)" : "--"
    }

    private var autoDelaySuffix: String {
        guard viewModel.autoDelayRemainingSeconds > 0 else { return "" }
        return " · \(viewModel.autoDelayRemainingSeconds)s"
    }

    private var delayMetricText: String {
        if viewModel.autoDelayRemainingSeconds > 0 {
            return "\(viewModel.autoDelayRemainingSeconds)s"
        }
        return "\(Int(viewModel.autoHighRampDelay))s"
    }

    @ViewBuilder
    private func autoMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Speed Gauge

struct SpeedGauge: View {
    let percentage: Double
    
    private var safePercentage: Double {
        if percentage.isNaN || percentage.isInfinite {
            return 0
        }
        return max(0, min(1, percentage))
    }
    
    var body: some View {
        ZStack {
            // Background circle
            Circle()
                .stroke(Color.gray.opacity(0.15), lineWidth: 5)
            
            // Progress arc
            Circle()
                .trim(from: 0, to: safePercentage)
                .stroke(
                    AngularGradient(
                        colors: [gaugeColor.opacity(0.5), gaugeColor],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            
            // Center content
            VStack(spacing: 0) {
                Text("\(Int(safePercentage * 100))")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(gaugeColor)
                Text("%")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private var gaugeColor: Color {
        if safePercentage < 0.3 {
            return .blue
        } else if safePercentage < 0.6 {
            return .green
        } else if safePercentage < 0.8 {
            return .orange
        } else {
            return .red
        }
    }
}

#Preview {
    FanSpeedView(viewModel: FanControlViewModel())
        .padding()
        .background(Color.black)
}
