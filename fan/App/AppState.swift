//
//  AppState.swift
//  ffan
//
//  Created by Codex on 31/3/2026.
//

import Foundation
import Combine

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    let viewModel: FanControlViewModel

    private init() {
        viewModel = FanControlViewModel()
    }
}
