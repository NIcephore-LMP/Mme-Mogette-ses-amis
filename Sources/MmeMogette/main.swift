import AppKit

let args = CommandLine.arguments

// `MmeMogette --export-sprites <dossier>` : exporte une planche de contrôle des sprites (PNG).
if let i = args.firstIndex(of: "--export-sprites"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let library = SpriteLibrary()
    PixelArt.writePNG(library.contactSheet(), to: dir.appendingPathComponent("planche.png"))
    print("Planche écrite dans \(dir.path)/planche.png")
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
