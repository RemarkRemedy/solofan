//
//  PermissionsManager.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Safe helper checks plus optional one-time trusted helper install.
//

import Foundation
import Combine
import AppKit

class PermissionsManager: ObservableObject {
    static let shared = PermissionsManager()

    @Published var isHelperInstalled = false
    @Published var isTrustedHelperInstalled = false
    @Published var trustedHelperNeedsUpdate = false

    private let trustedHelperPath = "/usr/local/bin/solofan-safe-helper"
    private let trustedSudoersPath = "/etc/sudoers.d/solofan-safe-helper"

    private init() {
        apply(installationState())
        checkInstallation()
    }

    var bundledHelperURL: URL? {
        Bundle.main.url(forResource: "smc-helper", withExtension: nil)
    }

    var trustedHelperURL: URL {
        URL(fileURLWithPath: trustedHelperPath)
    }

    func checkInstallation() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let state = self.installationState()

            DispatchQueue.main.async {
                self.apply(state)
            }
        }
    }

    private struct InstallationState {
        let helperInstalled: Bool
        let trustedHelperInstalled: Bool
        let trustedHelperNeedsUpdate: Bool
    }

    private func installationState() -> InstallationState {
        let helperExists = bundledHelperURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        let trustedHelperExists = FileManager.default.fileExists(atPath: trustedHelperPath)
        let trustedSudoersExists = FileManager.default.fileExists(atPath: trustedSudoersPath)
        let trustedMatchesBundled = trustedHelperExists && helperExists && trustedHelperMatchesBundled()
        let trustedExists = trustedHelperExists && trustedSudoersExists && trustedMatchesBundled

        return InstallationState(
            helperInstalled: helperExists,
            trustedHelperInstalled: trustedExists,
            trustedHelperNeedsUpdate: trustedHelperExists && trustedSudoersExists && !trustedMatchesBundled
        )
    }

    private func apply(_ state: InstallationState) {
        isHelperInstalled = state.helperInstalled
        isTrustedHelperInstalled = state.trustedHelperInstalled
        trustedHelperNeedsUpdate = state.trustedHelperNeedsUpdate
    }

    func installTrustedHelper(completion: @escaping (Bool, String?) -> Void) {
        guard let bundledHelperURL = bundledHelperURL else {
            completion(false, "Bundled smc-helper is missing. Rebuild the app first.")
            return
        }

        let helperPath = bundledHelperURL.path
        let sudoersLine = "%admin ALL=(root) NOPASSWD: \(trustedHelperPath)"
        let command = """
        mkdir -p /usr/local/bin /etc/sudoers.d && \
        cp -f \(shellEscape(helperPath)) \(shellEscape(trustedHelperPath)) && \
        chown root:wheel \(shellEscape(trustedHelperPath)) && \
        chmod 755 \(shellEscape(trustedHelperPath)) && \
        printf %s\\\\n \(shellEscape(sudoersLine)) > \(shellEscape(trustedSudoersPath)) && \
        chown root:wheel \(shellEscape(trustedSudoersPath)) && \
        chmod 440 \(shellEscape(trustedSudoersPath))
        """

        runPrivileged(command: command) { [weak self] success, error in
            self?.checkInstallation()
            completion(success, error)
        }
    }

    func runPrivileged(command: String, completion: @escaping (Bool, String?) -> Void) {
        let scriptSource = "do shell script \(appleScriptString(command)) with administrator privileges"

        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            if let scriptObject = NSAppleScript(source: scriptSource) {
                _ = scriptObject.executeAndReturnError(&error)

                DispatchQueue.main.async {
                    if let error = error {
                        let message = error["NSAppleScriptErrorMessage"] as? String ?? "Unknown authorization error"
                        completion(false, message)
                    } else {
                        completion(true, nil)
                    }
                }
            } else {
                DispatchQueue.main.async {
                    completion(false, "Failed to create authorization script")
                }
            }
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

    private func trustedHelperMatchesBundled() -> Bool {
        guard
            let bundledHelperURL,
            let bundledData = try? Data(contentsOf: bundledHelperURL),
            let trustedData = try? Data(contentsOf: trustedHelperURL)
        else {
            return false
        }

        return bundledData == trustedData
    }
}
