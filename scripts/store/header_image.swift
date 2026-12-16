// App Store product page header ("헤더 및 검색 결과"): icon, name and the first caption on the left,
// three app screens on the right. Sizes 5244×2950 and 3840×1646.
// Run: swift scripts/store/header_image.swift <raw dir> <captions.json> <listing.json> <icon.png> <out dir> [locale,locale]
// SEARCH=1 makes the search result asset instead (5244×2950, 3840×2560, 1920×1280; bigger text, seen small).
import AppKit

let args = CommandLine.arguments
let raw = URL(fileURLWithPath: args[1])
struct Caption: Decodable { let title: String; let sub: String }
let captions = try JSONDecoder().decode([String: [Caption]].self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
let listing = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[3]))) as! [String: Any]
let names = (listing["locales"] as! [String: [String: String]]).mapValues { $0["name"] ?? "Zero Translator" }
let icon = NSImage(contentsOf: URL(fileURLWithPath: args[4]))!
let out = URL(fileURLWithPath: args[5])
let only = args.count > 6 ? Set(args[6].split(separator: ",").map(String.init)) : nil
let isSearch = ProcessInfo.processInfo.environment["SEARCH"] != nil
/// Search results show the asset small, so its words are larger.
let textScale: CGFloat = isSearch ? 1.3 : 1

let uiLanguages = ["ko", "en", "ja", "zh-Hans", "zh-Hant", "pt-BR", "es", "de", "fr", "vi", "th", "id"]
func uiLanguage(_ locale: String) -> String {
    if uiLanguages.contains(locale) { return locale }
    switch locale {
    case "es-MX": return "es"
    case "pt-PT": return "pt-BR"
    default: return "en"
    }
}
let rtl: Set<String> = ["ar", "he"]

func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, width: CGFloat, rightToLeft: Bool) -> NSAttributedString {
    let style = NSMutableParagraphStyle()
    style.alignment = rightToLeft ? .right : .left
    style.baseWritingDirection = rightToLeft ? .rightToLeft : .leftToRight
    style.lineHeightMultiple = 1.05
    // Korean breaks between words, not inside them.
    style.lineBreakStrategy = [.hangulWordPriority, .pushOut]
    return NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                           .foregroundColor: color, .paragraphStyle: style])
}

func height(_ string: NSAttributedString, width: CGFloat) -> CGFloat {
    ceil(string.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                             options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
}

func render(locale: String, width: Int, height canvasHeight: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: canvasHeight, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.cgContext.translateBy(x: 0, y: CGFloat(canvasHeight))
    context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)

    let W = CGFloat(width), H = CGFloat(canvasHeight)
    NSGradient(starting: NSColor(srgbRed: 0.40, green: 0.38, blue: 0.92, alpha: 1),
               ending: NSColor(srgbRed: 0.22, green: 0.20, blue: 0.62, alpha: 1))!
        .draw(in: CGRect(x: 0, y: 0, width: W, height: H), angle: -25)

    // Phones on the right (left for right-to-left languages), tilted slightly apart.
    let rightToLeft = rtl.contains(locale)
    var folder = raw.appending(path: uiLanguage(locale))
    if !FileManager.default.fileExists(atPath: folder.path) { folder = raw.appending(path: "en") }
    let screens = ["1_home", "2_recording"].compactMap { NSImage(contentsOf: folder.appending(path: "\($0).png")) }
    let phoneHeight = H * 0.84
    let phoneWidth = phoneHeight * 1170 / 2532
    let gap = phoneWidth * 0.08
    let groupWidth = phoneWidth * CGFloat(screens.count) + gap * CGFloat(screens.count - 1)
    let groupX = rightToLeft ? W * 0.05 : W - groupWidth - W * 0.05
    for (index, screen) in screens.enumerated() {
        let lift: CGFloat = index == 0 ? -H * 0.03 : H * 0.04
        let rect = CGRect(x: groupX + CGFloat(index) * (phoneWidth + gap), y: (H - phoneHeight) / 2 + lift,
                          width: phoneWidth, height: phoneHeight)
        let radius = phoneWidth * 0.13
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = phoneWidth * 0.06
        shadow.shadowOffset = NSSize(width: 0, height: -phoneWidth * 0.02)
        shadow.set()
        NSColor(white: 0.08, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect.insetBy(dx: -phoneWidth * 0.025, dy: -phoneWidth * 0.025),
                     xRadius: radius * 1.15, yRadius: radius * 1.15).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
        // Skip the real status bar (time of the shot) by drawing from just below it.
        let barFraction: CGFloat = 141 / 2532
        let source = NSRect(x: 0, y: 0, width: screen.size.width, height: screen.size.height * (1 - barFraction))
        NSColor(white: 0.97, alpha: 1).setFill()
        rect.fill()
        screen.draw(in: CGRect(x: rect.minX, y: rect.minY + rect.height * barFraction, width: rect.width,
                               height: rect.height * (1 - barFraction)),
                    from: source, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
    }

    // Icon, name and the headline on the other side.
    let textWidth = W - groupWidth - W * 0.15
    let textX = rightToLeft ? W - W * 0.06 - textWidth : W * 0.06
    let iconSize = H * 0.16
    let caption = captions[locale]?.first ?? captions["en"]![0]
    let name = text(names[locale] ?? "Zero Translator", size: H * 0.045 * textScale, weight: .semibold,
                    color: NSColor.white.withAlphaComponent(0.9), width: textWidth, rightToLeft: rightToLeft)
    var title = text(caption.title, size: H * 0.095 * textScale, weight: .heavy, color: .white, width: textWidth, rightToLeft: rightToLeft)
    var size = H * 0.095 * textScale
    while height(title, width: textWidth) > H * 0.095 * textScale * 1.25 * 3, size > H * 0.06 {
        size -= H * 0.004
        title = text(caption.title, size: size, weight: .heavy, color: .white, width: textWidth, rightToLeft: rightToLeft)
    }
    let sub = text(caption.sub, size: H * 0.042 * textScale, weight: .medium, color: NSColor.white.withAlphaComponent(0.85),
                   width: textWidth, rightToLeft: rightToLeft)
    let block = iconSize + H * 0.04 + height(name, width: textWidth) + H * 0.03 + height(title, width: textWidth)
        + H * 0.03 + height(sub, width: textWidth)
    var y = (H - block) / 2
    let iconX = rightToLeft ? textX + textWidth - iconSize : textX
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: CGRect(x: iconX, y: y, width: iconSize, height: iconSize),
                 xRadius: iconSize * 0.225, yRadius: iconSize * 0.225).addClip()
    icon.draw(in: CGRect(x: iconX, y: y, width: iconSize, height: iconSize))
    NSGraphicsContext.restoreGraphicsState()
    y += iconSize + H * 0.04
    for (part, spacing) in [(name, H * 0.03), (title, H * 0.03), (sub, 0)] {
        let h = height(part, width: textWidth)
        part.draw(with: CGRect(x: textX, y: y, width: textWidth, height: h), options: [.usesLineFragmentOrigin, .usesFontLeading])
        y += h + spacing
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

var count = 0
for locale in captions.keys.sorted() where only?.contains(locale) ?? true {
    let folder = out.appending(path: locale)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let sizes = isSearch ? [(5244, 2950), (3840, 2560), (1920, 1280)] : [(5244, 2950), (3840, 1646)]
    for (w, h) in sizes {
        let rep = render(locale: locale, width: w, height: h)
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: "\(isSearch ? "search" : "header")_\(w)x\(h).png"))
        count += 1
    }
}
print("headers \(count)")
