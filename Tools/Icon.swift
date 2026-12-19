import AppKit
let folder = URL(fileURLWithPath:CommandLine.arguments[1])
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for px in [16,32,128,256,512] {
 for scale in 1...2 {
    let size = px*scale
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)!
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
    let body = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:193,yRadius:193)
    ctx.saveGState()
    ctx.setShadow(offset:.init(width:0,height:-15),blur:22,color:NSColor.black.withAlphaComponent(0.36).cgColor)
    NSColor.black.setFill();body.fill()
    ctx.restoreGState()
    func color(_ hex:Int) -> NSColor { NSColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1) }
    NSGradient(colors:[color(0x030506),color(0x101115),color(0x292c33)])!.draw(in:body,angle:74)
    NSColor.white.withAlphaComponent(0.14).setStroke()
    body.lineWidth=5;body.stroke()
    ctx.setLineCap(.round)
    for (i,c) in [0xb699ff,0xff647a,0x4bffda].enumerated() {
        ctx.saveGState()
        ctx.translateBy(x:512,y:512)
        ctx.rotate(by:.pi/2)
        let r = CGFloat(294-i*82)
        ctx.setLineWidth(48)
        ctx.setStrokeColor(color(0x323338).cgColor)
        ctx.strokeEllipse(in:CGRect(x:-r,y:-r,width:2*r,height:2*r))
        ctx.setShadow(offset:.zero,blur:16,color:color(c).withAlphaComponent(0.28).cgColor)
        ctx.setStrokeColor(color(c).cgColor)
        ctx.addArc(center:.zero,radius:r,startAngle:0,endAngle:-CGFloat([0.77,0.59,0.36][i])*2 * .pi,clockwise:true)
        ctx.strokePath()
        ctx.restoreGState()
    }
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillEllipse(in:CGRect(x:466,y:466,width:92,height:92))
    NSGraphicsContext.restoreGraphicsState()
    let path = folder.appendingPathComponent("icon_\(px)x\(px)"+(scale == 1 ? "" : "@2x")+".png")
    try rep.representation(using:.png,properties:[:])!.write(to:path)
 }
}
