import AppKit
import SwiftUI

struct PrintLabel:Identifiable {
    let id:String
    let name:String
    let image:NSImage
    let fit:Bool
    let zoom:Double
    let hole:Double

    // The same renderer is used for single labels, paired labels and the PDF.
    func draw(in frame:NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current?.imageInterpolation = .high
        NSBezierPath(rect:frame).addClip()
        if hole>0 {
            let margin=(frame.width-DiscPage.mm(hole))/2
            let mask=NSBezierPath(ovalIn:frame)
            mask.append(NSBezierPath(ovalIn:frame.insetBy(dx:margin,dy:margin)))
            mask.windingRule = .evenOdd
            mask.addClip()
        }
        let size=image.size
        let scale=frame.width*zoom/(fit ? max(size.width,size.height) : min(size.width,size.height))
        image.draw(in:NSRect(x:frame.midX-size.width*scale/2,y:frame.midY-size.height*scale/2,
                             width:size.width*scale,height:size.height*scale))
    }
}

final class DiscPage:NSView {
    static func mm(_ value:CGFloat)->CGFloat {value*72/25.4}
    static let paper=NSSize(width:mm(210),height:mm(297))
    static func discRect(_ index:Int)->NSRect {
        // AppKit's paper origin is the bottom left. The first label goes on top.
        NSRect(x:mm(45),y:mm(index==0 ? 155.5 : 21.5),width:mm(120),height:mm(120))
    }
    let labels:[PrintLabel]
    init(_ labels:[PrintLabel]){
        precondition(labels.count==2)
        self.labels=labels
        super.init(frame:NSRect(origin:.zero,size:Self.paper))
    }
    required init?(coder:NSCoder){fatalError()}
    static func configure(_ info:NSPrintInfo) {
        info.paperSize=paper
        info.orientation = .portrait
        info.leftMargin=0;info.rightMargin=0;info.topMargin=0;info.bottomMargin=0
        info.scalingFactor=1
        info.isHorizontallyCentered=true;info.isVerticallyCentered=true
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
    }
    override func draw(_ dirtyRect:NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        NSColor.white.setFill()
        bounds.fill()
        for (i,label) in labels.enumerated() {
            let frame=Self.discRect(i)
            label.draw(in:frame)
            guides(frame,label.hole)
        }
        Self.calibration(at:148.5)
    }
    static func calibration(at height:CGFloat) {
        NSColor(white:0.35,alpha:1).setStroke()
        let x=Self.mm(80),y=Self.mm(height)
        let rule=NSBezierPath()
        rule.move(to:NSPoint(x:x,y:y));rule.relativeLine(to:NSPoint(x:Self.mm(50),y:0))
        for end in [x,x+Self.mm(50)] {
            rule.move(to:NSPoint(x:end,y:y-Self.mm(1)))
            rule.relativeLine(to:NSPoint(x:0,y:Self.mm(2)))
        }
        rule.lineWidth=0.45;rule.stroke()
        let caption="50 mm" as NSString
        let attr:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:8),.foregroundColor:NSColor(white:0.28,alpha:1)]
        caption.draw(at:NSPoint(x:x+Self.mm(52),y:y-caption.size(withAttributes:attr).height/2),withAttributes:attr)
    }
    private func guides(_ frame:NSRect,_ hole:Double) {
        NSColor(white:0.35,alpha:1).setStroke()
        let mid=NSPoint(x:frame.midX,y:frame.midY)
        let inset=(frame.width-Self.mm(hole))/2
        let circles=NSBezierPath(ovalIn:frame)
        circles.append(NSBezierPath(ovalIn:frame.insetBy(dx:inset,dy:inset)))
        circles.lineWidth=0.35
        circles.setLineDash([2,1.6],count:2,phase:0)
        circles.stroke()
        let marks=NSBezierPath()
        for sign:CGFloat in [-1,1] {
            // Horizontal and vertical axis marks outside the printed area.
            let a=sign*Self.mm(61),b=sign*Self.mm(4)
            marks.move(to:NSPoint(x:mid.x+a,y:mid.y))
            marks.relativeLine(to:NSPoint(x:b,y:0))
            marks.move(to:NSPoint(x:mid.x,y:mid.y+a))
            marks.relativeLine(to:NSPoint(x:0,y:b))
        }
        let r=Self.mm(2.5)
        marks.move(to:NSPoint(x:mid.x-r,y:mid.y));marks.relativeLine(to:NSPoint(x:2*r,y:0))
        marks.move(to:NSPoint(x:mid.x,y:mid.y-r));marks.relativeLine(to:NSPoint(x:0,y:2*r))
        marks.lineWidth=0.45;marks.stroke()
    }
}

struct PageProof:NSViewRepresentable {
    let page:NSView?
    init(labels:[PrintLabel]) {page=labels.count==2 ? DiscPage(labels):nil}
    init(page:NSView) {self.page=page}
    func makeNSView(context:Context)->NSImageView {
        let result=NSImageView()
        result.imageScaling = .scaleProportionallyUpOrDown
        return result
    }
    func updateNSView(_ view:NSImageView,context:Context) {
        guard let page=page else {view.image=nil;return}
        let size=DiscPage.paper
        view.image=NSImage(size:size,flipped:false) {rect in
            let transform=NSAffineTransform()
            transform.scaleX(by:rect.width/size.width,yBy:rect.height/size.height)
            transform.concat()
            page.draw(page.bounds)
            return true
        }
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSImageView,context:Context)->CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}
