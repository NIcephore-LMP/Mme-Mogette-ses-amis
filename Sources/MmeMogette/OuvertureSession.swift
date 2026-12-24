import Foundation
import ServiceManagement

/// « Ouvrir à l'ouverture de session » : réglage officiel à partir de macOS 13, fichier LaunchAgent sur macOS 11 et 12.
enum OuvertureSession {
    static var active: Bool {
        if #available(macOS 13.0, *), SMAppService.mainApp.status == .enabled { return true }
        return AgentOuverture.present
    }

    static func basculer() throws {
        let etaitActive = active
        // Aussi sur macOS 13 et plus : retire le fichier laissé par un Mac mis à jour depuis macOS 11 ou 12.
        if AgentOuverture.present { try AgentOuverture.retirer() }
        if #available(macOS 13.0, *) {
            if !etaitActive { try SMAppService.mainApp.register() }
            else if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
        } else if !etaitActive {
            try AgentOuverture.installer(app: Bundle.main.bundlePath)
        }
    }
}

/// Fichier de `~/Library/LaunchAgents` lu par macOS à chaque ouverture de session.
enum AgentOuverture {
    private static let label = "app.mmemogette.desktop.ouverture"

    static var fichier: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LaunchAgents/\(label).plist")
    }

    static var present: Bool { FileManager.default.fileExists(atPath: fichier.path) }

    static func installer(app: String) throws {
        let contenu: [String: Any] = ["Label": label, "ProgramArguments": ["/usr/bin/open", app], "RunAtLoad": true]
        let data = try PropertyListSerialization.data(fromPropertyList: contenu, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fichier, options: .atomic)
    }

    static func retirer() throws { try FileManager.default.removeItem(at: fichier) }
}
