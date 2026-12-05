import AppKit

MainActor.assumeIsolated {
    let args = CommandLine.arguments
    if let idx = args.firstIndex(of: "--render-preview"), idx + 1 < args.count {
        let outDir = args[idx + 1]
        _ = NSApplication.shared
        do {
            try PreviewRenderer.renderAll(to: outDir)
            print("Rendered previews to \(outDir)")
            exit(0)
        } catch {
            fputs("Preview rendering failed: \(error)\n", stderr)
            exit(1)
        }
    }

    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
