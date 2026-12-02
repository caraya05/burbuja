import SwiftUI
import AppKit

/// Sustituto de @State (las herramientas de línea de comandos no traen la macro de SwiftUI).
final class Caja<T>: ObservableObject {
    @Published var valor: T
    init(_ v: T) { valor = v }
}

func tamanoTexto(_ bytes: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowsNonnumericFormatting = false
    return f.string(fromByteCount: bytes)
}

func mostrarEnFinder(_ urls: [URL]) {
    NSWorkspace.shared.activateFileViewerSelecting(urls)
}

/// Ruta corta para mostrar (~/Library/... en vez de /Users/nombre/Library/...).
func rutaCorta(_ url: URL) -> String {
    (url.path as NSString).abbreviatingWithTildeInPath
}

@MainActor
func confirmar(_ titulo: String, _ texto: String, boton: String, peligroso: Bool = false) -> Bool {
    let a = NSAlert()
    a.messageText = titulo
    a.informativeText = texto
    a.alertStyle = peligroso ? .critical : .informational
    let b = a.addButton(withTitle: boton)
    if peligroso { b.hasDestructiveAction = true }
    a.addButton(withTitle: "Cancelar")
    return a.runModal() == .alertFirstButtonReturn
}

@MainActor
func avisar(_ titulo: String, _ texto: String) {
    let a = NSAlert()
    a.messageText = titulo
    a.informativeText = texto
    a.runModal()
}

/// Devuelve una URL que no exista todavía, añadiendo " 2", " 3"… al nombre si hace falta.
func urlLibre(_ url: URL) -> URL {
    let fm = FileManager.default
    guard fm.fileExists(atPath: url.path) else { return url }
    let base = url.deletingPathExtension().lastPathComponent
    let ext = url.pathExtension
    let dir = url.deletingLastPathComponent()
    var n = 2
    while true {
        let nombre = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
        let u = dir.appendingPathComponent(nombre)
        if !fm.fileExists(atPath: u.path) { return u }
        n += 1
    }
}

func tamanoDe(_ url: URL) -> Int64 {
    let fm = FileManager.default
    var esDir: ObjCBool = false
    guard fm.fileExists(atPath: url.path, isDirectory: &esDir) else { return 0 }
    let claves: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
    if !esDir.boolValue {
        let v = try? url.resourceValues(forKeys: Set(claves))
        return Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
    }
    var total: Int64 = 0
    if let e = fm.enumerator(at: url, includingPropertiesForKeys: claves, options: [], errorHandler: { _, _ in true }) {
        for case let f as URL in e {
            let v = try? f.resourceValues(forKeys: Set(claves))
            total += Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
        }
    }
    return total
}

/// Zona grande para soltar archivos, con borde discontinuo.
struct ZonaSoltar: View {
    let icono: String
    let titulo: String
    let detalle: String
    var activa = false

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, value: activa)
            Text(titulo).font(.title2.weight(.semibold))
            Text(detalle).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .foregroundStyle(activa ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.4)))
        )
    }
}
