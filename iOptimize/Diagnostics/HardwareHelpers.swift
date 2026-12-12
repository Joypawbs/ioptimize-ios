import AVFoundation
import SwiftUI
import UIKit

// MARK: - Multitáctil

/// Vista de UIKit con multitáctil activado: SwiftUI no da la posición de cada dedo por separado.
struct TouchCanvas: UIViewRepresentable {
    @Binding var points: [CGPoint]
    @Binding var maxTouches: Int

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        view.onChange = { touches in
            points = touches
            maxTouches = max(maxTouches, touches.count)
        }
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {}

    final class TouchView: UIView {
        var onChange: (([CGPoint]) -> Void)?
        private var active = Set<UITouch>()

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { active.formUnion(touches); report() }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { report() }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { active.subtract(touches); report() }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { active.subtract(touches); report() }

        private func report() { onChange?(active.map { $0.location(in: self) }) }
    }
}

// MARK: - Altavoces

/// Genera un tono de 880 Hz y lo manda a la izquierda (pan −1), a la derecha (+1) o a ambos (0).
/// Los dos altavoces del iPhone se distinguen mejor con el iPhone en horizontal; qué altavoz
/// toca cada lado lo decide iOS según la orientación, por eso la app no lo afirma.
@MainActor
final class TonePlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var buffer: AVAudioPCMBuffer?

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        let frames = AVAudioFrameCount(44_100 * 0.8)
        if let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let samples = buffer.floatChannelData?[0] {
            buffer.frameLength = frames
            for i in 0..<Int(frames) {
                // Entrada y salida suaves (40 ms) para que no suene un clic
                let edge = min(Double(i), Double(Int(frames) - i)) / (44_100 * 0.04)
                samples[i] = Float(sin(2 * .pi * 880 * Double(i) / 44_100) * 0.5 * min(edge, 1))
            }
            self.buffer = buffer
        }
    }

    func play(pan: Float) {
        guard let buffer else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning { try? engine.start() }
        player.pan = pan
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
    }

    func stop() {
        player.stop()
        engine.stop()
    }
}

// MARK: - Micrófono

/// Graba 3 segundos en un archivo temporal, lo reproduce y lo borra. No se guarda nada.
@MainActor
@Observable
final class MicTester {
    enum State { case idle, recording, playing, denied }
    private(set) var state: State = .idle
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("prueba-microfono.m4a")

    func recordAndPlay() async {
        guard state == .idle else { return }
        // El permiso se pide aquí, al tocar «Grabar», y no al abrir la app
        guard await AVAudioApplication.requestRecordPermission() else { state = .denied; return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, options: [.defaultToSpeaker])
        try? session.setActive(true)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
        guard let recorder = try? AVAudioRecorder(url: url, settings: settings) else { return }
        self.recorder = recorder
        state = .recording
        recorder.record(forDuration: 3)
        try? await Task.sleep(for: .seconds(3.2))
        recorder.stop()
        state = .playing
        if let player = try? AVAudioPlayer(contentsOf: url) {
            self.player = player
            player.play()
            try? await Task.sleep(for: .seconds(player.duration + 0.2))
        }
        try? FileManager.default.removeItem(at: url)
        state = .idle
    }
}

// MARK: - Cámaras

/// Vista previa de una cámara con AVCaptureSession. Se pide el permiso al abrir la prueba.
@MainActor
@Observable
final class CameraTester {
    enum Access { case unknown, granted, denied }
    private(set) var access: Access = .unknown
    let session = AVCaptureSession()
    private(set) var devices: [AVCaptureDevice] = []
    private(set) var index = 0

    var current: AVCaptureDevice? { devices.indices.contains(index) ? devices[index] : nil }

    func prepare() async {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        access = granted ? .granted : .denied
        guard granted else { return }
        devices = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera],
            mediaType: .video, position: .unspecified).devices
        select(0)
    }

    func next() { if !devices.isEmpty { select((index + 1) % devices.count) } }

    private func select(_ i: Int) {
        guard devices.indices.contains(i), let input = try? AVCaptureDeviceInput(device: devices[i]) else { return }
        index = i
        session.beginConfiguration()
        session.inputs.forEach { session.removeInput($0) }
        if session.canAddInput(input) { session.addInput(input) }
        session.commitConfiguration()
        let session = session
        // startRunning bloquea: se hace fuera del hilo principal
        if !session.isRunning { DispatchQueue.global(qos: .userInitiated).async { session.startRunning() } }
    }

    func stop() {
        let session = session
        DispatchQueue.global(qos: .userInitiated).async { session.stopRunning() }
    }

    func name(_ device: AVCaptureDevice) -> String {
        let side = device.position == .front ? String(localized: "Frontal") : String(localized: "Trasera")
        return "\(side) · \(device.localizedName)"
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
