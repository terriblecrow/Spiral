import CoreGraphics
func swirl(_ rect:CGRect)->CGPath {
    let p=CGMutablePath()
    p.move(to:CGPoint(x:856,y:256))
    func curve(_ a:Int,_ b:Int,_ c:Int,_ d:Int,_ e:Int,_ f:Int){
        p.addCurve(to:CGPoint(x:e,y:f),control1:CGPoint(x:a,y:b),control2:CGPoint(x:c,y:d))
    }
    curve(826,109,752,57,613,54)
    curve(521,51,396,144,398,262)
    curve(399,388,468,456,596,458)
    curve(676,460,780,406,769,295)
    curve(760,187,708,136,611,135)
    curve(546,135,479,196,480,263)
    curve(481,334,512,378,582,380)
    curve(620,381,684,359,686,317)
    curve(692,252,674,217,606,212)
    curve(570,209,540,247,557,283)
    curve(566,304,583,308,615,305)
    var t=CGAffineTransform(translationX:rect.minX,y:rect.minY).scaledBy(x:rect.width/495,y:rect.height/438).translatedBy(x:-379,y:-38)
    return p.copy(using:&t)!
}
