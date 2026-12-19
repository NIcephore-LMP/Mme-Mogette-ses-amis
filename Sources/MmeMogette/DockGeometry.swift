import AppKit
import ApplicationServices

/// Où se trouve le Dock, sur quel écran, et sur quelle largeur le chat peut marcher.
struct DockGeometry: Equatable {
    /// Écran qui porte le Dock (ou l'écran principal).
    var screenFrame: CGRect
    /// Ordonnée (coordonnées écran Cocoa) du « sol » sur lequel le chat marche.
    var floorY: CGFloat
    /// Bornes horizontales (coordonnées écran) de la zone de promenade.
    var minX: CGFloat
    var maxX: CGFloat
    /// Hauteur du Dock en points (sert à choisir la taille du chat).
    var dockHeight: CGFloat
    /// true si le chat marche réellement sur le Dock (Dock visible en bas).
    var onDock: Bool

    static func current() -> DockGeometry {
        let dockDefaults = UserDefaults(suiteName: "com.apple.dock")
        let orientation = dockDefaults?.string(forKey: "orientation") ?? "bottom"
        let tileSize = CGFloat(dockDefaults?.double(forKey: "tilesize") ?? 0)

        let screens = NSScreen.screens
        // Le Dock en bas réduit visibleFrame par le bas : c'est l'écran qui le porte.
        let dockScreen = screens.first { $0.visibleFrame.minY - $0.frame.minY > 4 } ?? screens.first ?? NSScreen.main!
        let frame = dockScreen.frame
        let bottomInset = dockScreen.visibleFrame.minY - frame.minY

        let fallbackHeight = tileSize > 0 ? tileSize + 12 : 64
        if orientation == "bottom" && bottomInset > 4 {
            var minX = frame.minX, maxX = frame.maxX
            if let dock = axDockListFrame(), dock.width > 50 {
                minX = max(frame.minX, dock.minX)
                maxX = min(frame.maxX, dock.maxX)
            }
            return DockGeometry(screenFrame: frame, floorY: dockScreen.visibleFrame.minY,
                                minX: minX, maxX: maxX, dockHeight: bottomInset, onDock: true)
        }
        // Dock masqué ou sur le côté : le chat se promène sur le bas de l'écran.
        return DockGeometry(screenFrame: frame, floorY: frame.minY, minX: frame.minX, maxX: frame.maxX,
                            dockHeight: fallbackHeight, onDock: false)
    }

    /// Cadre de la rangée d'icônes du Dock, via l'Accessibilité (seulement si autorisé).
    static func axDockListFrame() -> CGRect? {
        guard AXIsProcessTrusted(),
              let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let app = AXUIElementCreateApplication(dockApp.processIdentifier)
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &children) == .success,
              let list = (children as? [AXUIElement])?.first else { return nil }
        var posRef: CFTypeRef?, sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(list, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(list, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef else { return nil }
        var pos = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        // AX : origine en haut à gauche de l'écran principal → conversion Cocoa.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: pos.x, y: primaryHeight - pos.y - size.height, width: size.width, height: size.height)
    }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}
