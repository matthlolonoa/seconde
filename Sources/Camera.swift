import AVFoundation
import SwiftUI
import UIKit

final class Camera: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    enum Etat: Equatable { case demarrage, prete, enregistre, refusee, erreur(String) }

    @Published var etat: Etat = .demarrage
    @Published var prise: URL?
    @Published var frontale = false
    @Published var zoom: CGFloat = 1
    @Published var zooms: [CGFloat] = [1]

    let session = AVCaptureSession()
    private let sortie = AVCaptureMovieFileOutput()
    private let file = DispatchQueue(label: "camera")
    // Utilisés uniquement sur `file`.
    private var appareil: AVCaptureDevice?
    private var base: CGFloat = 1

    func demarrer() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            await MainActor.run { self.etat = .refusee }
            return
        }
        let micro = await AVCaptureDevice.requestAccess(for: .audio)
        let position: AVCaptureDevice.Position = frontale ? .front : .back
        file.async {
            self.configurer(position, micro: micro)
            self.session.startRunning()
        }
    }

    func arreter() {
        file.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func retourner() {
        guard etat == .prete else { return }
        frontale.toggle()
        etat = .demarrage
        let position: AVCaptureDevice.Position = frontale ? .front : .back
        let micro = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        file.async { self.configurer(position, micro: micro) }
    }

    func choisirZoom(_ valeur: CGFloat) {
        zoom = valeur
        file.async {
            guard let a = self.appareil, (try? a.lockForConfiguration()) != nil else { return }
            let facteur = min(max(valeur * self.base, a.minAvailableVideoZoomFactor), a.maxAvailableVideoZoomFactor)
            a.ramp(toVideoZoomFactor: facteur, withRate: 8)
            a.unlockForConfiguration()
        }
    }

    func filmer() {
        guard etat == .prete else { return }
        etat = .enregistre
        file.async {
            guard self.session.isRunning, !self.sortie.isRecording,
                  let connexion = self.sortie.connection(with: .video), connexion.isActive else {
                self.publier(.prete)
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("prise-\(UUID().uuidString).mov")
            self.sortie.startRecording(to: url, recordingDelegate: self)
        }
    }

    private func publier(_ e: Etat) { DispatchQueue.main.async { self.etat = e } }

    private func configurer(_ position: AVCaptureDevice.Position, micro: Bool) {
        let types: [AVCaptureDevice.DeviceType] = position == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera]
            : [.builtInWideAngleCamera]
        guard let a = types.lazy.compactMap({ AVCaptureDevice.default($0, for: .video, position: position) }).first,
              let entree = try? AVCaptureDeviceInput(device: a) else {
            publier(.erreur("Caméra indisponible."))
            return
        }

        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.sessionPreset = .high
        guard session.canAddInput(entree) else {
            session.commitConfiguration()
            publier(.erreur("Caméra indisponible."))
            return
        }
        session.addInput(entree)
        if micro, let m = AVCaptureDevice.default(for: .audio),
           let son = try? AVCaptureDeviceInput(device: m), session.canAddInput(son) {
            session.addInput(son)
        }
        if !session.outputs.contains(sortie), session.canAddOutput(sortie) { session.addOutput(sortie) }
        sortie.maxRecordedDuration = CMTime(seconds: Projet.dureePrise, preferredTimescale: 600)

        let formats: [AVCaptureSession.Preset] = Qualite.actuelle == .uhd
            ? [.hd4K3840x2160, .hd1920x1080] : [.hd1920x1080]
        if let f = formats.first(where: { session.canSetSessionPreset($0) }) { session.sessionPreset = f }

        if let c = sortie.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .auto }
        }
        session.commitConfiguration()

        // Sur un appareil multi-objectifs, le grand-angle principal correspond au premier seuil.
        appareil = a
        let ultra = a.deviceType == .builtInTripleCamera || a.deviceType == .builtInDualWideCamera
        base = ultra ? CGFloat(a.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 2) : 1

        if (try? a.lockForConfiguration()) != nil {
            let i = Double(Projet.imagesParSeconde)
            if a.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= i && i <= $0.maxFrameRate }) {
                let duree = CMTime(value: 1, timescale: Projet.imagesParSeconde)
                a.activeVideoMinFrameDuration = duree
                a.activeVideoMaxFrameDuration = duree
            }
            a.videoZoomFactor = min(max(base, a.minAvailableVideoZoomFactor), a.maxAvailableVideoZoomFactor)
            a.unlockForConfiguration()
        }
        DispatchQueue.main.async {
            self.zooms = position == .front ? [1] : (ultra ? [0.5, 1, 2] : [1, 2])
            self.zoom = 1
            self.etat = .prete
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        // Atteindre la durée maximale est signalé comme une « erreur » alors que la prise est bonne.
        let reussie = error == nil
            || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false)
        DispatchQueue.main.async {
            self.etat = reussie ? .prete : .erreur(error?.localizedDescription ?? "Enregistrement impossible.")
            if reussie { self.prise = url }
        }
    }
}

struct ApercuCamera: UIViewRepresentable {
    let session: AVCaptureSession

    final class Vue: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var calque: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Vue {
        let v = Vue()
        v.calque.session = session
        v.calque.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ v: Vue, context: Context) {}
}
