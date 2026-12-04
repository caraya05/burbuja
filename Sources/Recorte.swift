import SwiftUI
import AVKit
import Carbon.HIToolbox

// MARK: - Atajos de teclado globales (funcionan aunque Burbuja esté detrás; no necesitan permisos)

@MainActor
final class Atajos {
    static let compartido = Atajos()
    private var registrados: [EventHotKeyRef] = []
    private var manejador: EventHandlerRef?

    /// ⌥⇧⌘R empieza o detiene; ⌥⇧⌘P pausa o sigue.
    func activar(_ si: Bool) {
        registrados.forEach { UnregisterEventHotKey($0) }
        registrados = []
        guard si else { return }
        if manejador == nil {
            var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, evento, _ in
                var id = EventHotKeyID()
                GetEventParameter(evento, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                let n = id.id
                DispatchQueue.main.async { MainActor.assumeIsolated { Atajos.pulsado(n) } }
                return noErr
            }, 1, &tipo, nil, &manejador)
        }
        let mods = UInt32(cmdKey | optionKey | shiftKey)
        for (n, tecla) in [(UInt32(1), kVK_ANSI_R), (UInt32(2), kVK_ANSI_P)] {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x4255_524A), id: n)   // «BURJ»
            if RegisterEventHotKey(UInt32(tecla), mods, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                registrados.append(ref)
            }
        }
    }

    private static func pulsado(_ n: UInt32) {
        let g = Grabador.compartido
        switch n {
        case 1:
            if g.grabando { g.detener() } else if !g.ocupado { g.empezar() }
        case 2:
            g.alternarPausa()
        default: break
        }
    }
}

// MARK: - Pausa y recorte

struct PorRecortar: Identifiable {
    let url: URL
    /// Recién grabado: al terminar (o cancelar) se muestra en el Finder.
    let alTerminar: Bool
    var id: URL { url }
}

extension Grabador {
    func alternarPausa() {
        guard grabando else { return }
        let ahora = CACurrentMediaTime()
        if enPausa, !pausas.isEmpty {
            pausas[pausas.count - 1].fin = ahora
            enPausa = false
            NSSound(named: "Tink")?.play()
        } else if !enPausa {
            pausas.append((ahora, nil))
            enPausa = true
            NSSound(named: "Pop")?.play()
        }
    }

    /// Segundos grabados sin contar las pausas (para el contador).
    func segundosGrabados(_ fecha: Date) -> Int {
        guard inicio != nil else { return 0 }
        let ahora = CACurrentMediaTime()
        let pausado = pausas.reduce(0.0) { $0 + (($1.fin ?? ahora) - $1.ini) }
        return max(0, Int(ahora - inicioMedia - pausado))
    }

    /// Las pausas, en segundos desde el inicio del vídeo.
    func tramosEnPausa() -> [(ini: Double, fin: Double)] {
        let base = registrador.inicioVideo ?? inicioMedia
        let ahora = CACurrentMediaTime()
        let r = pausas.map { (ini: max(0, $0.ini - base), fin: ($0.fin ?? ahora) - base) }.filter { $0.fin > $0.ini }
        pausas = []
        enPausa = false
        return r
    }

    /// El vídeo está guardado: se abre el recortador o se muestra en el Finder.
    func videoListo(_ u: URL) {
        if recortarAlTerminar {
            NSApp.activate()
            porRecortar = PorRecortar(url: u, alTerminar: true)
        } else {
            mostrarEnFinder([u])
        }
    }

    func recortar(_ p: PorRecortar, _ rango: CMTimeRange?) {
        porRecortar = nil
        guard let rango else {
            if p.alTerminar { mostrarEnFinder([p.url]) }
            return
        }
        ocupado = true
        Task {
            do {
                try await Grabador.exportarPartes(p.url, [rango])
                Grabador.desplazarSubtitulos(de: p.url, desde: rango.start.seconds, hasta: rango.end.seconds)
            } catch {
                avisar("No se pudo recortar el vídeo", error.localizedDescription)
            }
            ocupado = false
            cargarGrabaciones()
            mostrarEnFinder([p.url])
        }
    }

    /// Quita del vídeo los tramos indicados (sin recomprimir).
    nonisolated static func quitarTramos(_ url: URL, _ cortes: [(ini: Double, fin: Double)]) async throws {
        let duracion = try await AVURLAsset(url: url).load(.duration).seconds
        let mapa = MapaTiempo(duracion: duracion, cortes: cortes)
        let partes = mapa.partes.map {
            CMTimeRange(start: CMTime(seconds: $0.ini, preferredTimescale: 600), end: CMTime(seconds: $0.fin, preferredTimescale: 600))
        }
        try await exportarPartes(url, partes)
    }

    /// Deja en el archivo solo esas partes, una tras otra (sin recomprimir).
    nonisolated static func exportarPartes(_ url: URL, _ partes: [CMTimeRange]) async throws {
        let asset = AVURLAsset(url: url)
        let comp = AVMutableComposition()
        var cursor = CMTime.zero
        for p in partes where p.duration.seconds > 0.01 {
            try await comp.insertTimeRange(p, of: asset, at: cursor)
            cursor = cursor + p.duration
        }
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard let exp = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
            throw NSError(domain: "Burbuja", code: 10, userInfo: [NSLocalizedDescriptionKey: "No se pudo preparar el vídeo."])
        }
        try await exp.export(to: tmp, as: .mp4)
        _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
    }

    /// Ajusta el .srt al vídeo recortado: quita lo que queda fuera y adelanta el resto.
    nonisolated static func desplazarSubtitulos(de video: URL, desde ini: Double, hasta fin: Double) {
        let u = video.deletingPathExtension().appendingPathExtension("srt")
        guard let texto = try? String(contentsOf: u, encoding: .utf8) else { return }
        func segundos(_ s: Substring) -> Double? {
            let p = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":")
            guard p.count == 3, let h = Double(p[0]), let m = Double(p[1]), let x = Double(p[2]) else { return nil }
            return h * 3600 + m * 60 + x
        }
        func marca(_ t: Double) -> String {
            let ms = Int((max(0, t) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        var bloques: [String] = []
        for b in texto.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n") {
            let lineas = b.split(separator: "\n", omittingEmptySubsequences: false)
            guard let i = lineas.firstIndex(where: { $0.contains("-->") }) else { continue }
            let t = lineas[i].components(separatedBy: "-->")
            guard t.count == 2, let a = segundos(Substring(t[0])), let z = segundos(Substring(t[1])),
                  z > ini, a < fin else { continue }
            let cuerpo = lineas[(i + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cuerpo.isEmpty else { continue }
            bloques.append("\(bloques.count + 1)\n\(marca(max(a, ini) - ini)) --> \(marca(min(z, fin) - ini))\n\(cuerpo)")
        }
        try? (bloques.joined(separator: "\n\n") + "\n").write(to: u, atomically: true, encoding: .utf8)
    }
}

// MARK: - Recortador (el de QuickTime)

struct HojaRecorte: View {
    let p: PorRecortar
    @EnvironmentObject var g: Grabador

    var body: some View {
        VStack(spacing: 14) {
            Text(p.alTerminar ? "¿Quieres recortar el principio o el final?" : "Recortar «\(p.url.deletingPathExtension().lastPathComponent)»")
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            VistaRecorte(url: p.url) { rango in g.recortar(p, rango) }
                .frame(width: 420, height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack(alignment: .top) {
                Text("Arrastra los bordes amarillos hasta el principio y el final que quieres, y pulsa «Acortar».")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(p.alTerminar ? "Dejarlo así" : "Cancelar") { g.recortar(p, nil) }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

struct VistaRecorte: NSViewRepresentable {
    let url: URL
    /// nil si se cancela o se deja entero.
    let listo: (CMTimeRange?) -> Void

    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.controlsStyle = .inline
        v.showsFullScreenToggleButton = false
        v.player = AVPlayer(playerItem: AVPlayerItem(url: url))
        empezar(v, intentos: 40)
        return v
    }

    func updateNSView(_ v: AVPlayerView, context: Context) {}

    static func dismantleNSView(_ v: AVPlayerView, coordinator: ()) {
        v.player?.pause()
        v.player = nil
    }

    /// El recortador solo se puede abrir cuando el vídeo ya está cargado y la vista está en pantalla.
    private func empezar(_ v: AVPlayerView, intentos: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard v.window != nil, v.canBeginTrimming else {
                if intentos > 0 { empezar(v, intentos: intentos - 1) }
                return
            }
            v.beginTrimming { resultado in
                guard resultado == .okButton, let item = v.player?.currentItem else { listo(nil); return }
                let total = item.duration
                let ini = item.reversePlaybackEndTime.isNumeric ? item.reversePlaybackEndTime : .zero
                let fin = item.forwardPlaybackEndTime.isNumeric ? item.forwardPlaybackEndTime : total
                let entero = ini.seconds < 0.05 && (!total.isNumeric || abs(fin.seconds - total.seconds) < 0.05)
                listo(entero || fin <= ini ? nil : CMTimeRange(start: ini, end: fin))
            }
        }
    }
}
