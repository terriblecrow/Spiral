import AppKit
let path="Spiral.iconset"
try? FileManager.default.createDirectory(atPath:path,withIntermediateDirectories:true)
for s in [16,32,128,256,512] {
 for mul in 1...2 {
    let n=s*mul
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let gc=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current=gc
    let c=gc.cgContext
    c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
    let bg=NSBezierPath(roundedRect:NSRect(x:72,y:72,width:880,height:880),xRadius:202,yRadius:202)
    NSGradient(starting:NSColor(calibratedWhite:1,alpha:1),ending:NSColor(calibratedWhite:0.86,alpha:1))!.draw(in:bg,angle:-90)
    c.setLineCap(.round)
    c.translateBy(x:0,y:1024)
    c.scaleBy(x:1,y:-1)
    c.setStrokeColor(red:0.89,green:0.035,blue:0.045,alpha:1)
    c.setLineWidth(47)
    c.addPath(swirl(CGRect(x:182,y:220,width:660,height:584)))
    c.strokePath()
    NSGraphicsContext.current=nil
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(path)/icon_\(s)x\(s)\(mul==2 ? "@2x":"").png"))
 }
}
func block(_ name:String,_ payload:Data)->Data {
    var n=UInt32(payload.count+8).bigEndian
    return Data(name.utf8)+Data(bytes:&n,count:4)+payload
}
var all=Data()
for (key,name) in [("icp4","16x16"),("icp5","32x32"),("icp6","32x32@2x"),("ic07","128x128"),("ic08","256x256"),("ic09","512x512"),("ic10","512x512@2x")] {
    all+=block(key,try Data(contentsOf:URL(fileURLWithPath:"Spiral.iconset/icon_\(name).png")))
}
try block("icns",all).write(to:URL(fileURLWithPath:"Spiral.icns"))
