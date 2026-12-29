// The Shortcuts action "Get Sundial Wallpaper". iOS lets no app set the wallpaper, but Shortcuts'
// "Set Wallpaper" action can take an image from an app, and an automation can run both at a time of
// day: the nearest thing to Android's DailyWallpaper.kt. The action draws what the Android
// wallpaper drew, at this moment, at the screen's full size.
//
// It runs in the app's own process, so it has the app's settings (style, astrology mode) even in a
// sideloaded build without the App Group, which the widgets do not.

import AppIntents
import SundialRender
import UIKit
import UniformTypeIdentifiers

enum SundialWallpaperView: String, AppEnum {
    case solar
    case earth

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sundial View"
    static let caseDisplayRepresentations: [SundialWallpaperView: DisplayRepresentation] = [
        .solar: "Solar view",
        .earth: "Earth view",
    ]
}

struct GetSundialWallpaperIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Sundial Wallpaper"
    static let description: IntentDescription? = IntentDescription(
        "Draws the instrument as it stands now, as an image the size of this screen. Pass it to Set Wallpaper.")
    /// An automation runs it while the phone is locked.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "View", default: .solar)
    var view: SundialWallpaperView

    static var parameterSummary: some ParameterSummary {
        Summary("Get Sundial wallpaper of the \(\.$view)")
    }

    /// On the main actor, as the app draws: SundialKit's image caches are shared by the process.
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        // The screen in portrait, in points: there may be no window scene in the background.
        let screen = UIScreen.main
        let size = CGSize(width: min(screen.bounds.width, screen.bounds.height),
                          height: max(screen.bounds.width, screen.bounds.height))
        let scale = screen.scale
        let now = Date()

        let instrument = SundialResources.makeInstrument(layout: .phone, density: Double(scale), now: now)
        instrument.setSouthernHemisphere(false)
        // No reading, as in the widgets: the wallpaper card does not say that AI wrote it.
        instrument.setZodiacProfile(SundialResources.settings().zodiac.get(), horoscope: nil)

        guard let image = InstrumentImage.wallpaper(instrument, size: size, scale: scale, instant: now,
                                                    state: view == .earth ? .geocentric : .heliocentric),
              let png = UIImage(cgImage: image).pngData() else {
            throw SundialWallpaperError.notDrawn
        }
        return .result(value: IntentFile(data: png, filename: "Sundial.png", type: .png))
    }
}

enum SundialWallpaperError: Error, CustomLocalizedStringResourceConvertible {
    case notDrawn

    var localizedStringResource: LocalizedStringResource { "Sundial could not draw the wallpaper." }
}

/// Lists the action under Sundial in Shortcuts as soon as the app is installed.
struct SundialShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: GetSundialWallpaperIntent(),
                    phrases: ["Get \(.applicationName) wallpaper"],
                    shortTitle: "Get Wallpaper",
                    systemImageName: "sun.max")
    }
}
