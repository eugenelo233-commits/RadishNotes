import AppKit

// Keep joint coordinates in the same 120 × 96 space as CatFall. The only
// raster part is a rigid head, selected by expression. Tail, body, paws and
// shadows are articulated separately and never deform the face.
enum CatCutout {
    static let claw=CGPoint(x:110,y:16)
    static func clawOffset(_ size:CGSize,left:Bool)->CGPoint {
        let scale=min(size.width/120,size.height/96)
        return CGPoint(x:(left ? -1:1)*(claw.x-60)*scale,y:(48-claw.y)*scale)
    }
    static func expression(_ pose:CatPose,frame:Int)->String {
        switch pose {
        case .fall:return "startled"
        case .rest where frame==12:return "blink"
        default:return "awake"
        }
    }
    private struct Coat {
        let fur,point,belly:NSColor
        let seal:Bool
        init(_ breed:CatBreed) {
            seal=breed == .ragdoll
            switch breed {
            case .ragdoll:fur=NSColor(hex:0xDDC7B2);point=NSColor(hex:0x573F37)
            case .ginger:fur=NSColor(hex:0xD99B5A);point=NSColor(hex:0x94522D)
            case .silver:fur=NSColor(hex:0xC3BDB8);point=NSColor(hex:0x68615D)
            }
            belly=NSColor(hex:breed == .silver ? 0xFFF9F2:0xFFF1D9)
        }
    }
    private static func plush(_ p:NSBezierPath,_ tone:NSColor) {
        let b=p.bounds
        let bright=tone.mix(.white,0.33)
        let shade=tone.mix(Surface.umber,0.39)
        Surface.shade(p,[bright,tone,shade],center:CGPoint(x:b.minX+0.3*b.width,y:b.minY+0.26*b.height),
                      radius:max(b.width,b.height)*0.78)
        Surface.line(p,Surface.umber.opacity(0.19),0.74)
    }
    private static func paw(at pt:CGPoint,fur:NSColor,pads:Bool=false) {
        let shape=NSBezierPath(ovalIn:CGRect(x:pt.x-8.2,y:pt.y-6.9,width:16.4,height:13.8))
        plush(shape,fur)
        if pads {
            let rose=NSColor(hex:0xD88779)
            Surface.fill(NSBezierPath(ovalIn:CGRect(x:pt.x-3.8,y:pt.y-0.6,width:7.6,height:5.2)),rose)
            for i:CGFloat in [-1,0,1] {
                Surface.fill(NSBezierPath(ovalIn:CGRect(x:pt.x+i*4-1.5,y:pt.y-5+abs(i),width:3,height:3)),rose)
            }
        } else {
            for i:CGFloat in [-1,1] {
                let p=NSBezierPath()
                p.move(to:CGPoint(x:pt.x+i*2.4,y:pt.y+3.5))
                p.line(to:CGPoint(x:pt.x+i*2.0,y:pt.y+6.2))
                Surface.line(p,Surface.umber.opacity(0.43),0.97)
            }
        }
    }
    private static func arm(from a:CGPoint,to b:CGPoint,fur:NSColor,bend:CGFloat) {
        let p=NSBezierPath()
        p.move(to:a)
        p.curve(to:b,controlPoint1:CGPoint(x:a.x+4,y:a.y+bend),
                controlPoint2:CGPoint(x:b.x-3,y:b.y+bend))
        let arm=NSBezierPath(cgPath:p.cgPath.copy(strokingWithWidth:13.4,lineCap:.round,lineJoin:.round,miterLimit:1))
        plush(arm,fur)
        Surface.pool(CGRect(x:b.x-8.8,y:b.y-6,width:17,height:14),Surface.umber.opacity(0.26))
    }
    private static func tail(_ coat:Coat) {
        let p=NSBezierPath()
        p.move(to:CGPoint(x:49,y:62))
        p.curve(to:CGPoint(x:26,y:37),controlPoint1:CGPoint(x:33,y:64),controlPoint2:CGPoint(x:22,y:53))
        p.curve(to:CGPoint(x:9,y:31),controlPoint1:CGPoint(x:31,y:25),controlPoint2:CGPoint(x:14,y:19))
        p.curve(to:CGPoint(x:49,y:80),controlPoint1:CGPoint(x:0,y:57),controlPoint2:CGPoint(x:15,y:86))
        p.close()
        plush(p,coat.seal ? coat.point:coat.fur)
        Surface.clip(p) {
            for offset:CGFloat in [0,10,20] {
                let stripe=NSBezierPath()
                stripe.move(to:CGPoint(x:4,y:offset+31))
                stripe.curve(to:CGPoint(x:30,y:offset+38),controlPoint1:CGPoint(x:11,y:offset+37),
                             controlPoint2:CGPoint(x:19,y:offset+39))
                Surface.line(stripe,coat.seal ? coat.belly.opacity(0.12):coat.point.opacity(0.68),4.6)
            }
            Surface.pool(CGRect(x:9,y:22,width:10,height:38),.white.opacity(0.33))
        }
    }
    private static func head(_ breed:CatBreed,pose:CatPose,frame:Int,center:CGPoint,width:CGFloat,tilt:CGFloat) {
        let name=breed.rawValue+"-"+expression(pose,frame:frame)
        guard let g=NSGraphicsContext.current?.cgContext,let image=CompanionArt.image(name),
              let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) else {return}
        let h=width*CGFloat(cg.height)/CGFloat(cg.width)
        g.saveGState()
        g.translateBy(x:center.x,y:center.y);g.rotate(by:tilt);g.scaleBy(x:1,y:-1)
        g.interpolationQuality = .high
        g.draw(cg,in:CGRect(x:-width/2,y:-h/2,width:width,height:h))
        g.restoreGState()
    }

    static func draw(_ breed:CatBreed,pose:CatPose,frame:Int,left:Bool,in rect:CGRect) {
        guard let g=NSGraphicsContext.current?.cgContext else{return}
        g.saveGState();defer{g.restoreGState()}
        let k=min(rect.width/120,rect.height/96)
        g.translateBy(x:rect.midX,y:rect.midY);g.scaleBy(x:left ? -k:k,y:-k);g.translateBy(x:-60,y:-48)
        let coat=Coat(breed)
        let wave=sin(CGFloat(frame)*CGFloat.pi/8)
        let reach=sin(CGFloat(frame)*CGFloat.pi/15)
        let scared=pose == .fall,holding=pose == .hang || pose == .climb
        let walking=pose == .walk,leaping=pose == .jump
        let step=walking || scared || holding ? wave*5.0:0
        let swipe:CGFloat=pose == .swat ? reach:0
        if !holding && !scared && !leaping {
            Surface.pool(CGRect(x:10,y:76,width:98,height:17),Surface.umber.opacity(0.42))
            Surface.pool(CGRect(x:25,y:82,width:68,height:8),Surface.ink.opacity(0.30))
        }
        g.saveGState()
        if holding || scared || leaping {
            g.translateBy(x:55,y:60)
            g.rotate(by:holding ? -0.14+wave*0.03:scared ? wave*0.12:0.08)
            g.translateBy(x:-55,y:-60)
        }
        g.saveGState()
        g.translateBy(x:43,y:71);g.rotate(by:wave*(scared ? 0.15:0.082)-swipe*0.075);g.translateBy(x:-43,y:-71)
        tail(coat)
        g.restoreGState()
        // Far back foot and moving toes always remain below the haunch.
        let toes=coat.belly.mix(coat.point,0.17)
        let foot=CGPoint(x:60+step,y:78+(holding ? 2:0))
        paw(at:foot,fur:toes)
        let body=NSBezierPath(ovalIn:CGRect(x:24,y:39+wave,width:60,height:45-wave))
        plush(body,coat.fur)
        Surface.clip(body) {
            if !coat.seal {
                for y:CGFloat in [53,61,69] {
                    let stripe=NSBezierPath();stripe.move(to:CGPoint(x:21,y:y))
                    stripe.curve(to:CGPoint(x:39,y:y+2),controlPoint1:CGPoint(x:25,y:y+4),controlPoint2:CGPoint(x:33,y:y+5))
                    Surface.line(stripe,coat.point.opacity(0.66),3.3)
                }
            }
            plush(NSBezierPath(ovalIn:CGRect(x:45,y:52,width:36,height:35)),coat.belly)
            Surface.pool(CGRect(x:32,y:43,width:72,height:35),Surface.ink.opacity(0.54))
        }
        let hind=CGPoint(x:40-step-(leaping ? 11:0),y:80-(walking ? max(0,step):0))
        paw(at:hind,fur:coat.seal ? coat.belly:coat.fur.mix(coat.belly,0.42))
        g.restoreGState()

        let chin=CGPoint(x:67,y:61)
        if holding {
            arm(from:chin,to:CGPoint(x:claw.x-3,y:claw.y+6),fur:coat.fur,bend:-6)
        } else if scared {
            arm(from:chin,to:CGPoint(x:23,y:47),fur:coat.fur,bend:4)
            paw(at:CGPoint(x:23,y:47-wave*3),fur:coat.belly,pads:true)
        } else {
            paw(at:CGPoint(x:65-step,y:80+min(step,0)),fur:coat.belly)
        }

        // Attach the foreleg behind the chin. The lifted paw clears the cheek.
        var hand=CGPoint(x:82+step,y:79-max(0,step))
        if pose == .swat {hand=CGPoint(x:82+25*swipe,y:79-40*swipe)}
        if leaping {hand=CGPoint(x:98+reach*9,y:68-reach*6)}
        if scared {hand=CGPoint(x:107,y:38+wave*5)}
        if holding {hand=CGPoint(x:94,y:61+wave*3)}
        arm(from:CGPoint(x:76,y:62),to:hand,fur:coat.fur,bend:6)
        let center=CGPoint(x:holding ? 63:69+swipe*2,y:scared ? 36:35+wave*(walking ? 1.6:1.0))
        let tilt:CGFloat=holding ? -0.14:scared ? wave*0.085:swipe*0.12
        head(breed,pose:pose,frame:frame,center:center,width:scared ? 76:70,tilt:tilt)
        if holding {
            paw(at:CGPoint(x:claw.x-2,y:claw.y+4),fur:coat.belly)
            let nail=NSBezierPath()
            nail.move(to:CGPoint(x:claw.x-4,y:claw.y+3));nail.line(to:claw);nail.line(to:CGPoint(x:claw.x+1,y:claw.y+2))
            Surface.line(nail,coat.point,1.6)
        }
        paw(at:hand,fur:coat.belly,pads:scared || swipe>0.43)
    }
}
