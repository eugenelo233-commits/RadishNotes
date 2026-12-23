// swift Tools/Icon.swift <color.png> <menu-template.png>
import AppKit
func tint(_ value:Int)->NSColor {NSColor(srgbRed:CGFloat(value>>16&255)/255,green:CGFloat(value>>8&255)/255,blue:CGFloat(value&255)/255,alpha:1)}
func pt(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:y)}
func icon(template:Bool)->NSImage {
    NSImage(size:CGSize(width:1024,height:1024),flipped:false){_ in
        let base=NSBezierPath(roundedRect:CGRect(x:64,y:64,width:896,height:896),xRadius:202,yRadius:202)
        if !template {
            NSGradient(starting:tint(0xFFF5D9),ending:tint(0xEDDEB6))!.draw(in:base,angle:-74)
        }
        func leaf(_ angle:CGFloat,_ scale:CGFloat,_ start:Int,_ end:Int) {
            NSGraphicsContext.saveGraphicsState();defer{NSGraphicsContext.restoreGraphicsState()}
            let tr=NSAffineTransform();tr.translateX(by:506,yBy:505);tr.rotate(byDegrees:angle);tr.scale(by:scale);tr.concat()
            let p=NSBezierPath();p.move(to:pt(-8,1))
            p.curve(to:pt(-86,218),controlPoint1:pt(-40,25),controlPoint2:pt(-100,164))
            p.curve(to:pt(-60,310),controlPoint1:pt(-85,255),controlPoint2:pt(-70,299))
            p.curve(to:pt(56,325),controlPoint1:pt(-24,316),controlPoint2:pt(31,320))
            p.line(to:pt(89,284));p.curve(to:pt(16,13),controlPoint1:pt(105,166),controlPoint2:pt(55,55));p.close()
            if template {NSColor.black.setFill();p.fill();return}
            NSGradient(starting:tint(start),ending:tint(end))!.draw(in:p,angle:-110)
            let fold=NSBezierPath();fold.move(to:pt(56,325));fold.line(to:pt(89,284));fold.line(to:pt(48,280));fold.close();tint(end).blended(withFraction:0.50,of:tint(0xFFFFFF))!.setFill();fold.fill()
            let seam=NSBezierPath();seam.move(to:pt(1,28));seam.curve(to:pt(14,246),controlPoint1:pt(-10,103),controlPoint2:pt(11,166));seam.lineCapStyle = .round;seam.lineWidth=7;NSColor.white.withAlphaComponent(0.34).setStroke();seam.stroke()
        }
        leaf(55,0.91,0xADC987,0x60895B);leaf(-48,0.98,0x8FBC83,0x497B64);leaf(8,1.06,0xB7D787,0x699654)
        let bulb=NSBezierPath();bulb.move(to:pt(509,514))
        bulb.curve(to:pt(670,431),controlPoint1:pt(602,539),controlPoint2:pt(668,511))
        bulb.curve(to:pt(547,236),controlPoint1:pt(682,348),controlPoint2:pt(617,277))
        bulb.curve(to:pt(465,190),controlPoint1:pt(508,214),controlPoint2:pt(485,207))
        bulb.curve(to:pt(455,246),controlPoint1:pt(459,207),controlPoint2:pt(474,224))
        bulb.curve(to:pt(348,404),controlPoint1:pt(391,289),controlPoint2:pt(342,342))
        bulb.curve(to:pt(509,514),controlPoint1:pt(343,481),controlPoint2:pt(406,542));bulb.close()
        if template {NSColor.black.setFill();bulb.fill();return true}
        NSGradient(starting:tint(0xF4AC87),ending:tint(0xD86A52))!.draw(in:bulb,angle:-56)
        for x in [437,556] {tint(0x4A4239).setFill();NSBezierPath(ovalIn:CGRect(x:x,y:398,width:18,height:25)).fill()}
        let smile=NSBezierPath();smile.move(to:pt(483,391));smile.curve(to:pt(516,392),controlPoint1:pt(494,379),controlPoint2:pt(505,379));smile.lineWidth=7;smile.lineCapStyle = .round;tint(0x755044).setStroke();smile.stroke()
        for x in [404,573] {tint(0xFFC0A3).setFill();NSBezierPath(ovalIn:CGRect(x:x,y:377,width:40,height:16)).fill()}
        return true
    }
}
for (i,path) in CommandLine.arguments.dropFirst().enumerated(){
    let img=icon(template:i==1)
    let bitmap=NSBitmapImageRep(data:img.tiffRepresentation!)!
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
