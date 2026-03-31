//
//  ModelProfileManager.swift
//  ffan
//
//  Created by Codex on 31/3/2026.
//

import Foundation

struct ModelAutoDefaults: Equatable {
    let baselineStart: Double
    let threshold: Double
    let baselineSpeed: Int
    let highRampDelay: Double
    let maxSpeed: Int
    let aggressiveness: Double
}

struct ModelProfile: Equatable {
    let identifier: String
    let marketingName: String
    let profileName: String
    let profileVersion: Int
    let profileSource: String
    let isValidated: Bool
    let notes: String
    let autoDefaults: ModelAutoDefaults
}

final class ModelProfileManager {
    static let shared = ModelProfileManager()

    private let defaults = UserDefaults.standard
    private let appliedProfileVersion = 2

    private init() {}

    func bootstrapDefaultsIfNeeded() {
        let profile = currentProfile()
        let currentMachine = currentModelIdentifier()

        let lastAppliedVersion = defaults.integer(forKey: "modelProfileDefaultsVersion")
        let lastAppliedMachine = defaults.string(forKey: "modelProfileDefaultsMachine")

        guard shouldApplyDefaults(
            for: profile,
            currentMachine: currentMachine,
            lastAppliedMachine: lastAppliedMachine,
            lastAppliedVersion: lastAppliedVersion
        ) else {
            persistCurrentProfileMetadata(profile)
            return
        }

        persist(profile)
    }

    func currentProfile() -> ModelProfile {
        profile(for: currentModelIdentifier())
    }

    func profile(for machine: String) -> ModelProfile {
        let normalizedMachine = machine.isEmpty ? "Unknown Mac" : machine

        switch normalizedMachine {
        case "Mac17,6":
            return ModelProfile(
                identifier: normalizedMachine,
                marketingName: "MacBook Pro (Apple M5 Max)",
                profileName: "Validated Cooler Builds",
                profileVersion: 2,
                profileSource: "Directly tuned on this hardware",
                isValidated: true,
                notes: "Validated on this model family for cooler chassis bias during sustained development workloads.",
                autoDefaults: ModelAutoDefaults(
                    baselineStart: 42.0,
                    threshold: 50.0,
                    baselineSpeed: 3000,
                    highRampDelay: 18.0,
                    maxSpeed: 5600,
                    aggressiveness: 1.7
                )
            )
        case "Mac17,2", "Mac17,3", "Mac17,4", "Mac17,5":
            return ModelProfile(
                identifier: normalizedMachine,
                marketingName: "MacBook Pro (Apple Silicon M5 family)",
                profileName: "Family Cooler Builds",
                profileVersion: 2,
                profileSource: "Family-tuned fallback",
                isValidated: false,
                notes: "Tuned for the broader M5 MacBook Pro family. Not directly validated on this exact machine.",
                autoDefaults: ModelAutoDefaults(
                    baselineStart: 42.0,
                    threshold: 51.0,
                    baselineSpeed: 2900,
                    highRampDelay: 20.0,
                    maxSpeed: 5400,
                    aggressiveness: 1.6
                )
            )
        case _ where normalizedMachine.hasPrefix("Mac16,"):
            return ModelProfile(
                identifier: normalizedMachine,
                marketingName: "MacBook Pro (Apple Silicon family)",
                profileName: "Apple Silicon MBP Fallback",
                profileVersion: 1,
                profileSource: "Family-tuned fallback",
                isValidated: false,
                notes: "Tuned fallback for recent Apple Silicon MacBook Pro models with active cooling.",
                autoDefaults: ModelAutoDefaults(
                    baselineStart: 43.0,
                    threshold: 52.0,
                    baselineSpeed: 2800,
                    highRampDelay: 22.0,
                    maxSpeed: 5000,
                    aggressiveness: 1.4
                )
            )
        case _ where normalizedMachine.hasPrefix("Mac15,"):
            return ModelProfile(
                identifier: normalizedMachine,
                marketingName: "MacBook Pro (Apple Silicon family)",
                profileName: "Apple Silicon MBP Fallback",
                profileVersion: 1,
                profileSource: "Family-tuned fallback",
                isValidated: false,
                notes: "Tuned fallback for Apple Silicon MacBook Pro models. Conservative until the exact model is validated.",
                autoDefaults: ModelAutoDefaults(
                    baselineStart: 43.0,
                    threshold: 53.0,
                    baselineSpeed: 2700,
                    highRampDelay: 22.0,
                    maxSpeed: 4800,
                    aggressiveness: 1.3
                )
            )
        default:
            return ModelProfile(
                identifier: normalizedMachine,
                marketingName: humanReadableModelName(for: normalizedMachine),
                profileName: "Conservative Fallback",
                profileVersion: 1,
                profileSource: "Generic safe fallback",
                isValidated: false,
                notes: "Conservative fallback for unvalidated Macs. Safe starting point until this model is tuned directly.",
                autoDefaults: ModelAutoDefaults(
                    baselineStart: 44.0,
                    threshold: 54.0,
                    baselineSpeed: 2600,
                    highRampDelay: 24.0,
                    maxSpeed: 4200,
                    aggressiveness: 1.1
                )
            )
        }
    }

    func currentModelIdentifier() -> String {
        sysctlString(for: "hw.model") ?? "Unknown Mac"
    }

    private func shouldApplyDefaults(
        for currentProfile: ModelProfile,
        currentMachine: String,
        lastAppliedMachine: String?,
        lastAppliedVersion: Int
    ) -> Bool {
        let storedProfileIdentifier = defaults.string(forKey: "modelProfileIdentifier")
        let hasStoredProfileMetadata = storedProfileIdentifier != nil
        let savedDefaults = currentSavedAutoDefaults()
        let lastAppliedProfile = self.profile(for: lastAppliedMachine ?? currentMachine)

        if let savedDefaults {
            let savedDefaultsMatchLastAppliedProfile = savedDefaults == lastAppliedProfile.autoDefaults
            if hasStoredProfileMetadata && savedDefaultsMatchLastAppliedProfile {
                return lastAppliedVersion < appliedProfileVersion
                    || lastAppliedMachine != currentMachine
                    || storedProfileIdentifier != currentProfile.identifier
            }

            return !hasStoredProfileMetadata
        }

        if lastAppliedVersion < appliedProfileVersion || !hasStoredProfileMetadata {
            return true
        }

        return lastAppliedMachine != currentMachine || storedProfileIdentifier != currentProfile.identifier
    }

    @discardableResult
    func forceApplyCurrentProfile() -> ModelProfile {
        let profile = currentProfile()
        persist(profile)
        return profile
    }

    private func apply(_ autoDefaults: ModelAutoDefaults) {
        defaults.set(autoDefaults.baselineStart, forKey: "autoBaselineStart")
        defaults.set(autoDefaults.threshold, forKey: "autoThreshold")
        defaults.set(autoDefaults.baselineSpeed, forKey: "autoBaselineSpeed")
        defaults.set(autoDefaults.highRampDelay, forKey: "autoHighRampDelay")
        defaults.set(autoDefaults.maxSpeed, forKey: "autoMaxSpeed")
        defaults.set(autoDefaults.aggressiveness, forKey: "autoAggressiveness")
    }

    private func persistCurrentProfileMetadata(_ profile: ModelProfile) {
        defaults.set(profile.identifier, forKey: "modelProfileIdentifier")
        defaults.set(profile.profileName, forKey: "modelProfileName")
        defaults.set(profile.profileVersion, forKey: "modelProfileVersion")
        defaults.set(profile.profileSource, forKey: "modelProfileSource")
        defaults.set(profile.notes, forKey: "modelProfileNotes")
        defaults.set(profile.isValidated, forKey: "modelProfileValidated")
    }

    private func persist(_ profile: ModelProfile) {
        apply(profile.autoDefaults)
        defaults.set(appliedProfileVersion, forKey: "modelProfileDefaultsVersion")
        defaults.set(currentModelIdentifier(), forKey: "modelProfileDefaultsMachine")
        persistCurrentProfileMetadata(profile)
    }

    private func currentSavedAutoDefaults() -> ModelAutoDefaults? {
        guard
            let baselineStart = defaults.object(forKey: "autoBaselineStart") as? Double,
            let threshold = defaults.object(forKey: "autoThreshold") as? Double,
            let baselineSpeed = defaults.object(forKey: "autoBaselineSpeed") as? Int,
            let highRampDelay = defaults.object(forKey: "autoHighRampDelay") as? Double,
            let maxSpeed = defaults.object(forKey: "autoMaxSpeed") as? Int,
            let aggressiveness = defaults.object(forKey: "autoAggressiveness") as? Double
        else {
            return nil
        }

        return ModelAutoDefaults(
            baselineStart: baselineStart,
            threshold: threshold,
            baselineSpeed: baselineSpeed,
            highRampDelay: highRampDelay,
            maxSpeed: maxSpeed,
            aggressiveness: aggressiveness
        )
    }

    private func sysctlString(for key: String) -> String? {
        var size: size_t = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 1 else { return nil }

        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(key, &buffer, &size, nil, 0) == 0 else { return nil }

        return String(cString: buffer)
    }

    private func humanReadableModelName(for identifier: String) -> String {
        if identifier.hasPrefix("Mac") {
            return "Mac (\(identifier))"
        }
        return identifier
    }
}
