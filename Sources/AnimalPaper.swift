import AppKit

// A stamped metal carriage with a rolled lip, a grained inset, a brass nameplate
// and a replaceable carved portrait. The cartridge never scales the live text.
enum AnimalPaper {
    static let names=["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"]
    private static let black=NSColor(hex:0x1D1D1C)
    private static let brass=NSColor(hex:0xC4A066)
    private static let glint=NSColor(hex:0xF4DEB4)
    static func enamel(_ paper:Paper)->NSColor {
        let hex:UInt32
        switch paper {
        case .cream: hex=0x806137
        case .coral: hex=0x8F443D
        case .sage: hex=0x395E51
        case .blue: hex=0x35586B
        case .lilac: hex=0x64516C
        case .ivory: hex=0x60624C
        case .warmWhite: hex=0x71685B
        case .apricot: hex=0x975331
        case .grayBlue: hex=0x465362
        case .kraft: hex=0x654538
        }
        return NSColor(hex:hex)
    }
    struct Chassis {
        let outer,shell,tray:CGRect
        init(_ r:CGRect) {
            outer=CGRect(x:r.minX,y:r.minY+19,width:r.width,height:r.height-17)
            shell=CGRect(x:outer.minX+1.6,y:outer.minY,width:r.width-3.2,height:outer.height-11.5)
            tray=CGRect(x:r.minX+7.5,y:r.minY+52,width:r.width-15,height:r.height-66)
        }
        var writingSurface:NSBezierPath { Surface.round(tray,6.5) }
        var driver:CGRect { CGRect(x:shell.midX-37,y:0.8,width:74,height:57.6) }
        var catSeat:CGRect {
            let width=min(62,max(44,shell.midX-59))
            return CGRect(x:shell.midX-19-width,y:0.4,width:width,height:47)
        }
    }

    static func housing(_ paper:Paper,_ mood:DeskMood)->NSColor {
        let coat=enamel(paper)
        switch mood.phase {
        case .regular:return coat
        case .finished:return coat.mix(NSColor(hex:0x424743),0.6)
        case .soon:return coat.mix(NSColor(hex:0xAA611C),0.58)
        case .urgent:return coat.mix(NSColor(hex:0xAF3826),0.80)
        case .late:return coat.mix(NSColor(hex:0x7C2119),0.88)
        }
    }

    private static func stroke(_ a:CGPoint,_ b:CGPoint,_ c:NSColor,_ w:CGFloat=0.7) {
        let p=NSBezierPath();p.move(to:a);p.line(to:b);Surface.line(p,c,w)
    }
    private static func screw(x:CGFloat,y:CGFloat,flip:CGFloat) {
        let r=CGRect(x:x-3.2,y:y-3.2,width:6.4,height:6.4)
        Surface.fill(NSBezierPath(ovalIn:r.offsetBy(dx:0,dy:0.75)),.white.opacity(0.37))
        Surface.fill(NSBezierPath(ovalIn:r),black)
        Surface.linear(NSBezierPath(ovalIn:r.insetBy(dx:0.6,dy:0.6)),[glint,brass,brass.mix(black,0.53)])
        stroke(CGPoint(x:x-1.6,y:y+flip),CGPoint(x:x+1.6,y:y-flip),black.opacity(0.88),0.95)
    }
    private static func lens(x:CGFloat,y:CGFloat,color:NSColor,on:Bool) {
        let bezel=CGRect(x:x-4.3,y:y-4.3,width:8.6,height:8.6)
        Surface.linear(NSBezierPath(ovalIn:bezel),[black,brass.mix(black,0.4),glint])
        let glass=NSBezierPath(ovalIn:bezel.insetBy(dx:1,dy:1))
        Surface.shade(glass,[color.mix(.white,0.6),color,color.mix(black,0.73)],
                      center:CGPoint(x:x-0.9,y:y-1.1),radius:4.2)
        Surface.line(glass,black.opacity(0.83),0.65)
        if on {Surface.pool(bezel.insetBy(dx:-4,dy:-4),color.opacity(0.40))}
        Surface.fill(NSBezierPath(ovalIn:CGRect(x:x-1.9,y:y-2.0,width:1.9,height:1.25)),.white.opacity(0.88))
    }
    private static func stamp(_ text:String,in r:CGRect,font:NSFont,tone:NSColor) {
        let label=text as NSString
        let metrics=label.size(withAttributes:[.font:font])
        let point=CGPoint(x:(r.midX-metrics.width*0.5).rounded(),y:(r.midY-metrics.height*0.5).rounded())
        label.draw(at:CGPoint(x:point.x,y:point.y+0.75),withAttributes:[.font:font,.foregroundColor:NSColor.white.opacity(0.26)])
        label.draw(at:point,withAttributes:[.font:font,.foregroundColor:tone])
    }
    private static func nameplate(_ kind:Int,at center:CGPoint) {
        let r=CGRect(x:center.x-19,y:center.y-7.6,width:38,height:15.2)
        let plate=Surface.round(r,2.3)
        Surface.cast(plate,color:.black.opacity(0.63),blur:1.1,dx:0.4,dy:1.1,fill:brass)
        Surface.linear(plate,[glint,brass,glint.mix(brass,0.53),brass.mix(black,0.17)],
                       from:CGPoint(x:r.minX,y:r.minY),to:CGPoint(x:r.maxX,y:r.maxY))
        Surface.line(plate,black.opacity(0.9),0.6)
        Surface.line(Surface.round(r.insetBy(dx:1.3,dy:1.3),1.4),black.opacity(0.32),0.55)
        stamp(DeskMood.voices[kind].badge,in:r,font:.systemFont(ofSize:10.6,weight:.semibold),tone:NSColor(hex:0x392D1C))
    }
    static func light(_ mood:DeskMood,lit:Bool)->NSColor {
        if mood.phase == .finished {return NSColor(hex:0x8EA795)}
        let ramp:[UInt32]=[0x66B799,0xFFE158,0xFF882D,0xFC3026]
        let index=min(2,Int(mood.signal))
        let tint=NSColor(hex:ramp[index]).mix(NSColor(hex:ramp[index+1]),CGFloat(mood.signal-Double(index)))
        if lit && mood.signal==0 {return NSColor(hex:0xFFAE44)}
        return lit ? tint.mix(.white,0.20):tint
    }
    private static func gauge(_ mood:DeskMood,in s:CGRect,lit:Bool) {
        let x=s.maxX-15,y=s.minY+16
        let tone=light(mood,lit:lit)
        lens(x:x,y:y,color:tone,on:lit || mood.signal>0)
        if let minutes=mood.minutes,mood.readout != nil {
            let digits=CGRect(x:x-51,y:y-7.6,width:42,height:15.2)
            let window=Surface.round(digits,2.5)
            Surface.linear(window,[black,NSColor(hex:0x332E25)])
            Surface.line(window,brass.opacity(0.7),0.6)
            let value=mood.phase == .late ? "逾期" :
                String(format:"%02d:%02d",minutes/60,minutes%60)
            let face=NSFont.monospacedDigitSystemFont(ofSize:10.8,weight:.semibold)
            stamp(value,in:digits,font:face,tone:mood.phase == .soon ? NSColor(hex:0xFFD387):NSColor(hex:0xFF9678))
        } else {
            for i in 0..<5 {
                let u=x-17-CGFloat(i)*5
                stroke(CGPoint(x:u,y:y-3),CGPoint(x:u,y:y+4.8),.white.opacity(0.19),2.2)
                stroke(CGPoint(x:u,y:y-4),CGPoint(x:u,y:y+3.8),black.opacity(0.83),2.2)
            }
        }
    }

    // Fixed, directional machining marks. Cache the tile separately from the
    // paper stock so a wide window or an afternoon of animation has the same grain.
    private static let brushed:NSImage = {
        var random=PaperRandom(state:593)
        let image=NSImage(size:CGSize(width:256,height:64))
        image.lockFocus()
        for _ in 0..<1650 {
            let x=random.next()*256,y=random.next()*64
            let length=2+random.next()*26
            let pigment=random.next()<0.5 ? black:glint
            let color=pigment.opacity(0.03+random.next()*0.105)
            stroke(CGPoint(x:x,y:y),CGPoint(x:x+length,y:y),color,0.5)
            if x+length>256 {
                stroke(CGPoint(x:x-256,y:y),CGPoint(x:x+length-256,y:y),color,0.5)
            }
        }
        image.unlockFocus()
        return image
    }()
    static func draw(_ chassis:Chassis,paper:Paper,kind:Int,mood:DeskMood,lifted:Bool,active:Bool,cat:Bool,impact:Bool=false) {
        let r=chassis.outer,s=chassis.shell,color=housing(paper,mood)
        let rubber=NSColor(hex:0x303130)
        let bumper=Surface.round(r,13)
        Surface.cast(bumper,color:.black.opacity(lifted ? 0.42:0.3),blur:lifted ? 5:3.0,dx:1,dy:2.4,fill:black)
        Surface.linear(bumper,[rubber.mix(.white,0.34),black,rubber,black],
                       from:CGPoint(x:0,y:r.maxY-14),to:CGPoint(x:0,y:r.maxY))
        Surface.line(bumper,black,0.86)
        Surface.line(Surface.round(r.insetBy(dx:1,dy:1),12),.white.opacity(0.14),0.68)
        for side:CGFloat in [-1,1] {
            for i in 0..<5 {
                let x=r.midX+side*(r.width/2-12-CGFloat(i)*3.4)
                stroke(CGPoint(x:x,y:r.maxY-9),CGPoint(x:x,y:r.maxY-3),.black.opacity(0.63),1.1)
                stroke(CGPoint(x:x+1,y:r.maxY-9),CGPoint(x:x+1,y:r.maxY-3),.white.opacity(0.2),0.5)
            }
        }
        // Rolled nickel lip. A continuous strip of warm light along the machined edge.
        let band=Surface.round(s.offsetBy(dx:0,dy:1.6),12)
        Surface.linear(band,[black,glint,brass,brass.mix(black,0.28),glint,black],
                       from:CGPoint(x:s.minX,y:s.minY),to:CGPoint(x:s.maxX,y:s.minY))
        Surface.line(band,black.opacity(0.82),0.7)
        let cover=Surface.round(s,11)
        Surface.linear(cover,[color.mix(.white,0.44),color,color,color.mix(black,0.42)],
                       from:CGPoint(x:0,y:s.minY),to:CGPoint(x:0,y:s.minY+37))
        Surface.clip(cover) {
            // Continuous fixed tooth across the rail, with a raking highlight from the left.
            for x in stride(from:s.minX,to:s.maxX,by:256) {
                for y in stride(from:s.minY,to:s.maxY,by:64) {
                    brushed.draw(in:CGRect(x:x,y:y,width:256,height:64),from:.zero,operation:.sourceAtop,
                                 fraction:0.82,respectFlipped:true,hints:nil)
                }
            }
            Surface.pool(CGRect(x:s.minX-32,y:s.minY-4,width:s.width*0.73,height:12),.white.opacity(0.39))
            Surface.line(Surface.round(s.insetBy(dx:1.2,dy:1.2),10),black.opacity(0.38),1.9)
            Surface.line(Surface.round(s.insetBy(dx:2.4,dy:2.4),9),glint.opacity(0.30),0.7)
        }
        Surface.line(cover,black.opacity(0.86),0.86)
        let lip=Surface.round(chassis.tray.insetBy(dx:-1.9,dy:-1.9),7.6)
        Surface.linear(lip,[black,color.mix(.black,0.27),color.mix(glint,0.36)])
        Surface.line(lip,glint.opacity(0.52),0.56)
        Surface.fill(chassis.writingSurface,paper.color)
        if !active {
            screw(x:s.minX+12,y:s.minY+16,flip:1.2)
            if !cat {nameplate(kind,at:CGPoint(x:min(s.midX-54,s.minX+43),y:s.minY+16))}
            gauge(mood,in:s,lit:lifted || impact)
        } else if mood.signal>0 || impact || lifted {
            // Leave the menu and list buttons unobstructed while editing.
            lens(x:s.maxX-15,y:s.minY+6.4,color:light(mood,lit:impact || lifted),on:true)
        }
    }

    static func finish(_ chassis:Chassis,kind:Int,mood:DeskMood,play:CGFloat) {
        let tray=chassis.tray
        let insert=chassis.writingSurface
        Surface.clip(insert) {
            Surface.linear(NSBezierPath(rect:CGRect(x:tray.minX,y:tray.minY,width:tray.width,height:7)),
                           [Surface.umber.opacity(0.22),Surface.umber.opacity(0.05),Surface.umber.opacity(0)])
        }
        Surface.line(insert,black.opacity(0.50),0.65)
        guard let cg=NSGraphicsContext.current?.cgContext else{return}
        let base=chassis.driver
        Surface.pool(CGRect(x:base.midX-41,y:41,width:85,height:19),.black.opacity(0.46))
        cg.saveGState();defer{cg.restoreGState()}
        let reacts=mood.face == .heckled
        cg.translateBy(x:base.midX+(reacts ? 3:0),y:base.maxY)
        cg.rotate(by:reacts ? 0.105:-play*0.086)
        cg.translateBy(x:-base.midX,y:-base.maxY)
        let shadow=NSShadow();shadow.shadowColor=black.opacity(0.58)
        shadow.shadowOffset=CGSize(width:1.3,height:2);shadow.shadowBlurRadius=2.6;shadow.set()
        CompanionArt.draw(mood.face.resource(kind),in:base,flipped:true)
    }
}
