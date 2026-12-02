import AppKit
@preconcurrency import AVFoundation
import CoreText
import Speech

// Subtítulos automáticos y quitar silencios. Todo en el Mac: la transcripción usa
// el reconocimiento de voz del propio macOS (la primera vez descarga el idioma).

struct Palabra: Codable { var texto: String; var ini: Double; var fin: Double }

struct Subtitulo { var texto: String; var ini: Double; var fin: Double }

enum Voz {

    // MARK: Audio

    /// Junta todo el sonido de la grabación en un .m4a (para analizarlo y transcribirlo).
    static func exportarAudio(de asset: AVAsset, a url: URL) async throws -> Bool {
        guard !(try await asset.loadTracks(withMediaType: .audio)).isEmpty,
              let exp = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return false }
        try? FileManager.default.removeItem(at: url)
        try await exp.export(to: url, as: .m4a)
        return true
    }

    /// Volumen (dB) cada 20 ms.
    static func niveles(de url: URL, paso: Double = 0.02) throws -> [Double] {
        let f = try AVAudioFile(forReading: url)
        let formato = f.processingFormat
        let porVentana = AVAudioFrameCount(max(formato.sampleRate * paso, 1))
        guard let buf = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: porVentana) else { return [] }
        var out: [Double] = []
        while f.framePosition < f.length {
            try f.read(into: buf, frameCount: porVentana)
            let n = Int(buf.frameLength)
            guard n > 0, let canales = buf.floatChannelData else { break }
            var suma: Double = 0
            for c in 0..<Int(formato.channelCount) {
                let p = canales[c]
                for i in 0..<n { let v = Double(p[i]); suma += v * v }
            }
            let rms = (suma / Double(n * Int(formato.channelCount))).squareRoot()
            out.append(20 * log10(rms + 1e-9))
        }
        return out
    }

    // MARK: Actividad en pantalla

    /// Instantes (cada 0,1 s) en los que algo cambia en la pantalla: escribir, abrir algo, un vídeo…
    /// En el vídeo sin pulir el cursor no aparece, así que mover el ratón no cuenta.
    static func actividad(de asset: AVAsset, pista: AVAssetTrack, base: Double, duracion: Double) throws -> [Bool] {
        let bins = max(Int(ceil(duracion * 10)), 1)
        var activo = [Bool](repeating: false, count: bins)
        let lector = try AVAssetReader(asset: asset)
        let ancho = 240, alto = 150
        let salida = AVAssetReaderTrackOutput(track: pista, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: ancho,
            kCVPixelBufferHeightKey as String: alto,
        ])
        lector.add(salida)
        guard lector.startReading() else { return activo }
        var anterior: [UInt8]?
        var actual = [UInt8](repeating: 0, count: ancho * alto)
        while let sb = salida.copyNextSampleBuffer() {
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds - base
            CVPixelBufferLockBaseAddress(pb, .readOnly)
            let w = min(CVPixelBufferGetWidth(pb), ancho), h = min(CVPixelBufferGetHeight(pb), alto)
            let fila = CVPixelBufferGetBytesPerRow(pb)
            if let p = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) {
                for y in 0..<h {
                    for x in 0..<w {
                        let o = y * fila + x * 4
                        actual[y * ancho + x] = UInt8((Int(p[o]) + 2 * Int(p[o + 1]) + Int(p[o + 2])) / 4)
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(pb, .readOnly)
            if let anterior {
                var cambiados = 0
                for i in 0..<actual.count where abs(Int(actual[i]) - Int(anterior[i])) > 24 {
                    cambiados += 1
                    if cambiados >= 3 { break }
                }
                if cambiados >= 3 {
                    let b = min(max(Int(t * 10), 0), bins - 1)
                    activo[b] = true
                }
            }
            anterior = actual
        }
        return activo
    }

    // MARK: Silencios

    /// Partes que se quitan: silencios de más de 1 s sin clics ni cambios en pantalla.
    /// Se deja una pausa natural (0,35 s a cada lado).
    static func cortes(niveles: [Double], paso: Double = 0.02, actividad: [Bool], clics: [Double],
                       duracion: Double) -> [(ini: Double, fin: Double)] {
        guard niveles.count > 10 else { return [] }
        let ordenados = niveles.sorted()
        let suelo = ordenados[Int(Double(ordenados.count) * 0.15)]
        let umbral = max(suelo + 12, -52)
        var voz = niveles.map { $0 > umbral }
        // Si casi no hablas, no se corta nada (no hay con qué distinguir).
        guard Double(voz.filter { $0 }.count) / Double(voz.count) > 0.05 else { return [] }
        // Rellena huecos muy cortos entre sílabas (< 0,3 s).
        var i = 0
        while i < voz.count {
            if !voz[i] {
                var j = i
                while j < voz.count && !voz[j] { j += 1 }
                if i > 0 && j < voz.count && Double(j - i) * paso < 0.3 { for k in i..<j { voz[k] = true } }
                i = j
            } else { i += 1 }
        }
        // Silencios
        var silencios: [(Double, Double)] = []
        i = 0
        while i < voz.count {
            if !voz[i] {
                var j = i
                while j < voz.count && !voz[j] { j += 1 }
                let ini = Double(i) * paso, fin = j >= voz.count ? duracion : Double(j) * paso
                if fin - ini > 1.0 { silencios.append((ini, fin)) }
                i = j
            } else { i += 1 }
        }
        func ocupado(_ t: Double) -> Bool {
            let b = Int(t * 10)
            if b >= 0 && b < actividad.count && actividad[b] { return true }
            return clics.contains { abs($0 - t) < 0.6 }
        }
        var out: [(ini: Double, fin: Double)] = []
        for (ini, fin) in silencios {
            let a = ini <= 0.05 ? 0 : ini + 0.35
            let b = fin >= duracion - 0.05 ? duracion : fin - 0.35
            guard b - a > 0.6 else { continue }
            // Dentro del silencio, se conserva lo que tenga actividad (con margen).
            var t = a, inicioCorte: Double?
            while t <= b {
                let libre = !ocupado(t) && !ocupado(t - 0.3) && !ocupado(t + 0.3)
                if libre { if inicioCorte == nil { inicioCorte = t } }
                else if let s = inicioCorte { if t - s > 0.6 { out.append((s, t)) }; inicioCorte = nil }
                t += 0.1
            }
            if let s = inicioCorte, b - s > 0.6 { out.append((s, b)) }
        }
        return out
    }

    // MARK: Transcripción

    static func transcribir(_ url: URL) async throws -> [Palabra] {
        var idioma = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
        if idioma == nil { idioma = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "es_ES")) }
        guard let idioma else { return [] }
        let tr = SpeechTranscriber(locale: idioma, transcriptionOptions: [], reportingOptions: [],
                                   attributeOptions: [.audioTimeRange])
        if let req = try await AssetInventory.assetInstallationRequest(supporting: [tr]) {
            try await req.downloadAndInstall()
        }
        let analizador = SpeechAnalyzer(modules: [tr])
        let archivo = try AVAudioFile(forReading: url)
        let recoger = Task { () -> [Palabra] in
            var out: [Palabra] = []
            for try await r in tr.results {
                for run in r.text.runs {
                    guard let rango = run.audioTimeRange else { continue }
                    let texto = String(r.text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !texto.isEmpty { out.append(Palabra(texto: texto, ini: rango.start.seconds, fin: rango.end.seconds)) }
                }
            }
            return out
        }
        if let ultimo = try await analizador.analyzeSequence(from: archivo) {
            try await analizador.finalizeAndFinish(through: ultimo)
        } else {
            await analizador.cancelAndFinishNow()
        }
        return try await recoger.value
    }

    /// Agrupa palabras en subtítulos cortos y fáciles de leer.
    static func subtitulos(_ palabras: [Palabra]) -> [Subtitulo] {
        var out: [Subtitulo] = []
        var actual: [Palabra] = []
        func cerrar() {
            guard let a = actual.first, let b = actual.last else { return }
            out.append(Subtitulo(texto: actual.map(\.texto).joined(separator: " "), ini: a.ini, fin: b.fin))
            actual = []
        }
        for p in palabras {
            if let u = actual.last {
                let largo = actual.map(\.texto.count).reduce(0, +) + actual.count
                let finFrase = u.texto.hasSuffix(".") || u.texto.hasSuffix("?") || u.texto.hasSuffix("!")
                if p.ini - u.fin > 0.7 || largo + p.texto.count > 64 || p.fin - actual[0].ini > 5 || (finFrase && largo > 12) {
                    cerrar()
                }
            }
            actual.append(p)
        }
        cerrar()
        // Que cada subtítulo se quede un poco más, sin pisar el siguiente.
        for i in out.indices {
            let limite = i + 1 < out.count ? out[i + 1].ini : .infinity
            out[i].fin = min(out[i].fin + 0.5, limite)
        }
        return out
    }

    static func srt(_ subs: [Subtitulo]) -> String {
        func tiempo(_ t: Double) -> String {
            let ms = Int((max(t, 0) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return subs.enumerated().map { i, s in "\(i + 1)\n\(tiempo(s.ini)) --> \(tiempo(s.fin))\n\(s.texto)\n" }
            .joined(separator: "\n")
    }

    /// Texto blanco sobre una cápsula oscura, para ponerlo en el vídeo.
    static func imagen(de texto: String, tamano: CGFloat, anchoMaximo: CGFloat) -> CGImage? {
        let fuente = NSFont.systemFont(ofSize: tamano, weight: .semibold)
        let parrafo = NSMutableParagraphStyle()
        parrafo.alignment = .center
        parrafo.lineBreakMode = .byWordWrapping
        let texto = NSAttributedString(string: texto, attributes: [
            .font: fuente, .foregroundColor: NSColor.white, .paragraphStyle: parrafo,
        ])
        let fs = CTFramesetterCreateWithAttributedString(texto)
        let medida = CTFramesetterSuggestFrameSizeWithConstraints(
            fs, CFRange(location: 0, length: 0), nil,
            CGSize(width: anchoMaximo, height: .greatestFiniteMagnitude), nil)
        let px = (tamano * 0.7).rounded(), py = (tamano * 0.38).rounded()
        let w = Int(ceil(medida.width + 2 * px)), h = Int(ceil(medida.height + 2 * py))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let fondo = CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h),
                           cornerWidth: tamano * 0.5, cornerHeight: tamano * 0.5, transform: nil)
        ctx.addPath(fondo)
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.78))
        ctx.fillPath()
        ctx.textMatrix = .identity
        let marco = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0),
                                             CGPath(rect: CGRect(x: px, y: py, width: ceil(medida.width), height: ceil(medida.height)),
                                                    transform: nil), nil)
        CTFrameDraw(marco, ctx)
        return ctx.makeImage()
    }
}

/// Correspondencia entre el tiempo del vídeo final (sin silencios) y el de la grabación.
struct MapaTiempo {
    /// Partes que se conservan: [ini, fin) en la grabación, y dónde empiezan en el vídeo final.
    private(set) var partes: [(ini: Double, fin: Double, salida: Double)] = []
    let duracionSalida: Double

    init(duracion: Double, cortes: [(ini: Double, fin: Double)]) {
        var t = 0.0, salida = 0.0
        for c in cortes.sorted(by: { $0.ini < $1.ini }) where c.fin > t {
            if c.ini > t { partes.append((t, c.ini, salida)); salida += c.ini - t }
            t = max(t, c.fin)
        }
        if duracion > t { partes.append((t, duracion, salida)); salida += duracion - t }
        if partes.isEmpty { partes = [(0, duracion, 0)]; salida = duracion }
        duracionSalida = salida
    }

    func fuente(_ ts: Double) -> Double {
        var p = partes[0]
        for x in partes where x.salida <= ts { p = x }
        return min(p.ini + (ts - p.salida), p.fin)
    }

    func salida(_ tf: Double) -> Double? {
        for p in partes where tf >= p.ini && tf < p.fin { return p.salida + (tf - p.ini) }
        return nil
    }
}
