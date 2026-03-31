//
//  StatusBarManager.swift
//  ffan
//
//  Created by mohamad on 11/1/2026.
//  Animated status bar icon based on fan speed with dynamic display text
//

import AppKit
import SwiftUI
import Combine

class StatusBarManager: NSObject, ObservableObject, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var currentFanSpeed: Int = 0
    private var currentTemperature: Double?
    private var currentPowerWatts: Double?
    private var displayMode: String = "temperature"
    private let baseFanIcon = StatusBarManager.makeFanIcon(size: 16)
    private var lastDisplayText: String?
    private var popoverContentProvider: (() -> NSViewController)?
    @Published private(set) var isPopoverVisible = false
    
    func setupStatusBar() {
        DispatchQueue.main.async { [weak self] in
            self?.createStatusItem()
        }
    }
    
    private func createStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        guard let button = statusItem?.button else {
            return
        }
        
        // Set initial icon
        button.image = baseFanIcon
        button.image?.isTemplate = false // ensure visible regardless of system tint
        button.title = "--°"
        button.imagePosition = .imageLeft
        button.toolTip = "ffan"
        
        // Handle button click
        button.action = #selector(togglePopover)
        button.target = self
        
        // Create popover
        popover = NSPopover()
        popover?.behavior = .transient
        popover?.contentSize = NSSize(width: 340, height: 580)
        popover?.delegate = self
    }
    
    private static func makeFanIcon(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let center = NSPoint(x: size/2, y: size/2)
            let bladeLength: CGFloat = size * 0.42
            
            for i in 0..<3 {
                let angle = CGFloat(i) * 120 * .pi / 180
                
                let bladePath = NSBezierPath()
                let hubRadius: CGFloat = size * 0.15
                
                let endX = center.x + cos(angle) * bladeLength
                let endY = center.y + sin(angle) * bladeLength
                
                let leftAngle = angle - 0.35
                let leftStartX = center.x + cos(leftAngle) * hubRadius
                let leftStartY = center.y + sin(leftAngle) * hubRadius
                let leftEndX = center.x + cos(angle - 0.2) * bladeLength * 0.9
                let leftEndY = center.y + sin(angle - 0.2) * bladeLength * 0.9
                
                let rightAngle = angle + 0.35
                let rightStartX = center.x + cos(rightAngle) * hubRadius
                let rightStartY = center.y + sin(rightAngle) * hubRadius
                let rightEndX = center.x + cos(angle + 0.15) * bladeLength * 0.95
                let rightEndY = center.y + sin(angle + 0.15) * bladeLength * 0.95
                
                bladePath.move(to: NSPoint(x: leftStartX, y: leftStartY))
                bladePath.curve(to: NSPoint(x: leftEndX, y: leftEndY),
                               controlPoint1: NSPoint(x: center.x + cos(angle - 0.25) * bladeLength * 0.5,
                                                     y: center.y + sin(angle - 0.25) * bladeLength * 0.5),
                               controlPoint2: NSPoint(x: leftEndX, y: leftEndY))
                
                bladePath.curve(to: NSPoint(x: rightEndX, y: rightEndY),
                               controlPoint1: NSPoint(x: endX, y: endY),
                               controlPoint2: NSPoint(x: rightEndX, y: rightEndY))
                
                bladePath.curve(to: NSPoint(x: rightStartX, y: rightStartY),
                               controlPoint1: NSPoint(x: center.x + cos(angle + 0.2) * bladeLength * 0.5,
                                                     y: center.y + sin(angle + 0.2) * bladeLength * 0.5),
                               controlPoint2: NSPoint(x: rightStartX, y: rightStartY))
                
                bladePath.close()
                
                NSColor.black.setFill()
                bladePath.fill()
            }
            
            let hubSize = size * 0.3
            let hubPath = NSBezierPath(ovalIn: NSRect(x: center.x - hubSize/2,
                                                       y: center.y - hubSize/2,
                                                       width: hubSize,
                                                       height: hubSize))
            NSColor.black.setFill()
            hubPath.fill()
            
            return true
        }
        
        image.isTemplate = true
        return image
    }
    
    func setPopoverContent<Content: View>(_ content: @escaping () -> Content) {
        DispatchQueue.main.async { [weak self] in
            self?.popoverContentProvider = {
                NSHostingController(rootView: content())
            }
        }
    }
    
    func updateIcon(fanSpeed: Int, temperature: Double?, powerWatts: Double? = nil) {
        DispatchQueue.main.async { [weak self] in
            self?.currentFanSpeed = fanSpeed
            self?.currentTemperature = temperature
            self?.currentPowerWatts = powerWatts
            self?.updateIconImage()
            self?.updateDisplay()
        }
    }
    
    func setDisplayMode(_ mode: String) {
        DispatchQueue.main.async { [weak self] in
            self?.displayMode = mode
            if let button = self?.statusItem?.button {
                if mode == "none" {
                    button.title = ""
                    button.imagePosition = .imageOnly
                } else {
                    button.imagePosition = .imageLeft
                }
            }
            self?.updateDisplay()
        }
    }
    
    private func updateDisplay() {
        guard let button = statusItem?.button else { return }
        
        // Update button title based on display mode
        let text = getDisplayText()
        guard text != lastDisplayText else { return }
        lastDisplayText = text
        // Use a compact font for the title to reduce visual length
        if text.isEmpty {
            button.title = ""
            button.attributedTitle = NSAttributedString(string: "")
        } else {
            button.title = ""
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .regular)
            ]
            button.attributedTitle = NSAttributedString(string: text, attributes: attrs)
        }
    }
    
    private func getDisplayText() -> String {
        switch displayMode {
        case "none":
            return ""
        case "temperature":
            if let temp = currentTemperature {
                return String(format: "%.0f°", temp)
            }
            return "--°"
        case "power":
            // Prefer showing battery power in Watts when available
            if let pw = currentPowerWatts {
                return String(format: "%.1fW", pw)
            }
            // Fallback to fan percent if power not available
            let percentage = Int((Double(currentFanSpeed) / 6500.0) * 100)
            return "\(percentage)%"
        case "fanSpeedPercentage":
            let percentage = Int((Double(currentFanSpeed) / 6500.0) * 100)
            return "\(percentage)%"
        default:
            if let temp = currentTemperature {
                return String(format: "%.0f°", temp)
            }
            return "--°"
        }
    }
    
    private func updateIconImage() {
        guard let button = statusItem?.button else { return }
        if button.image == nil {
            button.image = baseFanIcon
            button.image?.isTemplate = false
        }
    }
    
    @objc private func togglePopover() {
        guard let button = statusItem?.button,
              let popover = popover else {
            return
        }
        
        if popover.isShown {
            popover.performClose(nil)
        } else {
            attachPopoverContentIfNeeded()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
    
    func closePopover() {
        popover?.performClose(nil)
    }

    private func attachPopoverContentIfNeeded() {
        guard popover?.contentViewController == nil else { return }
        popover?.contentViewController = popoverContentProvider?()
    }

    private func detachPopoverContent() {
        popover?.contentViewController = nil
    }

    func popoverWillShow(_ notification: Notification) {
        isPopoverVisible = true
    }

    func popoverDidClose(_ notification: Notification) {
        isPopoverVisible = false
        detachPopoverContent()
    }
    
}
