// Draws the LyricNotes app icons: "LYRIC" over "NOTES" in Atkinson Hyperlegible Bold on black,
// the same design as the StageNotes icon. Run from the repo root:
//   swift tools/icon.swift ../GitrKit/Sources/GitrKit/Fonts/AtkinsonHyperlegible-Bold.ttf LyricNotes/Assets.xcassets/AppIcon.appiconset
import AppKit
import CoreText

let args = CommandLine.arguments
let fontURL = URL(fileURLWithPath: args[1]) as CFURL
let out = URL(fileURLWithPath: args[2])
CTFontManagerRegisterFontsForURL(fontURL, .process, nil)

let size: CGFloat = 1024
let lines = ["LYRIC", "NOTES"]
let butterscotch = CGColor(srgbRed: 0xE3 / 255, green: 0xB3 / 255, blue: 0x5B / 255, alpha: 1)

func draw(_ color: CGColor, to name: String) {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    // One font size for both lines, so the wider line spans 82% of the icon.
    func line(_ s: String, _ pt: CGFloat) -> CTLine {
        let font = CTFontCreateWithName("AtkinsonHyperlegible-Bold" as CFString, pt, nil)
        return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color]))
    }
    let probe = lines.map { CTLineGetImageBounds(line($0, 100), ctx).width }.max()!
    let pt = 100 * size * 0.82 / probe
    let capH = CTFontGetCapHeight(CTFontCreateWithName("AtkinsonHyperlegible-Bold" as CFString, pt, nil))
    let gap = capH * 0.2
    let top = (size + capH * 2 + gap) / 2   // baseline of the first line, measured from the bottom
    for (i, s) in lines.enumerated() {
        let l = line(s, pt)
        ctx.textPosition = .zero   // image bounds are measured from the current text position
        let b = CTLineGetImageBounds(l, ctx)
        ctx.textPosition = CGPoint(x: (size - b.width) / 2 - b.minX, y: top - capH - CGFloat(i) * (capH + gap))
        CTLineDraw(l, ctx)
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

draw(butterscotch, to: "AppIcon.png")
draw(butterscotch, to: "AppIcon-Dark.png")
draw(CGColor(gray: 1, alpha: 1), to: "AppIcon-Tinted.png")
