import AppKit

// Genera el iconset de la app.
// Uso: swift generar_icono.swift <carpeta.iconset> <símbolo SF> <r,g,b arriba> <r,g,b abajo> <r,g,b símbolo> [r,g,b detalle]
// Los colores van de 0 a 255. El quinto color (opcional) pinta la segunda capa del símbolo.
let args = CommandLine.arguments
let salida = args[1]
let simbolo = args[2]

func color(_ s: String) -> NSColor {
    let p = s.split(separator: ",").compactMap { Double($0) }
    return NSColor(red: p[0] / 255, green: p[1] / 255, blue: p[2] / 255, alpha: 1)
}
let arriba = color(args[3]), abajo = color(args[4]), tinta = color(args[5])
let detalle = args.count > 6 ? color(args[6]) : tinta.withAlphaComponent(0.7)

func dibujar(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let m = s * 0.1
    let rect = NSRect(x: m, y: m, width: s - 2 * m, height: s - 2 * m)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.23, yRadius: rect.width * 0.23)
    NSGradient(starting: arriba, ending: abajo)!.draw(in: path, angle: -90)
    let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.4, weight: .semibold)
        .applying(NSImage.SymbolConfiguration(paletteColors: [tinta, detalle]))
    if let img = NSImage(systemSymbolName: simbolo, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let t = img.size
        img.draw(in: NSRect(x: (s - t.width) / 2, y: (s - t.height) / 2, width: t.width, height: t.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! dibujar(base).write(to: URL(fileURLWithPath: "\(salida)/icon_\(base)x\(base).png"))
    try! dibujar(base * 2).write(to: URL(fileURLWithPath: "\(salida)/icon_\(base)x\(base)@2x.png"))
}
