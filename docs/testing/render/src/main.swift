import CoreText
import SwiftUI

setvbuf(stdout, nil, _IOLBF, 0)
for font in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [] {
    CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil)
}
MainActor.assumeIsolated {
    if !Bundle.main.preferredLocalizations.contains(where: { $0.hasPrefix(Options.language.prefix(2)) }) {
        fail("the app has no \(Options.language) (Localizable.xcstrings)")
    }
    if Options.game == "notice" { Notices.everything() } else { Shoot.everything(of: pictures) }
}
exit(0)
