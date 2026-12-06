// Renders Design/AppIcon.svg into Resources/Assets.xcassets/AppIcon.appiconset.
// Usage (from the repo root): swift tools/render-app-icon.swift
import AppKit
import WebKit

let svg = URL(fileURLWithPath: "Design/AppIcon.svg").absoluteURL
let iconset = URL(fileURLWithPath: "Resources/Assets.xcassets/AppIcon.appiconset").absoluteURL
let master: CGFloat = 1024

final class Renderer: NSObject, WKNavigationDelegate {
    let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: master, height: master),
                          styleMask: .borderless, backing: .buffered, defer: false)
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: master, height: master))

    func start() {
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        window.contentView = web
        window.orderBack(nil)
        web.loadFileURL(svg, allowingReadAccessTo: svg.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Wait for the web font, then give layout a moment.
        webView.callAsyncJavaScript("await document.fonts.ready; return 1", arguments: [:], in: nil, in: .page) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.snapshot() }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fatalError("load failed: \(error)")
    }

    private func snapshot() {
        let config = WKSnapshotConfiguration()
        config.rect = web.bounds
        web.takeSnapshot(with: config) { image, error in
            guard let image else { fatalError("snapshot failed: \(String(describing: error))") }
            self.write(image)
            exit(0)
        }
    }

    private func write(_ image: NSImage) {
        try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
        var entries: [String] = []
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = points * scale
                let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
                try! png(image, pixels: pixels).write(to: iconset.appendingPathComponent(name))
                entries.append(#"    { "filename" : "\#(name)", "idiom" : "mac", "scale" : "\#(scale)x", "size" : "\#(points)x\#(points)" }"#)
            }
        }
        let contents = "{\n  \"images\" : [\n\(entries.joined(separator: ",\n"))\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
        try! contents.write(to: iconset.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
        print("✓ wrote \(entries.count) icons to \(iconset.path)")
    }

    private func png(_ image: NSImage, pixels: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let renderer = Renderer()
renderer.start()
app.run()
