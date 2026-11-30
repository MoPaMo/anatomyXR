import Foundation

/// Einstellungen für die Darstellung in der Brille. Standardwerte für eine
/// Gear VR mit einem 6,1″-iPhone (460 ppi); die Linsenwerte sind Schätzungen
/// und werden in der App mit dem Testgitter kalibriert.
public struct StereoSettings: Codable, Hashable, Sendable {
    public enum DisplayMode: String, Codable, CaseIterable, Sendable {
        /// iPhone in der Hand, ein Bild (Entwicklungs- und Testmodus).
        case hand
        /// iPhone in der Brille, ein Bild je Auge.
        case headset
    }

    public enum Background: String, Codable, CaseIterable, Sendable {
        /// Kamerabild (AR); nur das Modell ist echt räumlich.
        case camera
        /// Dunkler Raum ohne Kamerabild (VR).
        case darkRoom
    }

    public enum CameraSize: String, Codable, CaseIterable, Sendable {
        /// Kamerabild im echten Blickwinkel: Kopfbewegung und Bild passen 1:1,
        /// das Bild füllt aber nicht das ganze Sichtfeld.
        case trueSize
        /// Kamerabild füllt das Auge; dafür wirkt alles vergrößert und dreht
        /// sich bei Kopfbewegung schneller (kann Übelkeit auslösen).
        case fill
    }

    public var displayMode: DisplayMode = .hand
    public var background: Background = .camera
    public var cameraSize: CameraSize = .trueSize
    /// Augenabstand für die beiden virtuellen Kameras.
    public var ipdMM: Double = 64
    /// Abstand der Linsenmitten; dort liegen die Bildmitten auf dem Display.
    public var lensSeparationMM: Double = 62
    /// Linsenmitte über (+) bzw. unter (−) der Bildschirmmitte.
    public var verticalOffsetMM: Double = 0
    public var screenPPI: Double = 460
    /// Vertikales Sichtfeld je Auge (bei „echter Größe“ bzw. VR-Raum).
    public var fieldOfViewDegrees: Double = 90
    public var distortionEnabled = true
    /// Koeffizienten der Gegenverzerrung r' = r · (1 + k1 r² + k2 r⁴).
    public var k1: Double = 0.22
    public var k2: Double = 0.24
    /// Abstand von Fadenkreuz, Label und Karten in der Brille.
    public var hudDistanceM: Double = 1.0

    public init() {}

    public static let gearVR = StereoSettings()

    // Fehlende Schlüssel (ältere gespeicherte Einstellungen) bekommen Standardwerte.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = StereoSettings()
        displayMode = try container.decodeIfPresent(DisplayMode.self, forKey: .displayMode) ?? defaults.displayMode
        background = try container.decodeIfPresent(Background.self, forKey: .background) ?? defaults.background
        cameraSize = try container.decodeIfPresent(CameraSize.self, forKey: .cameraSize) ?? defaults.cameraSize
        ipdMM = try container.decodeIfPresent(Double.self, forKey: .ipdMM) ?? defaults.ipdMM
        lensSeparationMM = try container.decodeIfPresent(Double.self, forKey: .lensSeparationMM) ?? defaults.lensSeparationMM
        verticalOffsetMM = try container.decodeIfPresent(Double.self, forKey: .verticalOffsetMM) ?? defaults.verticalOffsetMM
        screenPPI = try container.decodeIfPresent(Double.self, forKey: .screenPPI) ?? defaults.screenPPI
        fieldOfViewDegrees = try container.decodeIfPresent(Double.self, forKey: .fieldOfViewDegrees) ?? defaults.fieldOfViewDegrees
        distortionEnabled = try container.decodeIfPresent(Bool.self, forKey: .distortionEnabled) ?? defaults.distortionEnabled
        k1 = try container.decodeIfPresent(Double.self, forKey: .k1) ?? defaults.k1
        k2 = try container.decodeIfPresent(Double.self, forKey: .k2) ?? defaults.k2
        hudDistanceM = try container.decodeIfPresent(Double.self, forKey: .hudDistanceM) ?? defaults.hudDistanceM
    }
}

/// Lage eines Augenbilds auf dem Display (Pixel, Ursprung oben links).
public struct EyeViewport: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    /// Linsenmitte innerhalb des Viewports, 0…1 (oben links = 0, 0).
    public var lensCenterU: Double
    public var lensCenterV: Double

    public var aspect: Double { width / height }
}

/// Geometrie der Stereo-Darstellung, rein rechnerisch und testbar. Der Metal-
/// Shader `StereoShaders.metal.txt` setzt `distortedSource` 1:1 um.
public enum StereoLayout {
    /// Linkes und rechtes Augenbild im Querformat. Jedes Bild ist um seine
    /// Linsenmitte zentriert und reicht bis zur Bildschirmmitte bzw. zum Rand.
    public static func viewports(drawableWidth width: Double, drawableHeight height: Double,
                                 settings: StereoSettings) -> [EyeViewport] {
        let pixelsPerMM = settings.screenPPI / 25.4
        let halfSeparation = settings.lensSeparationMM / 2 * pixelsPerMM
        let halfWidth = max(1, min(halfSeparation, width / 2 - halfSeparation))
        let lensY = min(max(height / 2 - settings.verticalOffsetMM * pixelsPerMM, 0), height)
        return [-1.0, 1.0].map { side in
            let lensX = width / 2 + side * halfSeparation
            return EyeViewport(
                x: lensX - halfWidth, y: 0, width: 2 * halfWidth, height: height,
                lensCenterU: 0.5, lensCenterV: lensY / height
            )
        }
    }

    /// Gegenverzerrung: Für den Bildpunkt (u, v) im Augenbild liefert die
    /// Funktion den Punkt des gerenderten Augenbilds, der dort angezeigt wird,
    /// oder `nil`, wenn er außerhalb liegt (schwarz). Die Mitte des gerenderten
    /// Bilds landet unter der Linsenmitte. Der Radius ist auf die halbe
    /// Viewport-Höhe normiert; die Skalierung hält den Rand auf Linsenhöhe fest.
    public static func distortedSource(u: Double, v: Double, viewport: EyeViewport,
                                       k1: Double, k2: Double) -> (u: Double, v: Double)? {
        let aspect = viewport.aspect
        let px = (u - viewport.lensCenterU) * 2 * aspect
        let py = (v - viewport.lensCenterV) * 2
        let r2 = px * px + py * py
        let factor = (1 + k1 * r2 + k2 * r2 * r2) / (1 + k1 + k2)
        let su = 0.5 + px * factor / (2 * aspect)
        let sv = 0.5 + py * factor / 2
        guard (0...1).contains(su), (0...1).contains(sv) else { return nil }
        return (su, sv)
    }

    /// Ausdehnung des Kamerabilds im Augenbild (normierte Gerätekoordinaten,
    /// 1 = Viewport-Rand). Werte über 1 werden abgeschnitten.
    /// - Parameters:
    ///   - cameraTanX/Y: halbe Blickwinkel der Kamera als Tangens.
    ///   - eyeTanY: halber vertikaler Blickwinkel des Auges als Tangens.
    public static func backgroundExtent(cameraTanX: Double, cameraTanY: Double,
                                        eyeTanY: Double, aspect: Double) -> (x: Double, y: Double) {
        (cameraTanX / (eyeTanY * aspect), cameraTanY / eyeTanY)
    }

    /// Halber vertikaler Blickwinkel je Auge als Tangens.
    public static func eyeTanY(settings: StereoSettings, cameraTanY: Double) -> Double {
        switch (settings.background, settings.cameraSize) {
        case (.camera, .fill): cameraTanY
        default: tan(settings.fieldOfViewDegrees * .pi / 360)
        }
    }
}
