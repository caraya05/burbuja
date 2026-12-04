import AppKit
@preconcurrency import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import QuartzCore

// Pulido automático: mientras grabas se apunta dónde está el ratón, dónde haces clic y dónde está
// la burbuja. Al detener, se monta un vídeo nuevo con zoom donde haces clic, un cursor suave,
// un efecto en cada clic, la pantalla en una tarjeta con fondo y tu cámara encima.

// MARK: - Lo que se apunta mientras grabas

/// Coordenadas normalizadas (0…1) dentro de la pantalla grabada, con el origen arriba a la izquierda.
/// `a` es la proporción ancho/alto de esa pantalla (por si cambias a otra de distinta forma).
struct PuntoRaton: Codable { var t: Double; var x: Double; var y: Double; var a: Double }
struct PuntoBurbuja: Codable { var t: Double; var x: Double; var y: Double; var lado: Double; var a: Double }

struct Registro: Codable {
    var raton: [PuntoRaton] = []
    var clics: [PuntoRaton] = []
    var burbuja: [PuntoBurbuja] = []
    /// Ancho de la pantalla en puntos (para dibujar el cursor a su tamaño real).
    var anchoPantalla: Double = 1440
    /// Segundos entre el inicio de la grabación de pantalla y el de la cámara.
    var desfaseCamara: Double?
}

@MainActor
final class Registrador {
    private var timer: Timer?
    private var monitor: Any?
    private var inicio: Double?
    private var arranque = CACurrentMediaTime()
    private var r = Registro()

    private var pantalla: NSScreen? {
        let id = Grabador.compartido.pantallaID
        return NSScreen.screens.first { $0.numeroDePantalla == id } ?? NSScreen.main
    }

    func empezar(conBurbuja: Bool) {
        r = Registro()
        inicio = nil
        arranque = CACurrentMediaTime()
        if let f = pantalla?.frame { r.anchoPantalla = f.width }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
            MainActor.assumeIsolated { Grabador.compartido.registrador.muestrear(conBurbuja: conBurbuja) }
        }
        RunLoop.main.add(t, forMode: .common)   // sigue apuntando aunque arrastres algo
        timer = t
        // Clics en otras apps (no hace falta ningún permiso extra para el ratón).
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { Grabador.compartido.registrador.clic() }
        }
    }

    /// Momento (CACurrentMediaTime) en que empezó el vídeo de la pantalla.
    var inicioVideo: Double? { inicio }

    /// El momento exacto en que empieza el vídeo de la pantalla.
    func marcarInicio(forzar: Bool) {
        if forzar || inicio == nil { inicio = CACurrentMediaTime() }
    }

    private func normalizar(_ p: NSPoint) -> (x: Double, y: Double, a: Double)? {
        guard let f = pantalla?.frame, f.width > 0, f.height > 0 else { return nil }
        return ((p.x - f.minX) / f.width, (f.maxY - p.y) / f.height, f.width / f.height)
    }

    fileprivate func muestrear(conBurbuja: Bool) {
        let ahora = CACurrentMediaTime()
        if let p = normalizar(NSEvent.mouseLocation) {
            r.raton.append(PuntoRaton(t: ahora, x: p.x, y: p.y, a: p.a))
        }
        if conBurbuja, let f = pantalla?.frame {
            let v = Burbuja.compartida.ventana.frame
            if let c = normalizar(NSPoint(x: v.midX, y: v.midY)) {
                let b = PuntoBurbuja(t: ahora, x: c.x, y: c.y, lado: v.width / f.width, a: c.a)
                if let u = r.burbuja.last, u.x == b.x, u.y == b.y, u.lado == b.lado { return }
                r.burbuja.append(b)
            }
        }
    }

    fileprivate func clic() {
        if let p = normalizar(NSEvent.mouseLocation) {
            r.clics.append(PuntoRaton(t: CACurrentMediaTime(), x: p.x, y: p.y, a: p.a))
        }
    }

    /// Para de apuntar y devuelve todo con los tiempos contados desde el inicio del vídeo.
    func terminar(inicioCamara: Double?) -> Registro {
        timer?.invalidate(); timer = nil
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        let base = inicio ?? arranque
        var out = r
        out.raton = r.raton.map { var p = $0; p.t -= base; return p }
        out.clics = r.clics.map { var p = $0; p.t -= base; return p }
        out.burbuja = r.burbuja.map { var p = $0; p.t -= base; return p }
        out.desfaseCamara = inicioCamara.map { $0 - base }
        return out
    }
}

// MARK: - Grabación aparte de la cámara

final class DelegadoCamara: NSObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    private let cerrojo = NSLock()
    private var _inicio: Double?
    private var acabado = false
    private var resultado: URL?
    private var alTerminar: ((URL?) -> Void)?

    var inicio: Double? { cerrojo.withLock { _inicio } }

    func reiniciar() {
        cerrojo.withLock { _inicio = nil; acabado = false; resultado = nil; alTerminar = nil }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        cerrojo.withLock { _inicio = CACurrentMediaTime() }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        let bien = error == nil
            || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false)
        let cb: ((URL?) -> Void)? = cerrojo.withLock {
            acabado = true
            resultado = bien ? outputFileURL : nil
            let c = alTerminar; alTerminar = nil
            return c
        }
        cb?(bien ? outputFileURL : nil)
    }

    func esperar(detener: () -> Void) async -> URL? {
        await withCheckedContinuation { (cont: CheckedContinuation<URL?, Never>) in
            let listo: (Bool, URL?) = cerrojo.withLock {
                if acabado { return (true, resultado) }
                alTerminar = { cont.resume(returning: $0) }
                return (false, nil)
            }
            if listo.0 { cont.resume(returning: listo.1) } else { detener() }
        }
    }
}

// MARK: - Fondos

enum Fondo: Int, CaseIterable, Identifiable {
    case atardecer, oceano, bosque, grafito
    var id: Int { rawValue }
    var nombre: String {
        switch self {
        case .atardecer: "Atardecer"
        case .oceano: "Océano"
        case .bosque: "Bosque"
        case .grafito: "Grafito"
        }
    }
    /// Colores del degradado (arriba a la izquierda → abajo a la derecha).
    var colores: (CIColor, CIColor) {
        switch self {
        case .atardecer: (CIColor(red: 0.99, green: 0.60, blue: 0.40), CIColor(red: 0.80, green: 0.25, blue: 0.55))
        case .oceano: (CIColor(red: 0.28, green: 0.65, blue: 0.98), CIColor(red: 0.36, green: 0.24, blue: 0.84))
        case .bosque: (CIColor(red: 0.36, green: 0.82, blue: 0.60), CIColor(red: 0.08, green: 0.42, blue: 0.45))
        case .grafito: (CIColor(red: 0.30, green: 0.31, blue: 0.35), CIColor(red: 0.09, green: 0.09, blue: 0.11))
        }
    }
}

// MARK: - Plan de cámara virtual (zoom y encuadre)

/// Muelle amortiguado crítico (llega suave, sin rebotar). Estable con cualquier paso.
private func muelle(_ x: inout Double, _ v: inout Double, hacia objetivo: Double, omega: Double, dt: Double) {
    let f = 1 + 2 * dt * omega
    let oo = omega * omega
    let hoo = dt * oo
    let hhoo = dt * hoo
    let inv = 1 / (f + hhoo)
    let nx = (f * x + dt * v + hhoo * objetivo) * inv
    let nv = (v + hoo * (objetivo - x)) * inv
    x = nx; v = nv
}

/// Pasa un punto de la pantalla grabada a coordenadas del vídeo (por si la pantalla tiene otra forma).
private func aVideo(_ x: Double, _ y: Double, _ a: Double, _ r: Double) -> (Double, Double) {
    if abs(a - r) < 0.01 { return (x, y) }
    if a > r { let h = r / a; return (x, (1 - h) / 2 + y * h) }
    let w = a / r
    return ((1 - w) / 2 + x * w, y)
}

private struct Plan {
    static let hz = 60.0
    var z: [Double] = [], cx: [Double] = [], cy: [Double] = []
    var mx: [Double] = [], my: [Double] = [], alfa: [Double] = []

    func i(_ t: Double) -> Int { min(max(Int((t * Plan.hz).rounded()), 0), z.count - 1) }

    init(registro: Registro, duracion: Double, aspecto r: Double, zoom: Double) {
        let n = max(Int(ceil(duracion * Plan.hz)) + 1, 1)
        let dt = 1 / Plan.hz
        let raton = registro.raton.map { p -> (t: Double, x: Double, y: Double) in
            let v = aVideo(p.x, p.y, p.a, r); return (p.t, v.0, v.1)
        }
        let clics = registro.clics.map { p -> (t: Double, x: Double, y: Double) in
            let v = aVideo(p.x, p.y, p.a, r); return (p.t, v.0, v.1)
        }

        // Tramos con zoom: empiezan un poco antes del clic (sabemos el futuro) y siguen
        // mientras haya clics seguidos; se aleja cuando pasas un rato sin hacer clic.
        var tramos: [(ini: Double, fin: Double, x: Double, y: Double, primerClic: Double)] = []
        for c in clics {
            let ini = c.t - 0.6, fin = c.t + 2.4
            if let u = tramos.last, ini <= u.fin + 0.8 {
                tramos[tramos.count - 1].fin = max(u.fin, fin)
            } else {
                tramos.append((ini, fin, c.x, c.y, c.t))
            }
        }

        var j = 0, k = 0
        var rawX = 0.5, rawY = 0.5, ultimoMovimiento = -10.0
        var sx = 0.5, sy = 0.5, svx = 0.0, svy = 0.0          // cursor suavizado
        var zz = 1.0, vz = 0.0                                 // zoom
        var ccx = 0.5, ccy = 0.5, vcx = 0.0, vcy = 0.0         // centro del encuadre
        var ox = 0.5, oy = 0.5                                 // a dónde quiere ir el encuadre
        var enTramo = false
        var primero = true

        z.reserveCapacity(n); cx.reserveCapacity(n); cy.reserveCapacity(n)
        mx.reserveCapacity(n); my.reserveCapacity(n); alfa.reserveCapacity(n)

        for paso in 0..<n {
            let t = Double(paso) * dt
            // Ratón real en este instante
            if !raton.isEmpty {
                while j + 1 < raton.count && raton[j + 1].t <= t { j += 1 }
                let p = raton[j]
                if abs(p.x - rawX) > 0.0004 || abs(p.y - rawY) > 0.0004 { ultimoMovimiento = t }
                rawX = p.x; rawY = p.y
            }
            if primero { sx = rawX; sy = rawY; primero = false }
            muelle(&sx, &svx, hacia: rawX, omega: 22, dt: dt)
            muelle(&sy, &svy, hacia: rawY, omega: 22, dt: dt)

            // ¿Estamos en un tramo con zoom?
            while k < tramos.count && tramos[k].fin < t { k += 1 }
            let tramo = k < tramos.count && tramos[k].ini <= t ? tramos[k] : nil
            let objetivoZ = tramo == nil ? 1.0 : zoom

            if let tr = tramo {
                if !enTramo { ox = tr.x; oy = tr.y }           // al entrar, va directo al clic
                if t >= tr.primerClic {
                    // Después, sigue al ratón solo cuando se acerca al borde de lo que se ve.
                    let mitad = 0.5 / max(zz, 1) * 0.55
                    if abs(sx - ox) > mitad { ox = sx - (sx > ox ? mitad : -mitad) * 0.6 }
                    if abs(sy - oy) > mitad { oy = sy - (sy > oy ? mitad : -mitad) * 0.6 }
                }
            }
            enTramo = tramo != nil

            muelle(&zz, &vz, hacia: objetivoZ, omega: 4.2, dt: dt)
            muelle(&ccx, &vcx, hacia: ox, omega: 3.6, dt: dt)
            muelle(&ccy, &vcy, hacia: oy, omega: 3.6, dt: dt)
            let zr = max(zz, 1)
            let h = 0.5 / zr
            ccx = min(max(ccx, h), 1 - h)
            ccy = min(max(ccy, h), 1 - h)

            // El cursor se esconde si llevas un rato sin moverlo o si está fuera de la pantalla.
            let quieto = t - ultimoMovimiento
            var a = quieto < 2.5 ? 1.0 : max(0, 1 - (quieto - 2.5) / 0.4)
            if raton.isEmpty || rawX < 0 || rawX > 1 || rawY < 0 || rawY > 1 { a = 0 }

            z.append(zr); cx.append(ccx); cy.append(ccy)
            mx.append(sx); my.append(sy); alfa.append(a)
        }
    }
}

// MARK: - Lectura de fotogramas

private final class LectorVideo {
    private let lector: AVAssetReader
    private let salida: AVAssetReaderTrackOutput
    private let base: Double
    private var actual: (t: Double, pb: CVPixelBuffer)?
    private var siguiente: (t: Double, pb: CVPixelBuffer)?
    private var fin = false

    init(asset: AVAsset, pista: AVAssetTrack, base: Double) throws {
        lector = try AVAssetReader(asset: asset)
        salida = AVAssetReaderTrackOutput(track: pista, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        salida.alwaysCopiesSampleData = false
        lector.add(salida)
        self.base = base
        guard lector.startReading() else {
            throw lector.error ?? NSError(domain: "Burbuja", code: 3)
        }
    }

    private func leer() -> (t: Double, pb: CVPixelBuffer)? {
        while let sb = salida.copyNextSampleBuffer() {
            if let pb = CMSampleBufferGetImageBuffer(sb) {
                return (CMSampleBufferGetPresentationTimeStamp(sb).seconds - base, pb)
            }
        }
        fin = true
        return nil
    }

    /// El último fotograma que había en el instante `t` (o el primero, si aún no había ninguno).
    func fotograma(en t: Double) -> CVPixelBuffer? {
        if siguiente == nil && !fin { siguiente = leer() }
        while let s = siguiente, s.t <= t {
            actual = s
            siguiente = fin ? nil : leer()
        }
        return actual?.pb ?? siguiente?.pb
    }

    func cancelar() { lector.cancelReading() }
}

// MARK: - Montaje del vídeo pulido

struct ImagenCursor: @unchecked Sendable {
    let imagen: CGImage      // a 4× para que se vea nítido al ampliarlo
    let tamano: CGSize       // en puntos
    let punta: CGPoint       // punto activo, en puntos desde arriba a la izquierda

    /// Flecha estilo macOS (negra con borde blanco), dibujada a mano para que sea nítida a cualquier tamaño.
    static func flecha() -> ImagenCursor {
        let tam = CGSize(width: 18, height: 25)
        let punta = CGPoint(x: 3, y: 2.5)
        let escala: CGFloat = 4
        let ctx = CGContext(data: nil, width: Int(tam.width * escala), height: Int(tam.height * escala),
                            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Coordenadas desde arriba a la izquierda, como el cursor.
        ctx.translateBy(x: 0, y: tam.height * escala)
        ctx.scaleBy(x: escala, y: -escala)
        let p = CGMutablePath()
        let pts: [CGPoint] = [(0, 0), (0, 16.5), (4, 12.6), (6.8, 19), (9.4, 17.9), (6.7, 11.7), (12, 11.7)]
            .map { CGPoint(x: punta.x + $0.0, y: punta.y + $0.1) }
        p.addLines(between: pts)
        p.closeSubpath()
        ctx.setShadow(offset: CGSize(width: 0, height: -0.6), blur: 1.6, color: CGColor(gray: 0, alpha: 0.45))
        ctx.setLineJoin(.round)
        ctx.addPath(p)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.setLineWidth(2.6)
        ctx.drawPath(using: .fillStroke)
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.addPath(p)
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fillPath()
        return ImagenCursor(imagen: ctx.makeImage()!, tamano: tam, punta: punta)
    }
}

struct Pulidor: @unchecked Sendable {
    let pantalla: URL
    let camara: URL?
    let registro: Registro
    let fondo: Fondo
    let cursor: ImagenCursor
    var subtitulos = false
    var quitarSilencios = false
    /// Tramos que no salen en el vídeo final (las pausas), en segundos desde el inicio de la grabación.
    var cortesFijos: [(ini: Double, fin: Double)] = []
    var conZoom = true        // acercarse donde haces clic
    var conCursor = true      // cursor dibujado: más grande y suave
    var conClics = true       // círculo en cada clic
    var conMarco = true       // tarjeta con esquinas redondeadas sobre un fondo de color
    var zoom = 1.8
    let fps: Int32 = 30

    private static func anillo() -> CGImage {
        let lado = 256
        let ctx = CGContext(data: nil, width: lado, height: lado, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let r = CGRect(x: 0, y: 0, width: lado, height: lado).insetBy(dx: 14, dy: 14)
        // Se ve en fondos claros y oscuros: relleno suave, aro oscuro y un halo blanco por fuera.
        ctx.setFillColor(CGColor(gray: 0.1, alpha: 0.14))
        ctx.fillEllipse(in: r)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
        ctx.setLineWidth(5)
        ctx.strokeEllipse(in: r.insetBy(dx: -3, dy: -3))
        ctx.setStrokeColor(CGColor(gray: 0.1, alpha: 0.7))
        ctx.setLineWidth(8)
        ctx.strokeEllipse(in: r.insetBy(dx: 3, dy: 3))
        return ctx.makeImage()!
    }

    private static func conAlfa(_ img: CIImage, _ a: Double) -> CIImage {
        img.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: a)])
    }

    private static func redondo(_ rect: CGRect, radio: CGFloat, color: CIColor) -> CIImage {
        let g = CIFilter.roundedRectangleGenerator()
        g.extent = rect
        g.radius = Float(radio)
        g.color = color
        return g.outputImage ?? CIImage.empty()
    }

    private static func recortar(_ img: CIImage, mascara: CIImage, en rect: CGRect) -> CIImage {
        img.cropped(to: rect).applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: rect),
            kCIInputMaskImageKey: mascara,
        ])
    }

    /// Crea el vídeo pulido en `destino`. `progreso` recibe la etapa y un valor de 0 a 1.
    /// Si hay subtítulos, también se guarda un .srt junto al vídeo.
    func pulir(a destino: URL, progreso: @escaping @Sendable (String, Double) -> Void) async throws {
        let asset = AVURLAsset(url: pantalla)
        guard let pista = try await asset.loadTracks(withMediaType: .video).first else {
            throw NSError(domain: "Burbuja", code: 2, userInfo: [NSLocalizedDescriptionKey: "La grabación no tiene vídeo."])
        }
        let tam = try await pista.load(.naturalSize)
        let rango = try await pista.load(.timeRange)
        let base = rango.start.seconds
        let duracion = rango.duration.seconds
        guard duracion > 0.2, tam.width > 0, tam.height > 0 else {
            throw NSError(domain: "Burbuja", code: 2, userInfo: [NSLocalizedDescriptionKey: "La grabación es demasiado corta."])
        }
        let W = Double(tam.width), H = Double(tam.height)
        let r = W / H

        // Lienzo: la pantalla en una tarjeta con margen, como máximo 2560 px de ancho.
        let lienzoW = Double(min(Int(W), 2560) & ~1)
        let margen = conMarco ? (lienzoW * 0.045).rounded() : 0
        let tarjetaW = lienzoW - 2 * margen
        let tarjetaH = (tarjetaW / r).rounded()
        let lienzoH = Double(Int(tarjetaH + 2 * margen) & ~1)
        let lienzo = CGRect(x: 0, y: 0, width: lienzoW, height: lienzoH)
        let tarjeta = CGRect(x: margen, y: ((lienzoH - tarjetaH) / 2).rounded(), width: tarjetaW, height: tarjetaH)

        // Partes fijas: fondo con degradado + sombra de la tarjeta, y máscara de esquinas redondeadas.
        let (c1, c2) = fondo.colores
        let degradado = CIFilter.linearGradient()
        degradado.point0 = CGPoint(x: 0, y: lienzoH)
        degradado.point1 = CGPoint(x: lienzoW, y: 0)
        degradado.color0 = c1
        degradado.color1 = c2
        let radio = conMarco ? (tarjetaW * 0.014).rounded() : 0
        let sombra = Pulidor.redondo(tarjeta.offsetBy(dx: 0, dy: -lienzoW * 0.006), radio: radio,
                                     color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.45))
            .applyingGaussianBlur(sigma: lienzoW * 0.012)
        let fondoFijo = conMarco ? sombra.composited(over: degradado.outputImage!).cropped(to: lienzo)
                                 : CIImage(color: .black).cropped(to: lienzo)
        let mascaraTarjeta = Pulidor.redondo(tarjeta, radio: radio, color: .white)
        let anillo = CIImage(cgImage: Pulidor.anillo())
        let flecha = CIImage(cgImage: cursor.imagen)

        let plan = Plan(registro: registro, duracion: duracion, aspecto: r, zoom: conZoom ? zoom : 1)
        let clics = registro.clics.map { c -> (t: Double, x: Double, y: Double) in
            let v = aVideo(c.x, c.y, c.a, r); return (c.t, v.0, v.1)
        }
        let burbujas = registro.burbuja

        // Silencios y subtítulos (si algo falla aquí, el vídeo se pule igual, sin eso).
        var mapa = MapaTiempo(duracion: duracion, cortes: cortesFijos)
        var subs: [Subtitulo] = []
        if subtitulos || quitarSilencios {
            let audio = destino.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).m4a")
            defer { try? FileManager.default.removeItem(at: audio) }
            progreso("Escuchando el audio…", 0)
            if (try? await Voz.exportarAudio(de: asset, a: audio)) == true {
                if quitarSilencios, let niveles = try? Voz.niveles(de: audio) {
                    progreso("Buscando silencios…", 0)
                    let act = (try? Voz.actividad(de: asset, pista: pista, base: base, duracion: duracion)) ?? []
                    let cortes = Voz.cortes(niveles: niveles, actividad: act, clics: registro.clics.map(\.t), duracion: duracion)
                    mapa = MapaTiempo(duracion: duracion, cortes: cortes + cortesFijos)
                }
                if subtitulos {
                    progreso("Escribiendo subtítulos…", 0)
                    if let palabras = try? await Voz.transcribir(audio) {
                        // Al tiempo del vídeo final; lo que cae en un corte, fuera.
                        let enSalida = palabras.compactMap { w -> Palabra? in
                            guard let a = mapa.salida((w.ini + w.fin) / 2) else { return nil }
                            let d = (w.ini + w.fin) / 2 - w.ini
                            return Palabra(texto: w.texto, ini: a - d, fin: a + (w.fin - w.ini) - d)
                        }
                        subs = Voz.subtitulos(enSalida)
                    }
                }
            }
        }
        if !subs.isEmpty {
            try? Voz.srt(subs).write(to: destino.deletingPathExtension().appendingPathExtension("srt"),
                                     atomically: true, encoding: .utf8)
        }
        let tamanoLetra = max((tarjetaH * 0.045).rounded(), 22)
        var imagenesSubs: [Int: CIImage] = [:]
        var is_ = 0

        // Lectores
        let lectorPantalla = try LectorVideo(asset: asset, pista: pista, base: base)
        var lectorCamara: LectorVideo?
        var giroCamara = CGAffineTransform.identity
        if let camara, registro.desfaseCamara != nil, !burbujas.isEmpty {
            let ca = AVURLAsset(url: camara)
            if let cp = try? await ca.loadTracks(withMediaType: .video).first {
                let cr = try await cp.load(.timeRange)
                giroCamara = try await cp.load(.preferredTransform)
                lectorCamara = try? LectorVideo(asset: ca, pista: cp, base: cr.start.seconds)
            }
        }
        defer { lectorPantalla.cancelar(); lectorCamara?.cancelar() }

        // Escritor del vídeo (sin sonido; el sonido se añade al final tal cual, sin recomprimir).
        let soloVideo = destino.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: soloVideo) }
        let escritor = try AVAssetWriter(outputURL: soloVideo, fileType: .mp4)
        let entrada = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(lienzoW),
            AVVideoHeightKey: Int(lienzoH),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Int(lienzoW * lienzoH * 3.2),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: Int(fps),
                AVVideoMaxKeyFrameIntervalKey: Int(fps) * 2,
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        entrada.expectsMediaDataInRealTime = false
        let adaptador = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entrada, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(lienzoW),
            kCVPixelBufferHeightKey as String: Int(lienzoH),
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        escritor.add(entrada)
        guard escritor.startWriting() else { throw escritor.error ?? NSError(domain: "Burbuja", code: 4) }
        escritor.startSession(atSourceTime: .zero)

        let ctx = CIContext(options: [.cacheIntermediates: false])
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let total = Int(ceil(mapa.duracionSalida * Double(fps)))
        var ib = 0

        for n in 0..<total {
            try Task.checkCancellation()
            while !entrada.isReadyForMoreMediaData {
                if escritor.status == .failed { throw escritor.error ?? NSError(domain: "Burbuja", code: 5) }
                try await Task.sleep(for: .milliseconds(2))
            }
            let tSalida = Double(n) / Double(fps)
            let t = mapa.fuente(tSalida)
            let ok: Bool = autoreleasepool {
                guard let pb = lectorPantalla.fotograma(en: t) else { return true }
                let i = plan.i(t)
                let z = plan.z[i]
                let h = 0.5 / z
                let izq = plan.cx[i] - h, arriba = plan.cy[i] - h

                // Punto (normalizado, origen arriba-izq.) → píxel del lienzo (origen abajo-izq.)
                func enLienzo(_ x: Double, _ y: Double) -> CGPoint {
                    CGPoint(x: tarjeta.minX + (x - izq) * z * tarjetaW,
                            y: tarjeta.minY + (1 - (y - arriba) * z) * tarjetaH)
                }

                // 1. Pantalla con el zoom aplicado
                let s = z * tarjetaW / W
                let tx = tarjeta.minX - izq * z * tarjetaW
                let ty = tarjeta.minY + tarjetaH - z * tarjetaH * (1 - arriba)
                var contenido = CIImage(cvPixelBuffer: pb)
                    .transformed(by: CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: tx, ty: ty), highQualityDownsample: true)

                // 2. Efecto en cada clic: un círculo que se abre y se desvanece
                let duracionClic = 0.55
                for c in clics where conClics && t >= c.t && t - c.t < duracionClic {
                    let p = (t - c.t) / duracionClic
                    let suave = 1 - pow(1 - p, 3)
                    let d = tarjetaW * 0.032 * z.squareRoot() * (0.55 + 0.75 * suave)
                    let centro = enLienzo(c.x, c.y)
                    let img = anillo
                        .transformed(by: CGAffineTransform(scaleX: d / 256, y: d / 256))
                        .transformed(by: CGAffineTransform(translationX: centro.x - d / 2, y: centro.y - d / 2))
                    contenido = Pulidor.conAlfa(img, 1 - p).composited(over: contenido)
                }

                // 3. Cursor dibujado por nosotros: más grande y con el movimiento suavizado
                let alfa = plan.alfa[i]
                if conCursor && alfa > 0.01 {
                    let k = tarjetaW / registro.anchoPantalla * z * 1.5     // puntos → píxeles
                    let p = enLienzo(plan.mx[i], plan.my[i])
                    let img = flecha
                        .transformed(by: CGAffineTransform(scaleX: k / 4, y: k / 4))
                        .transformed(by: CGAffineTransform(translationX: p.x - cursor.punta.x * k,
                                                           y: p.y - (cursor.tamano.height - cursor.punta.y) * k))
                    contenido = Pulidor.conAlfa(img, alfa).composited(over: contenido)
                }

                // 4. Tarjeta con esquinas redondeadas sobre el fondo
                var imagen = Pulidor.recortar(contenido, mascara: mascaraTarjeta, en: tarjeta).composited(over: fondoFijo)

                // 5. Tu cámara en la burbuja (fija, no le afecta el zoom)
                if let lectorCamara, let desfase = registro.desfaseCamara {
                    while ib + 1 < burbujas.count && burbujas[ib + 1].t <= t { ib += 1 }
                    let b = burbujas[ib]
                    if b.x > -0.1 && b.x < 1.1 && b.y > -0.1 && b.y < 1.1,
                       let cpb = lectorCamara.fotograma(en: t - desfase) {
                        let v = aVideo(b.x, b.y, b.a, r)
                        let lado = b.lado * (b.a < r ? b.a / r : 1)
                        let d = lado * tarjetaW
                        let centro = CGPoint(x: tarjeta.minX + v.0 * tarjetaW, y: tarjeta.minY + (1 - v.1) * tarjetaH)
                        var cam = CIImage(cvPixelBuffer: cpb).transformed(by: giroCamara)
                        cam = cam.transformed(by: CGAffineTransform(translationX: -cam.extent.minX, y: -cam.extent.minY))
                        let esc = d / min(cam.extent.width, cam.extent.height)
                        cam = cam.transformed(by: CGAffineTransform(scaleX: esc, y: esc))
                        cam = cam.transformed(by: CGAffineTransform(translationX: centro.x - cam.extent.midX,
                                                                    y: centro.y - cam.extent.midY))
                        let borde = max(2, d * 0.02)
                        let circulo = CGRect(x: centro.x - d / 2, y: centro.y - d / 2, width: d, height: d)
                        let interior = circulo.insetBy(dx: borde, dy: borde)
                        let caraRecortada = Pulidor.recortar(cam, mascara: Pulidor.redondo(interior, radio: interior.width / 2, color: .white), en: interior)
                        let aro = Pulidor.redondo(circulo, radio: d / 2, color: .white)
                        let sombraB = Pulidor.redondo(circulo.offsetBy(dx: 0, dy: -d * 0.03), radio: d / 2,
                                                      color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.35))
                            .applyingGaussianBlur(sigma: d * 0.04)
                        imagen = caraRecortada.composited(over: aro.composited(over: sombraB)).composited(over: imagen)
                    }
                }

                // 6. Subtítulos, abajo y centrados
                while is_ < subs.count && subs[is_].fin <= tSalida { is_ += 1 }
                if is_ < subs.count, subs[is_].ini <= tSalida {
                    let sub = subs[is_]
                    if imagenesSubs[is_] == nil,
                       let cg = Voz.imagen(de: sub.texto, tamano: tamanoLetra, anchoMaximo: tarjetaW * 0.72) {
                        imagenesSubs = [is_: CIImage(cgImage: cg)]   // solo se guarda el actual
                    }
                    if let img = imagenesSubs[is_] {
                        let a = min(1, (tSalida - sub.ini) / 0.12, (sub.fin - tSalida) / 0.12)
                        let x = (lienzoW - img.extent.width) / 2
                        let y = tarjeta.minY + tarjetaH * 0.05
                        imagen = Pulidor.conAlfa(img.transformed(by: CGAffineTransform(translationX: x.rounded(), y: y.rounded())), a)
                            .composited(over: imagen)
                    }
                }

                guard let pool = adaptador.pixelBufferPool else { return false }
                var salida: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &salida)
                guard let salida else { return false }
                ctx.render(imagen.cropped(to: lienzo), to: salida, bounds: lienzo, colorSpace: srgb)
                return adaptador.append(salida, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: fps))
            }
            if !ok { throw escritor.error ?? NSError(domain: "Burbuja", code: 6, userInfo: [NSLocalizedDescriptionKey: "No se pudo escribir el vídeo."]) }
            if n % 10 == 0 { progreso("Preparando tu vídeo…", Double(n) / Double(total) * 0.97) }
        }
        entrada.markAsFinished()
        await escritor.finishWriting()
        if escritor.status != .completed { throw escritor.error ?? NSError(domain: "Burbuja", code: 7) }

        // Juntar el vídeo nuevo con el sonido original (sin recomprimir el sonido).
        let nuevo = AVURLAsset(url: soloVideo)
        let comp = AVMutableComposition()
        if let vp = try await nuevo.loadTracks(withMediaType: .video).first,
           let ct = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try ct.insertTimeRange(try await vp.load(.timeRange), of: vp, at: .zero)
        }
        for ap in try await asset.loadTracks(withMediaType: .audio) {
            let ar = try await ap.load(.timeRange)
            guard let ct = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            // Solo las partes que se conservan (sin los silencios quitados).
            for parte in mapa.partes {
                let ini = max(base + parte.ini, ar.start.seconds)
                let fin = min(base + parte.fin, ar.end.seconds)
                guard fin - ini > 0.001 else { continue }
                let rango = CMTimeRange(start: CMTime(seconds: ini, preferredTimescale: 48_000),
                                        end: CMTime(seconds: fin, preferredTimescale: 48_000))
                try ct.insertTimeRange(rango, of: ap,
                                       at: CMTime(seconds: parte.salida + (ini - base - parte.ini), preferredTimescale: 48_000))
            }
        }
        guard let exp = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
            throw NSError(domain: "Burbuja", code: 8)
        }
        try await exp.export(to: destino, as: .mp4)
        progreso("Listo", 1)
    }
}
