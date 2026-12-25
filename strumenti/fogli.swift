// Mette le foto a gruppi di cinque su un foglio solo: swift strumenti/fogli.swift foto
import AppKit

let cartella = URL(fileURLWithPath: CommandLine.arguments[1])
let foto = try FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "jpg" && !$0.lastPathComponent.hasPrefix("foglio") }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
let largo = 400, alto = 870, margine = 10, titolo = 24

for (numero, inizio) in stride(from: 0, to: foto.count, by: 5).enumerated() {
    let gruppo = foto[inizio..<min(inizio + 5, foto.count)]
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: (largo + margine) * 5, pixelsHigh: alto + titolo,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.darkGray.setFill()
    NSRect(x: 0, y: 0, width: (largo + margine) * 5, height: alto + titolo).fill()
    for (posto, url) in gruppo.enumerated() {
        let x = posto * (largo + margine)
        NSImage(contentsOf: url)?.draw(in: NSRect(x: x, y: 0, width: largo, height: alto))
        (url.deletingPathExtension().lastPathComponent as NSString).draw(
            at: NSPoint(x: x + 4, y: alto + 2),
            withAttributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 16)])
    }
    let dati = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.8])!
    try dati.write(to: cartella.appendingPathComponent(String(format: "foglio-%02d.jpg", numero + 1)))
}
