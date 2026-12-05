import AppKit
import SwiftUI

/// Ventana «Acerca de» con la información de la app y la marca personal del desarrollador.
@MainActor
final class AcercaDe {
    static let compartido = AcercaDe()
    private var ventana: NSWindow?

    private init() {}

    func mostrar() {
        if let v = ventana {
            v.center()
            v.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let nombre = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "App"
        let hosting = NSHostingController(rootView: VistaAcercaDe())
        hosting.sizingOptions = .preferredContentSize
        let v = NSWindow(contentViewController: hosting)
        v.title = "Acerca de \(nombre)"
        v.styleMask = [.titled, .closable]
        v.isReleasedWhenClosed = false
        v.titlebarAppearsTransparent = true
        v.center()
        v.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        ventana = v
    }
}

/// Reemplaza el elemento estándar «Acerca de…» del menú de la app en macOS.
struct ComandosAcercaDe: Commands {
    private var nombre: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "App"
    }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Acerca de \(nombre)") {
                AcercaDe.compartido.mostrar()
            }
        }
    }
}

struct VistaAcercaDe: View {
    private static let avatar: NSImage? = {
        guard let url = Bundle.main.url(forResource: "desarrollador", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    private var nombreApp: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "App"
    }

    private var versionApp: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private var slugRepo: String {
        nombreApp.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
    }

    var body: some View {
        VStack(spacing: 14) {
            // Información de la app
            VStack(spacing: 6) {
                if let icono = NSApp.applicationIconImage {
                    Image(nsImage: icono)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 64, height: 64)
                }
                Text(nombreApp)
                    .font(.title2.weight(.bold))
                Text("Versión \(versionApp)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Marca personal del desarrollador
            VStack(spacing: 10) {
                if let img = Self.avatar {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .antialiased(true)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 92, height: 92)
                }

                VStack(spacing: 3) {
                    Text("Desarrollado por caraya05")
                        .font(.subheadline.weight(.semibold))
                    Text("Apps nativas para Mac, gratuitas, de código abierto y sin rastreo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    Button {
                        if let url = URL(string: "https://github.com/caraya05") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("GitHub", systemImage: "person.crop.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        if let url = URL(string: "https://github.com/caraya05/\(slugRepo)") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("Código fuente", systemImage: "chevron.left.forwardslash.chevron.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Text("© 2026 caraya05 · Licencia MIT")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(22)
        .frame(width: 300)
    }
}
