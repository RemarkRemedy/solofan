//
//  DiagnosticsExporter.swift
//  ffan
//
//  Created by Codex on 31/3/2026.
//

import Foundation

struct DiagnosticsSnapshot {
    let generatedAt: Date
    let appVersion: String
    let modelIdentifier: String
    let modelName: String
    let profileName: String
    let profileVersion: Int
    let profileSource: String
    let profileNotes: String
    let profileValidated: Bool
    let helperInstalled: Bool
    let trustedHelperInstalled: Bool
    let trustedHelperNeedsUpdate: Bool
    let controlMode: String
    let batteryAutoBehavior: String
    let activeMonitoringInterval: TimeInterval
    let cpuTemperature: Double?
    let gpuTemperature: Double?
    let filteredTemperature: Double?
    let fanSpeeds: [Int]
    let fanMinSpeeds: [Int]
    let fanMaxSpeeds: [Int]
    let currentFanSpeed: Int
    let autoTargetSpeed: Int
    let autoStateTitle: String
    let autoStateDetail: String
    let autoDelayRemainingSeconds: Int
    let autoBaselineStart: Double
    let autoThreshold: Double
    let autoBaselineSpeed: Int
    let autoHighRampDelay: Double
    let autoMaxSpeed: Int
    let autoAggressiveness: Double
    let batterySummary: String
    let statusMessage: String
    let lastError: String?
    let recentEvents: [FanController.FanControllerEvent]
}

final class DiagnosticsExporter {
    static let shared = DiagnosticsExporter()

    private init() {}

    func exportDiagnostics(_ snapshot: DiagnosticsSnapshot) throws -> URL {
        let fileURL = exportURL(prefix: "solofan-diagnostics", fileExtension: "txt")
        try renderDiagnostics(snapshot).write(to: fileURL, atomically: true, encoding: .utf8)
        return fileURL
    }

    func exportControllerEvents(_ events: [FanController.FanControllerEvent]) throws -> URL {
        let fileURL = exportURL(prefix: "solofan-events", fileExtension: "log")
        try renderEvents(events).write(to: fileURL, atomically: true, encoding: String.Encoding.utf8)
        return fileURL
    }

    private func exportURL(prefix: String, fileExtension: String) -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let timestamp = formatter.string(from: Date())
        let baseDirectory = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return baseDirectory.appendingPathComponent("\(prefix)-\(timestamp).\(fileExtension)")
    }

    private func renderDiagnostics(_ snapshot: DiagnosticsSnapshot) -> String {
        let formatter = ISO8601DateFormatter()
        var lines: [String] = [
            "solofan diagnostics",
            "generated_at: \(formatter.string(from: snapshot.generatedAt))",
            "app_version: \(snapshot.appVersion)",
            "",
            "[model]",
            "identifier: \(snapshot.modelIdentifier)",
            "name: \(snapshot.modelName)",
            "profile: \(snapshot.profileName)",
            "profile_version: \(snapshot.profileVersion)",
            "profile_source: \(snapshot.profileSource)",
            "profile_validated: \(snapshot.profileValidated)",
            "profile_notes: \(snapshot.profileNotes)",
            "",
            "[helper]",
            "bundled_helper_present: \(snapshot.helperInstalled)",
            "trusted_helper_installed: \(snapshot.trustedHelperInstalled)",
            "trusted_helper_needs_update: \(snapshot.trustedHelperNeedsUpdate)",
            "",
            "[runtime]",
            "control_mode: \(snapshot.controlMode)",
            "battery_auto_behavior: \(snapshot.batteryAutoBehavior)",
            String(format: "active_monitoring_interval: %.1fs", snapshot.activeMonitoringInterval),
            "status_message: \(snapshot.statusMessage)",
            "last_error: \(snapshot.lastError ?? "none")",
            "",
            "[auto]",
            "state: \(snapshot.autoStateTitle)",
            "detail: \(snapshot.autoStateDetail)",
            "delay_remaining_seconds: \(snapshot.autoDelayRemainingSeconds)",
            String(format: "baseline_start_c: %.1f", snapshot.autoBaselineStart),
            String(format: "threshold_c: %.1f", snapshot.autoThreshold),
            "baseline_speed_rpm: \(snapshot.autoBaselineSpeed)",
            String(format: "high_ramp_delay_s: %.1f", snapshot.autoHighRampDelay),
            "max_speed_rpm: \(snapshot.autoMaxSpeed)",
            String(format: "aggressiveness: %.1f", snapshot.autoAggressiveness),
            "target_speed_rpm: \(snapshot.autoTargetSpeed)",
            "",
            "[sensors]",
            "cpu_temperature_c: \(format(optional: snapshot.cpuTemperature))",
            "gpu_temperature_c: \(format(optional: snapshot.gpuTemperature))",
            "filtered_temperature_c: \(format(optional: snapshot.filteredTemperature))",
            "current_fan_speed_rpm: \(snapshot.currentFanSpeed)",
            "fan_speeds_rpm: \(snapshot.fanSpeeds.map(String.init).joined(separator: ", "))",
            "fan_min_speeds_rpm: \(snapshot.fanMinSpeeds.map(String.init).joined(separator: ", "))",
            "fan_max_speeds_rpm: \(snapshot.fanMaxSpeeds.map(String.init).joined(separator: ", "))",
            "",
            "[battery]",
            snapshot.batterySummary,
            "",
            "[recent_events]"
        ]

        lines.append(contentsOf: snapshot.recentEvents.map(renderEvent))
        return lines.joined(separator: "\n")
    }

    private func renderEvents(_ events: [FanController.FanControllerEvent]) -> String {
        events.map(renderEvent).joined(separator: "\n")
    }

    private func renderEvent(_ event: FanController.FanControllerEvent) -> String {
        let formatter = ISO8601DateFormatter()
        return "\(formatter.string(from: event.timestamp)) [\(event.category)] \(event.message)"
    }

    private func format(optional value: Double?) -> String {
        guard let value else { return "n/a" }
        return String(format: "%.1f", value)
    }
}
