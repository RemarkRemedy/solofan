//
//  NotificationManager.swift
//  ffan
//
//  Created by Codex on 31/3/2026.
//

import Foundation
import UserNotifications

final class NotificationManager {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    private init() {}

    func deliverHighTemperatureAlert(_ temperature: Double) {
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }

            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                self.postHighTemperatureAlert(temperature)
            case .notDetermined:
                self.center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    guard granted else { return }
                    self.postHighTemperatureAlert(temperature)
                }
            case .denied:
                break
            @unknown default:
                break
            }
        }
    }

    private func postHighTemperatureAlert(_ temperature: Double) {
        let content = UNMutableNotificationContent()
        content.title = "High Temperature Alert"
        content.subtitle = String(format: "Peak temperature: %.1f°C", temperature)
        content.body = "Consider switching to Auto mode or reducing your workload."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "solofan.high-temp.\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )

        center.add(request)
    }
}

