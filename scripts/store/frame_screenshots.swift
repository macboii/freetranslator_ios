// Frames raw app screenshots for the App Store: a large caption on top, the screen below.
// 1320×2868 (6.9-inch). CoreText shapes every script (Arabic, Hindi, Thai) correctly.
// Run: swift scripts/store/frame_screenshots.swift <raw dir> <captions.json> <out dir> [locale,locale]
//   raw dir holds <ui language>/<n>_<name>.png from AppStoreScreenshotUITests.
import AppKit

let args = CommandLine.arguments
let raw = URL(fileURLWithPath: args[1])
let captionsURL = URL(fileURLWithPath: args[2])
let out = URL(fileURLWithPath: args[3])
let only = args.count > 4 ? Set(args[4].split(separator: ",").map(String.init)) : nil

struct Caption: Decodable { let title: String; let sub: String }
let captions = try JSONDecoder().decode([String: [Caption]].self, from: Data(contentsOf: captionsURL))

let uiLanguages = ["ko", "en", "ja", "zh-Hans", "zh-Hant", "pt-BR", "es", "de", "fr", "vi", "th", "id"]
/// Store languages without their own app UI show the closest UI language (English by default).
func uiLanguage(_ locale: String) -> String {
    if uiLanguages.contains(locale) { return locale }
    switch locale {
    case "es-MX": return "es"
    case "pt-PT": return "pt-BR"
    default: return "en"
    }
}
let rtl: Set<String> = ["ar", "he"]
let screens = ["1_home", "2_recording", "3_word", "4_camera", "5_vocabulary", "6_history"]

let width = 1320, height = 2868
let accentTop = NSColor(srgbRed: 0.40, green: 0.38, blue: 0.92, alpha: 1)
let accentBottom = NSColor(srgbRed: 0.27, green: 0.25, blue: 0.72, alpha: 1)

func draw(_ text: String, font: NSFont, color: NSColor, in rect: CGRect, rightToLeft: Bool) -> CGFloat {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineBreakMode = .byWordWrapping
    style.lineHeightMultiple = 1.05
    style.lineBreakStrategy = [.hangulWordPriority, .pushOut]
    style.baseWritingDirection = rightToLeft ? .rightToLeft : .natural
    let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    let bounds = string.boundingRect(with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
    string.draw(with: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: ceil(bounds.height)),
                options: [.usesLineFragmentOrigin, .usesFontLeading])
    return ceil(bounds.height)
}

/// Largest font size (down to `minimum`) at which `text` fits in `lines` lines.
func fittingFont(_ text: String, size: CGFloat, minimum: CGFloat, weight: NSFont.Weight, width: CGFloat, lines: Int) -> NSFont {
    var size = size
    while size > minimum {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let height = NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                          options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        if height <= font.boundingRectForFont.height * CGFloat(lines) * 1.0 { return font }
        size -= 4
    }
    return NSFont.systemFont(ofSize: minimum, weight: weight)
}

/// A title that needs two lines is split near the middle, so no single word is left alone on line two.
func balanced(_ text: String, font: NSFont, width: CGFloat) -> String {
    let oneLine = NSAttributedString(string: text, attributes: [.font: font]).size().width
    let words = text.split(separator: " ")
    guard oneLine > width, words.count > 1 else { return text }
    var best = text, bestGap = CGFloat.greatestFiniteMagnitude
    for cut in 1..<words.count {
        let first = words[..<cut].joined(separator: " "), second = words[cut...].joined(separator: " ")
        let a = NSAttributedString(string: first, attributes: [.font: font]).size().width
        let b = NSAttributedString(string: second, attributes: [.font: font]).size().width
        guard a <= width, b <= width else { continue }
        if abs(a - b) < bestGap { bestGap = abs(a - b); best = first + "\n" + second }
    }
    return best
}

/// The phone's real status bar shows the time the shot was taken; a clean 9:41 bar replaces it.
func cleanStatusBar(_ screen: NSImage, pixelsHigh: Int) -> NSImage {
    let rep = NSBitmapImageRep(data: screen.tiffRepresentation!)!
    let w = rep.pixelsWide, h = rep.pixelsHigh
    let scale = CGFloat(w) / 390
    let barHeight = 47 * scale
    let background = rep.colorAt(x: 8, y: Int(barHeight) + 4) ?? .white
    let result = NSImage(size: NSSize(width: w, height: h))
    result.lockFocusFlipped(true)
    screen.draw(in: CGRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
    background.setFill()
    CGRect(x: 0, y: 0, width: CGFloat(w), height: barHeight).fill()
    let dark = (background.usingColorSpace(.sRGB)?.brightnessComponent ?? 1) < 0.5
    let ink = dark ? NSColor.white : NSColor.black
    let time = NSAttributedString(string: "9:41", attributes: [.font: NSFont.systemFont(ofSize: 17 * scale, weight: .semibold),
                                                                .foregroundColor: ink])
    time.draw(at: CGPoint(x: 52 * scale, y: 14 * scale))
    var x = CGFloat(w) - 32 * scale
    for (name, pointWidth) in [("battery.100percent", 27.0), ("wifi", 18.0), ("cellularbars", 19.0)] {
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 15 * scale, weight: .semibold)) else { continue }
        let tinted = NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect)
            ink.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        let size = symbol.size
        x -= max(size.width, CGFloat(pointWidth) * scale * 0.9)
        tinted.draw(in: CGRect(x: x, y: 26 * scale - size.height / 2, width: size.width, height: size.height))
        x -= 6 * scale
    }
    result.unlockFocus()
    return result
}

func frame(screen: NSImage, caption: Caption, rightToLeft: Bool) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    let flipped = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    context.cgContext.translateBy(x: 0, y: CGFloat(height))
    context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = flipped

    let canvas = CGRect(x: 0, y: 0, width: width, height: height)
    NSGradient(starting: accentTop, ending: accentBottom)!.draw(in: canvas, angle: 90)

    // Caption.
    let textWidth = CGFloat(width) - 150
    let titleFont = fittingFont(caption.title, size: 112, minimum: 76, weight: .heavy, width: textWidth, lines: 2)
    let title = balanced(caption.title, font: titleFont, width: textWidth)
    var y: CGFloat = 150
    y += draw(title, font: titleFont, color: .white, in: CGRect(x: 75, y: y, width: textWidth, height: 400),
              rightToLeft: rightToLeft)
    y += 26
    let subFont = fittingFont(caption.sub, size: 54, minimum: 40, weight: .medium, width: textWidth, lines: 2)
    _ = draw(caption.sub, font: subFont, color: NSColor.white.withAlphaComponent(0.88),
             in: CGRect(x: 75, y: y, width: textWidth, height: 200), rightToLeft: rightToLeft)

    // Phone: the screen in a dark bezel, running off the bottom edge.
    let screenWidth: CGFloat = 1010
    let screenHeight = screenWidth * screen.size.height / screen.size.width
    let bezel: CGFloat = 26
    let top: CGFloat = 690
    let screenRect = CGRect(x: (CGFloat(width) - screenWidth) / 2, y: top, width: screenWidth, height: screenHeight)
    let bodyRect = screenRect.insetBy(dx: -bezel, dy: -bezel)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 60
    shadow.shadowOffset = NSSize(width: 0, height: -20)
    shadow.set()
    NSColor(white: 0.08, alpha: 1).setFill()
    NSBezierPath(roundedRect: bodyRect, xRadius: 150, yRadius: 150).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: screenRect, xRadius: 124, yRadius: 124).addClip()
    screen.draw(in: screenRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

var written = 0
for (locale, list) in captions.sorted(by: { $0.key < $1.key }) where only?.contains(locale) ?? true {
    let folder = out.appending(path: locale)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // A UI language not shot yet falls back to the English screens.
    var source = raw.appending(path: uiLanguage(locale))
    if !FileManager.default.fileExists(atPath: source.path) { source = raw.appending(path: "en") }
    for (index, name) in screens.enumerated() where index < list.count {
        let file = source.appending(path: "\(name).png")
        guard let image = NSImage(contentsOf: file) else { continue }
        let rep = frame(screen: cleanStatusBar(image, pixelsHigh: Int(image.size.height)), caption: list[index],
                        rightToLeft: rtl.contains(locale))
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: "\(name).png"))
        written += 1
    }
}
print("framed \(written) screenshots")
