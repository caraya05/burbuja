import SwiftUI
import AppKit
@preconcurrency import AVFoundation
import ScreenCaptureKit

// MARK: - Burbuja de cámara (ventana flotante redonda)

final class VistaArrastrable: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
}

final class PanelFlotante: NSPanel {
    override var canBecomeKey: Bool { false }
}

@MainActor
final class Burbuja {
    static let compartida = Burbuja()

    let ventana: PanelFlotante
    private let vista = VistaArrastrable()
    private let sesion = AVCaptureSession()
    private let capa: AVCaptureVideoPreviewLayer
    private var configurada = false
    private let salidaCamara = AVCaptureMovieFileOutput()
    private let delegadoCamara = DelegadoCamara()

    private init() {
        ventana = PanelFlotante(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        ventana.isReleasedWhenClosed = false
        ventana.level = .floating
        ventana.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        ventana.isMovableByWindowBackground = true
        ventana.backgroundColor = .clear
        ventana.isOpaque = false
        ventana.hasShadow = true

        capa = AVCaptureVideoPreviewLayer(session: sesion)
        capa.videoGravity = .resizeAspectFill
        vista.wantsLayer = true
        vista.layer?.masksToBounds = true
        vista.layer?.borderColor = NSColor.white.cgColor
        vista.layer?.borderWidth = 4
        vista.layer?.backgroundColor = NSColor.black.cgColor
        vista.layer?.addSublayer(capa)
        ventana.contentView = vista

        if let p = NSScreen.main?.visibleFrame {
            ventana.setFrameOrigin(NSPoint(x: p.minX + 40, y: p.minY + 40))
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification,
                                               object: ventana, queue: .main) { _ in
            MainActor.assumeIsolated {
                if let id = Burbuja.compartida.pantallaID { Grabador.compartido.burbujaCambioDePantalla(id) }
            }
        }
    }

    /// Pantalla en la que está ahora la burbuja.
    var pantallaID: CGDirectDisplayID? { ventana.screen?.numeroDePantalla }

    /// Lleva la burbuja a otra pantalla, en el mismo sitio relativo (misma esquina).
    func mover(a id: CGDirectDisplayID) {
        guard pantallaID != id,
              let destino = NSScreen.screens.first(where: { $0.numeroDePantalla == id })?.visibleFrame else { return }
        let origen = (ventana.screen ?? NSScreen.main)?.visibleFrame ?? destino
        let f = ventana.frame
        let rx = origen.width > f.width ? (f.minX - origen.minX) / (origen.width - f.width) : 0
        let ry = origen.height > f.height ? (f.minY - origen.minY) / (origen.height - f.height) : 0
        let x = destino.minX + min(max(rx, 0), 1) * max(destino.width - f.width, 0)
        let y = destino.minY + min(max(ry, 0), 1) * max(destino.height - f.height, 0)
        ventana.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func mostrar(tamano: CGFloat) {
        configurar()
        cambiarTamano(tamano)
        ventana.orderFrontRegardless()
        let s = sesion
        DispatchQueue.global(qos: .userInitiated).async { if !s.isRunning { s.startRunning() } }
    }

    /// Graba la cámara en un archivo aparte (para ponerla encima del vídeo pulido).
    func empezarAGrabarCamara(en url: URL) -> Bool {
        guard sesion.isRunning, !salidaCamara.isRecording, salidaCamara.connection(with: .video) != nil else { return false }
        delegadoCamara.reiniciar()
        salidaCamara.startRecording(to: url, recordingDelegate: delegadoCamara)
        return true
    }

    /// Momento en que empezó a grabar la cámara.
    var inicioCamara: Double? { delegadoCamara.inicio }

    func detenerCamara() async -> URL? {
        let s = salidaCamara
        return await delegadoCamara.esperar { s.stopRecording() }
    }

    func ocultar() {
        ventana.orderOut(nil)
        let s = sesion
        DispatchQueue.global(qos: .utility).async { if s.isRunning { s.stopRunning() } }
    }

    func cambiarTamano(_ t: CGFloat) {
        var f = ventana.frame
        f.origin.y += f.height - t   // crece hacia abajo, manteniendo la esquina superior
        f.size = NSSize(width: t, height: t)
        ventana.setFrame(f, display: true)
        vista.layer?.cornerRadius = t / 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        capa.frame = NSRect(x: 0, y: 0, width: t, height: t)
        CATransaction.commit()
    }

    private func configurar() {
        guard !configurada else { return }
        configurada = true
        sesion.beginConfiguration()
        sesion.sessionPreset = .high
        if let cam = AVCaptureDevice.default(for: .video), let entrada = try? AVCaptureDeviceInput(device: cam),
           sesion.canAddInput(entrada) {
            sesion.addInput(entrada)
        }
        if sesion.canAddOutput(salidaCamara) { sesion.addOutput(salidaCamara) }
        sesion.commitConfiguration()
        // H.264: la cámara aparte ocupa mucho menos.
        if let c = salidaCamara.connection(with: .video) {
            salidaCamara.setOutputSettings([
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_000_000],
            ], for: c)
        }
        if let c = capa.connection, c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = true   // como un espejo, más natural
        }
    }
}

extension NSScreen {
    var numeroDePantalla: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }
}

// MARK: - Grabador (ScreenCaptureKit)

@MainActor
final class Grabador: NSObject, ObservableObject {
    static let compartido = Grabador()

    @Published var grabando = false
    /// Desde que pulsas «Empezar» hasta que el vídeo queda guardado (incluye la cuenta atrás).
    @Published var ocupado = false
    @Published var inicio: Date?
    @Published var cuentaAtras: Int?
    @Published var conCamara = true { didSet { actualizarBurbuja() } }
    @Published var tamano: Double = 200 { didSet { if conCamara { Burbuja.compartida.cambiarTamano(tamano) } } }
    @Published var conMicro = true
    @Published var conSonidoMac = false
    @Published var pantallas: [SCDisplay] = []
    @Published var pantallaID: CGDirectDisplayID = CGMainDisplayID() {
        didSet {
            guard pantallaID != oldValue else { return }
            if conCamara { Burbuja.compartida.mover(a: pantallaID) }
            if grabando { cambiarPantallaGrabando() }
            moverPildora()
        }
    }
    @Published var grabaciones: [URL] = []
    /// Pulir el vídeo al terminar: zoom en los clics, cursor suave, efecto de clic, marco con fondo.
    @Published var pulir = UserDefaults.standard.object(forKey: "pulir") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pulir, forKey: "pulir") }
    }
    @Published var fondo = Fondo(rawValue: UserDefaults.standard.integer(forKey: "fondo")) ?? .atardecer {
        didSet { UserDefaults.standard.set(fondo.rawValue, forKey: "fondo") }
    }
    /// De 0 a 1 mientras se prepara el vídeo pulido.
    @Published var progresoPulido: Double?

    let registrador = Registrador()
    private var puliendoEsta = false
    private var camaraEsta: URL?

    private var stream: SCStream?
    private var salida: SCRecordingOutput?
    private var archivo: URL?
    private var ventanasOcultas: [NSWindow] = []
    private lazy var pildora: PanelFlotante = {
        let p = PanelFlotante(contentRect: NSRect(x: 0, y: 0, width: 260, height: 56),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = true
        p.backgroundColor = .clear
        p.isOpaque = false
        p.contentView = NSHostingView(rootView: Pildora().environmentObject(self))
        return p
    }()

    let carpeta: URL = {
        let u = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Burbuja", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    /// Aquí se guardan las grabaciones sin pulir (por si acaso).
    var carpetaOriginales: URL {
        let u = carpeta.appendingPathComponent("Originales", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func preparar() {
        cargarGrabaciones()
        actualizarBurbuja()
        cargarPantallas()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Grabador.compartido.cargarPantallas() }
        }
    }

    func cargarPantallas() {
        Task {
            guard let c = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else { return }
            pantallas = c.displays
            if !c.displays.contains(where: { $0.displayID == pantallaID }) {
                pantallaID = Burbuja.compartida.pantallaID ?? CGMainDisplayID()
            }
        }
    }

    /// La burbuja se ha arrastrado a otra pantalla: se graba esa.
    func burbujaCambioDePantalla(_ id: CGDirectDisplayID) {
        guard conCamara else { return }
        pantallaID = id
    }

    /// Construye el filtro: toda la pantalla menos las ventanas de Burbuja, salvo la burbuja de cámara.
    private func filtro(para id: CGDirectDisplayID) async throws -> SCContentFilter {
        let contenido = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let pantalla = contenido.displays.first(where: { $0.displayID == id }) ?? contenido.displays.first else {
            throw NSError(domain: "Burbuja", code: 1, userInfo: [NSLocalizedDescriptionKey: "No se encontró la pantalla."])
        }
        let propia = contenido.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let numeroBurbuja = CGWindowID(Burbuja.compartida.ventana.windowNumber)
        let excepto = conCamara && !puliendoEsta ? contenido.windows.filter { $0.windowID == numeroBurbuja } : []
        return SCContentFilter(display: pantalla, excludingApplications: propia, exceptingWindows: excepto)
    }

    /// Cambia la pantalla grabada sin cortar el vídeo (la imagen se ajusta al tamaño del vídeo).
    private func cambiarPantallaGrabando() {
        guard let s = stream else { return }
        let id = pantallaID
        Task {
            do { try await s.updateContentFilter(try await filtro(para: id)) }
            catch { avisar("No se pudo cambiar de pantalla", error.localizedDescription) }
        }
    }

    func actualizarBurbuja() {
        guard conCamara else { Burbuja.compartida.ocultar(); return }
        Task {
            if await AVCaptureDevice.requestAccess(for: .video) {
                Burbuja.compartida.mostrar(tamano: tamano)
            } else {
                conCamara = false
                avisar("Burbuja no puede usar la cámara",
                       "Actívala en Ajustes del Sistema › Privacidad y seguridad › Cámara.")
            }
        }
    }

    func cargarGrabaciones() {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: [.creationDateKey],
                                                 options: [.skipsHiddenFiles])) ?? []
        grabaciones = items.filter { ["mp4", "mov"].contains($0.pathExtension.lowercased()) }
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return a > b
            }
    }

    // MARK: Empezar y detener

    func empezar() {
        guard !ocupado else { return }
        ocupado = true
        Task {
            // 1. Permiso de grabación de pantalla
            if !CGPreflightScreenCaptureAccess() {
                CGRequestScreenCaptureAccess()
                let a = NSAlert()
                a.messageText = "Falta el permiso para grabar la pantalla"
                a.informativeText = "Activa Burbuja en Ajustes del Sistema › Privacidad y seguridad › Grabación de pantalla y audio del sistema.\n\nSi ya aparece activada, quítala con «−», vuelve a añadirla y después cierra y abre Burbuja."
                a.addButton(withTitle: "Abrir Ajustes")
                a.addButton(withTitle: "Ahora no")
                NSApp.activate()
                if a.runModal() == .alertFirstButtonReturn,
                   let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
                ocupado = false
                return
            }
            // 2. Micrófono
            if conMicro, !(await AVCaptureDevice.requestAccess(for: .audio)) {
                conMicro = false
                avisar("Sin micrófono", "Se grabará sin tu voz. Puedes activarlo en Ajustes del Sistema › Privacidad y seguridad › Micrófono.")
            }
            // 3. Cuenta atrás (mientras, se esconde la ventana principal)
            ventanasOcultas = NSApp.windows.filter { $0.isVisible && !($0 is NSPanel) }
            ventanasOcultas.forEach { $0.orderOut(nil) }
            mostrarPildora()
            for n in [3, 2, 1] {
                cuentaAtras = n
                NSSound(named: "Tink")?.play()
                try? await Task.sleep(for: .seconds(1))
            }
            cuentaAtras = nil
            do {
                try await arrancar()
            } catch {
                ocultarPildora()
                devolverVentanas()
                ocupado = false
                avisar("No se pudo empezar a grabar", error.localizedDescription)
            }
        }
    }

    private func arrancar() async throws {
        // Si la burbuja está en otra pantalla, se graba esa.
        if conCamara, let id = Burbuja.compartida.pantallaID, id != pantallaID { pantallaID = id }
        puliendoEsta = pulir
        let filtro = try await filtro(para: pantallaID)

        let cfg = SCStreamConfiguration()
        let escala = CGFloat(filtro.pointPixelScale)
        cfg.width = Int(filtro.contentRect.width * escala)
        cfg.height = Int(filtro.contentRect.height * escala)
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        cfg.preservesAspectRatio = true   // si cambias a una pantalla de otra forma, sin deformarla
        cfg.showsCursor = !puliendoEsta   // al pulir, el cursor lo dibuja Burbuja (más grande y suave)
        cfg.capturesAudio = conSonidoMac
        cfg.excludesCurrentProcessAudio = true
        cfg.captureMicrophone = conMicro
        if conMicro { cfg.microphoneCaptureDeviceID = AVCaptureDevice.default(for: .audio)?.uniqueID }

        let fecha = Date().formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        let destino = urlLibre((puliendoEsta ? carpetaOriginales : carpeta).appendingPathComponent("Grabación \(fecha).mp4"))

        let rc = SCRecordingOutputConfiguration()
        rc.outputURL = destino
        rc.outputFileType = .mp4
        rc.videoCodecType = .h264

        let s = SCStream(filter: filtro, configuration: cfg, delegate: self)
        let out = SCRecordingOutput(configuration: rc, delegate: self)
        try s.addRecordingOutput(out)

        camaraEsta = nil
        if puliendoEsta {
            registrador.empezar(conBurbuja: conCamara)
            if conCamara {
                let u = destino.deletingPathExtension().appendingPathExtension("camara.mov")
                try? FileManager.default.removeItem(at: u)
                if Burbuja.compartida.empezarAGrabarCamara(en: u) { camaraEsta = u }
            }
        }
        do {
            try await s.startCapture()
        } catch {
            if puliendoEsta {
                _ = registrador.terminar(inicioCamara: nil)
                if camaraEsta != nil { _ = await Burbuja.compartida.detenerCamara() }
            }
            throw error
        }
        registrador.marcarInicio(forzar: false)

        stream = s
        salida = out
        archivo = destino
        inicio = Date()
        grabando = true
    }

    func detener() {
        guard let s = stream else { return }
        Task {
            try? await s.stopCapture()
        }
    }

    fileprivate func terminado(error: Error?) {
        guard grabando || stream != nil else { return }
        grabando = false
        inicio = nil
        stream = nil
        salida = nil
        ocultarPildora()
        devolverVentanas()
        let original = archivo
        archivo = nil

        guard puliendoEsta else {
            ocupado = false
            cargarGrabaciones()
            if let error {
                avisar("La grabación se detuvo", error.localizedDescription)
            } else if let original {
                NSSound(named: "Glass")?.play()
                mostrarEnFinder([original])
            }
            return
        }

        // Pulido: se sigue «ocupado» hasta que el vídeo final esté listo.
        progresoPulido = 0
        Task {
            let inicioCam = Burbuja.compartida.inicioCamara
            let registro = registrador.terminar(inicioCamara: inicioCam)
            let cam = camaraEsta != nil ? await Burbuja.compartida.detenerCamara() : nil
            guard let original, FileManager.default.fileExists(atPath: original.path) else {
                progresoPulido = nil
                ocupado = false
                avisar("La grabación se detuvo", error?.localizedDescription ?? "No se guardó el vídeo.")
                return
            }
            if let datos = try? JSONEncoder().encode(registro) {
                try? datos.write(to: original.deletingPathExtension().appendingPathExtension("json"))
            }
            let destino = urlLibre(carpeta.appendingPathComponent(original.lastPathComponent))
            let pulidor = Pulidor(pantalla: original, camara: cam, registro: registro,
                                  fondo: fondo, cursor: ImagenCursor.flecha())
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await pulidor.pulir(a: destino) { p in
                        Task { @MainActor in Grabador.compartido.progresoPulido = p }
                    }
                }.value
                progresoPulido = nil
                ocupado = false
                cargarGrabaciones()
                NSSound(named: "Glass")?.play()
                mostrarEnFinder([destino])
            } catch {
                progresoPulido = nil
                ocupado = false
                try? FileManager.default.removeItem(at: destino)
                cargarGrabaciones()
                avisar("No se pudo pulir el vídeo",
                       "La grabación original está guardada en Películas › Burbuja › Originales.\n\n\(error.localizedDescription)")
                mostrarEnFinder([original])
            }
        }
    }

    private func devolverVentanas() {
        ventanasOcultas.forEach { $0.makeKeyAndOrderFront(nil) }
        ventanasOcultas = []
        NSApp.activate()
    }

    private func mostrarPildora() {
        moverPildora()
        pildora.orderFrontRegardless()
    }

    /// La pastilla de «Detener» va siempre arriba, en la pantalla que se está grabando.
    private func moverPildora() {
        let pantalla = NSScreen.screens.first(where: { $0.numeroDePantalla == pantallaID }) ?? NSScreen.main
        if let p = pantalla?.visibleFrame {
            pildora.setFrameOrigin(NSPoint(x: p.midX - 130, y: p.maxY - 72))
        }
    }

    private func ocultarPildora() { pildora.orderOut(nil) }
}

extension Grabador: SCStreamDelegate, SCRecordingOutputDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in Grabador.compartido.terminado(error: error) }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in Grabador.compartido.terminado(error: error) }
    }
    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in Grabador.compartido.registrador.marcarInicio(forzar: true) }
    }
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in Grabador.compartido.terminado(error: nil) }
    }
}

// MARK: - Vistas

struct Pildora: View {
    @EnvironmentObject var g: Grabador

    var body: some View {
        HStack(spacing: 12) {
            if let n = g.cuentaAtras {
                Text("Empieza en \(n)…")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .frame(maxWidth: .infinity)
            } else {
                Circle().fill(.red).frame(width: 12, height: 12)
                    .symbolEffect(.pulse)
                    .opacity(g.grabando ? 1 : 0.3)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(tiempo(desde: g.inicio, ahora: ctx.date))
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                Spacer()
                Button { g.detener() } label: { Label("Detener", systemImage: "stop.fill") }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 260, height: 56)
        .glassEffect(.regular, in: Capsule())
    }

    private func tiempo(desde: Date?, ahora: Date) -> String {
        let s = Int(ahora.timeIntervalSince(desde ?? ahora))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

struct VistaPrincipal: View {
    @EnvironmentObject var g: Grabador

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Form {
                    Section {
                        Toggle(isOn: $g.conCamara) { Label("Mi cámara en una burbuja", systemImage: "person.crop.circle") }
                        if g.conCamara {
                            Picker("Tamaño de la burbuja", selection: $g.tamano) {
                                Text("Pequeña").tag(140.0)
                                Text("Mediana").tag(200.0)
                                Text("Grande").tag(280.0)
                            }
                            .pickerStyle(.segmented)
                        }
                        Toggle(isOn: $g.conMicro) { Label("Mi voz (micrófono)", systemImage: "mic") }
                        Toggle(isOn: $g.conSonidoMac) { Label("Sonido del Mac (vídeos, música…)", systemImage: "speaker.wave.2") }
                        if g.pantallas.count > 1 {
                            Picker("Pantalla", selection: $g.pantallaID) {
                                ForEach(g.pantallas, id: \.displayID) { p in
                                    Text(p.displayID == CGMainDisplayID() ? "Principal (\(p.width)×\(p.height))" : "Otra (\(p.width)×\(p.height))")
                                        .tag(p.displayID)
                                }
                            }
                        }
                    } footer: {
                        if g.conCamara {
                            Text(g.pantallas.count > 1
                                 ? "Se graba la pantalla donde está la burbuja: arrástrala a otra (incluso grabando) y la grabación la sigue."
                                 : "Arrastra la burbuja a la esquina que prefieras antes de empezar.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        Toggle(isOn: $g.pulir) { Label("Pulir el vídeo al terminar", systemImage: "wand.and.stars") }
                        if g.pulir {
                            Picker("Fondo", selection: $g.fondo) {
                                ForEach(Fondo.allCases) { f in Text(f.nombre).tag(f) }
                            }
                        }
                    } footer: {
                        Text(g.pulir
                             ? "Zoom donde haces clic, cursor más grande y suave, un círculo en cada clic y la pantalla en un marco. El original se guarda en Películas › Burbuja › Originales."
                             : "El vídeo se guarda tal cual se grabó.")
                            .foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(height: (g.conCamara ? 250 : 200) + (g.pulir ? 175 : 115))

                Button { g.empezar() } label: {
                    Label("Empezar a grabar", systemImage: "record.circle")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)
                .disabled(g.ocupado)
                .padding([.horizontal, .bottom], 16)
            }
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            if let p = g.progresoPulido {
                HStack(spacing: 12) {
                    Image(systemName: "wand.and.stars").font(.title3).foregroundStyle(.tint)
                        .symbolEffect(.pulse)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Preparando tu vídeo… \(Int(p * 100)) %").font(.callout.weight(.medium)).monospacedDigit()
                        ProgressView(value: p)
                    }
                }
                .padding(14)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Grabaciones").font(.headline)
                    Spacer()
                    Button { mostrarEnFinder([g.carpeta]) } label: { Label("Abrir carpeta", systemImage: "folder") }
                        .buttonStyle(.borderless)
                }
                if g.grabaciones.isEmpty {
                    Text("Aquí aparecerán tus vídeos. Se guardan en Películas › Burbuja.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else {
                    List(g.grabaciones, id: \.self) { u in
                        HStack {
                            Image(systemName: "film").foregroundStyle(.secondary)
                            Text(u.deletingPathExtension().lastPathComponent).lineLimit(1)
                            Spacer()
                            Text(tamanoTexto(tamanoDe(u))).foregroundStyle(.secondary).monospacedDigit()
                            Button { NSWorkspace.shared.open(u) } label: { Image(systemName: "play.circle.fill") }
                                .buttonStyle(.borderless).help("Ver")
                            Button { mostrarEnFinder([u]) } label: { Image(systemName: "magnifyingglass") }
                                .buttonStyle(.borderless).help("Mostrar en el Finder")
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(16)
        .frame(minWidth: 460, minHeight: 680)
        .tint(.red)
        .containerBackground(.ultraThinMaterial, for: .window)
        .onAppear { g.preparar() }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        MainActor.assumeIsolated { !Grabador.compartido.ocupado }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Burbuja.compartida.ocultar() }
    }
}

@main
struct BurbujaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var g = Grabador.compartido

    var body: some Scene {
        Window("Burbuja", id: "principal") {
            VistaPrincipal().environmentObject(g)
        }
        .defaultSize(width: 480, height: 780)
        .windowResizability(.contentMinSize)

        MenuBarExtra(isInserted: Binding(get: { g.grabando }, set: { _ in })) {
            Button("Detener grabación") { g.detener() }
        } label: {
            Image(systemName: "record.circle.fill")
        }
    }
}
