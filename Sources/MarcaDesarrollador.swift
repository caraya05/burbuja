import AppKit
import SwiftUI

/// Estado del popover sin depender de la macro @State (compatible con compilación directa via swiftc).
private final class EstadoMarca: ObservableObject {
    @Published var abierto = false
}

/// Avatar circular con la marca personal del desarrollador; al pulsarlo abre una tarjeta informativa.
struct BotonMarcaDesarrollador: View {
    var tamano: CGFloat = 24
    @StateObject private var estado = EstadoMarca()

    private static let imagen: NSImage? = {
        guard let url = Bundle.main.url(forResource: "desarrollador", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    var body: some View {
        Button {
            estado.abierto.toggle()
        } label: {
            avatar(lado: tamano)
        }
        .buttonStyle(.plain)
        .help("Sobre el desarrollador")
        .popover(isPresented: $estado.abierto, arrowEdge: .bottom) {
            TarjetaDesarrollador(imagen: Self.imagen)
        }
    }

    @ViewBuilder
    private func avatar(lado: CGFloat) -> some View {
        if let img = Self.imagen {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: lado, height: lado)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
        } else {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: lado * 0.85))
                .foregroundStyle(.secondary)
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
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 78, height: 78)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.blue.opacity(0.45), lineWidth: 2))
                    .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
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
