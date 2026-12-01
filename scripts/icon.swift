// 绘制 Don't sleep 的应用图标：深夜蓝紫渐变底 + 睁开的眼睛 + 合上的笔记本
// 用法：swift icon.swift <输出的 1024px PNG 路径>
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(deviceRed: r/255, green: g/255, blue: b/255, alpha: a)
}

// 1. 圆角方形底板（macOS 图标标准尺寸：824px，留出阴影边距）
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor(white: 0, alpha: 0.35).cgColor)
rgb(20, 24, 60).setFill(); tilePath.fill()
ctx.restoreGState()

ctx.saveGState()
tilePath.addClip()
NSGradient(colors: [rgb(14, 18, 52), rgb(52, 40, 120), rgb(96, 64, 170)],
           atLocations: [0, 0.55, 1], colorSpace: .deviceRGB)!
    .draw(in: tile, angle: 90)
// 几颗小星星
for (x, y, r) in [(250.0, 800.0, 7.0), (330, 860, 4), (770, 830, 6), (820, 740, 4), (210, 690, 4), (700, 880, 3)] {
    rgb(255, 255, 255, 0.75).setFill()
    NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
}
// 眼睛后的柔光
NSGradient(colors: [rgb(140, 200, 255, 0.45), rgb(140, 200, 255, 0)], atLocations: [0, 1], colorSpace: .deviceRGB)!
    .draw(fromCenter: NSPoint(x: 512, y: 560), radius: 0, toCenter: NSPoint(x: 512, y: 560), radius: 330, options: [])
ctx.restoreGState()

// 2. 睁开的眼睛
let cx: CGFloat = 512, cy: CGFloat = 560, ew: CGFloat = 560, eh: CGFloat = 330
let eye = NSBezierPath()
eye.move(to: NSPoint(x: cx - ew/2, y: cy))
eye.curve(to: NSPoint(x: cx + ew/2, y: cy),
          controlPoint1: NSPoint(x: cx - ew/4, y: cy + eh*0.75), controlPoint2: NSPoint(x: cx + ew/4, y: cy + eh*0.75))
eye.curve(to: NSPoint(x: cx - ew/2, y: cy),
          controlPoint1: NSPoint(x: cx + ew/4, y: cy - eh*0.75), controlPoint2: NSPoint(x: cx - ew/4, y: cy - eh*0.75))
eye.close()
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 40, color: rgb(150, 210, 255, 0.8).cgColor)
rgb(250, 250, 255).setFill(); eye.fill()
ctx.restoreGState()

ctx.saveGState()
eye.addClip()
// 虹膜
let ir: CGFloat = 112
NSGradient(colors: [rgb(90, 220, 255), rgb(40, 120, 230)], atLocations: [0, 1], colorSpace: .deviceRGB)!
    .draw(in: NSBezierPath(ovalIn: NSRect(x: cx - ir, y: cy - ir, width: ir*2, height: ir*2)), relativeCenterPosition: .zero)
// 瞳孔
rgb(12, 16, 40).setFill()
NSBezierPath(ovalIn: NSRect(x: cx - 50, y: cy - 50, width: 100, height: 100)).fill()
// 高光
rgb(255, 255, 255, 0.95).setFill()
NSBezierPath(ovalIn: NSRect(x: cx + 18, y: cy + 22, width: 40, height: 40)).fill()
ctx.restoreGState()

// 眼睛轮廓
rgb(20, 24, 60).setStroke(); eye.lineWidth = 10; eye.stroke()

// 3. 合上的笔记本（侧面）
let lid = NSBezierPath(roundedRect: NSRect(x: 232, y: 232, width: 560, height: 30), xRadius: 15, yRadius: 15)
let base = NSBezierPath(roundedRect: NSRect(x: 212, y: 200, width: 600, height: 34), xRadius: 17, yRadius: 17)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: NSColor(white: 0, alpha: 0.4).cgColor)
NSGradient(colors: [rgb(235, 238, 248), rgb(180, 188, 210)], atLocations: [0, 1], colorSpace: .deviceRGB)!.draw(in: base, angle: -90)
ctx.restoreGState()
NSGradient(colors: [rgb(250, 251, 255), rgb(205, 212, 232)], atLocations: [0, 1], colorSpace: .deviceRGB)!.draw(in: lid, angle: -90)
// 电源指示灯（绿色 = 醒着）
rgb(80, 230, 140).setFill()
NSBezierPath(ovalIn: NSRect(x: 760, y: 208, width: 18, height: 18)).fill()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("已生成 \(out)")
