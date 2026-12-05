import AppKit
import SwiftUI

/// Estado del popover sin depender de la macro @State (compatible con compilación directa via swiftc).
private final class EstadoMarca: ObservableObject {
    @Published var abierto = false
}

/// Icono con la marca personal del desarrollador; al pulsarlo abre una tarjeta informativa.
struct BotonMarcaDesarrollador: View {
    var tamano: CGFloat = 22
    @StateObject private var estado = EstadoMarca()

    private static let imagen: NSImage? = {
        guard let url = Bundle.main.url(forResource: "desarrollador", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    var body: some View {
        Button {
            estado.abierto.toggle()
        } label: {
            if let img = Self.imagen {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: tamano, height: tamano)
                    .padding(.horizontal, 3)
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: tamano * 0.85))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .help("Sobre el desarrollador")
        .popover(isPresented: $estado.abierto, arrowEdge: .bottom) {
            TarjetaDesarrollador(imagen: Self.imagen)
        }
    }
}

private struct TarjetaDesarrollador: View {
    let imagen: NSImage?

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
        VStack(spacing: 12) {
            if let img = imagen {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 78, height: 78)
                    .padding(6)
                    .background(Color.blue.opacity(0.12), in: Circle())
                    .overlay(Circle().strokeBorder(Color.blue.opacity(0.35), lineWidth: 1.5))
            }

            VStack(spacing: 3) {
                Text(nombreApp)
                    .font(.headline)
                Text("Versión \(versionApp) · Hecho por caraya05")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Apps nativas para Mac, gratuitas, de código abierto y sin rastreo.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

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
                    Label("Código", systemImage: "chevron.left.forwardslash.chevron.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Text("© 2026 caraya05 · Licencia MIT")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(width: 248)
    }
}
