import AppKit

enum Stationery {
    // The folded triangle is actually removed from the cut edge. This lets the
    // desk show through as the corner lifts, including during a cancelled tear.
    static func shape(_ r:CGRect,material:String,seed:UInt64,curl:CGFloat,realistic:Bool)->NSBezierPath {
        let paper=NSBezierPath()
        var random=PaperRandom(state:seed)
        let edge:CGFloat = !realistic ? 0 : material=="recycled" ? 1.03:material=="cotton" ? 0.63:0.22
        let a=r.minX,b=r.minY,x=r.maxX,y=r.maxY
        paper.move(to:CGPoint(x:a+1.5,y:b))
        for u in stride(from:a+3,to:x-2,by:5.0) {paper.line(to:CGPoint(x:u,y:b+edge*random.next()))}
        paper.line(to:CGPoint(x:x-1.3,y:b+edge*0.5))
        paper.curve(to:CGPoint(x:x,y:b+1.5),controlPoint1:CGPoint(x:x-0.4,y:b),controlPoint2:CGPoint(x:x,y:b+0.7))
        for v in stride(from:b+4,to:y-3,by:5.0) {paper.line(to:CGPoint(x:x-edge*random.next(),y:v))}
        paper.line(to:CGPoint(x:x-0.4,y:y-1.7))
        paper.curve(to:CGPoint(x:x-2,y:y-0.6),controlPoint1:CGPoint(x:x-0.6,y:y-0.8),controlPoint2:CGPoint(x:x-1,y:y-0.7))
        for u in stride(from:x-3,to:a+curl,by:-4.0) {paper.line(to:CGPoint(x:u,y:y-edge*random.next()))}
        paper.line(to:CGPoint(x:a+curl,y:y))
        paper.curve(to:CGPoint(x:a,y:y-curl),controlPoint1:CGPoint(x:a+curl*0.65,y:y-curl*0.23),
                    controlPoint2:CGPoint(x:a+curl*0.22,y:y-curl*0.62))
        for v in stride(from:y-curl-3,to:b+2,by:-5.0) {paper.line(to:CGPoint(x:a+edge*random.next(),y:v))}
        paper.line(to:CGPoint(x:a+0.3,y:b+1))
        paper.close();return paper
    }

    static func edges(_ sheet:NSBezierPath,base:NSColor,lifted:Bool,stock:Bool) {
        let r=sheet.bounds,edge=base.mix(Surface.umber,0.44)
        Surface.pool(CGRect(x:r.minX+r.width*0.20,y:r.maxY-4,width:r.width*0.81,height:11),
                     Surface.ink.opacity(lifted ? 0.34:0.19))
        Surface.cast(sheet,color:.black.opacity(lifted ? 0.34:0.24),
                     blur:lifted ? 6:3.5,dx:lifted ? 3:1.8,dy:lifted ? 4:3,fill:edge)
        // An uneven, pressed edge catching a narrow glint of grazing light.
        let bands:[(CGFloat,NSColor)]=stock ? [(2.45,edge),(1.7,base.mix(.white,0.23)),(1.05,base.mix(Surface.umber,0.36)),(0.5,base)]:[(1.1,edge)]
        for (offset,color) in bands {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.translateBy(x:0.34*offset,y:offset)
            Surface.fill(sheet,color)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    static func light(_ r:CGRect,base:NSColor,stock:Bool) {
        let box=NSBezierPath(rect:r)
        Surface.linear(box,[base.mix(.white,stock ? 0.23:0.12),base,base.mix(Surface.umber,stock ? 0.09:0.04)],
                       from:CGPoint(x:r.minX,y:r.minY),to:CGPoint(x:r.maxX,y:r.maxY))
        guard stock else {return}
        let bottom=CGRect(x:r.minX,y:r.maxY-23,width:r.width,height:23)
        Surface.linear(NSBezierPath(rect:bottom),[Surface.umber.opacity(0),Surface.umber.opacity(0.049),
                                                 .white.opacity(0.11),.white.opacity(0.19)])
        let side=CGRect(x:r.maxX-22,y:r.minY,width:22,height:r.height)
        Surface.linear(NSBezierPath(rect:side),[Surface.umber.opacity(0),Surface.umber.opacity(0.047),.white.opacity(0.11)],
                       from:CGPoint(x:side.minX,y:0),to:CGPoint(x:side.maxX,y:0))
        Surface.pool(CGRect(x:r.minX-r.width*0.25,y:r.minY-10,width:r.width,height:65),.white.opacity(0.22))
    }

    static func tape(_ r:CGRect,seed:UInt64,material:String) {
        guard let g=NSGraphicsContext.current?.cgContext else {return}
        g.saveGState();defer{g.restoreGState()}
        var random=PaperRandom(state:seed &+ 571)
        let half=min((r.width-124)*0.46,42)
        guard half>14 else {return}
        g.translateBy(x:r.midX-5,y:11)
        g.rotate(by:(random.next()-0.5)*0.10)
        let tape=NSBezierPath()
        tape.move(to:CGPoint(x:-half,y:-8))
        for i in 0...14 { tape.line(to:CGPoint(x:half-random.next()*2.3,y:-8+CGFloat(i)*1.15)) }
        for i in (0...14).reversed(){ tape.line(to:CGPoint(x:-half+random.next()*2.3,y:-8+CGFloat(i)*1.15)) }
        tape.close()
        let tone=NSColor(hex:material=="recycled" ? 0xB89565:material=="cotton" ? 0x8FA99A:0xD6AA6E)
        Surface.cast(tape,color:Surface.umber.opacity(0.40),blur:1.5,dx:0.4,dy:1.25,fill:tone.opacity(0.32))
        Surface.linear(tape,[.white.opacity(0.42),tone.opacity(0.16),.white.opacity(0.22)])
        Surface.clip(tape) {
            for x in stride(from:-half-15,to:half,by:7.5) {
                let path=NSBezierPath()
                path.move(to:CGPoint(x:x,y:9));path.line(to:CGPoint(x:x+9,y:-9))
                Surface.line(path,.white.opacity(0.22),2.5)
            }
            for _ in 0..<44 {
                let x=(random.next()*2-1)*half,y=random.next()*15-7.5
                let fiber=NSBezierPath()
                fiber.move(to:CGPoint(x:x,y:y));fiber.line(to:CGPoint(x:x+4+random.next()*9,y:y+random.next()-0.5))
                Surface.line(fiber,Surface.umber.opacity(0.12),0.4)
            }
        }
        Surface.line(tape,.white.opacity(0.54),0.55)
    }

    static func fold(_ r:CGRect,size k:CGFloat,base:NSColor) {
        let x=r.minX,y=r.maxY
        func pt(_ u:CGFloat,_ v:CGFloat)->CGPoint {CGPoint(x:x+u*k,y:y-v*k)}
        let shape=NSBezierPath()
        shape.move(to:pt(0,1))
        shape.curve(to:pt(1,0),controlPoint1:pt(0.22,0.62),controlPoint2:pt(0.65,0.23))
        shape.curve(to:pt(0.78,0.79),controlPoint1:pt(0.84,0.28),controlPoint2:pt(0.81,0.55))
        shape.curve(to:pt(0,1),controlPoint1:pt(0.53,0.88),controlPoint2:pt(0.31,0.86))
        shape.close()
        Surface.cast(shape,color:Surface.umber.opacity(0.52),blur:min(7,k*0.16),dx:k*0.14,dy:k*0.04,fill:base)
        Surface.linear(shape,[base.mix(Surface.umber,0.31),base.mix(.white,0.86),base.mix(.white,0.25),
                              base.mix(Surface.umber,0.11),base.mix(.white,0.40)],from:pt(0.39,0.39),to:pt(0.81,0.81))
        Surface.line(shape,.white.opacity(0.78),0.62)
    }

    static func pin(at point:CGPoint) {
        let x=point.x,y=point.y
        Surface.pool(CGRect(x:x-3,y:y+2,width:25,height:14),Surface.ink.opacity(0.36))
        let shaft=NSBezierPath()
        shaft.move(to:point);shaft.line(to:CGPoint(x:x+5,y:y+10))
        Surface.line(shaft,NSColor(hex:0x604D43),2.2)
        Surface.line(shaft,.white.opacity(0.76),0.82)
        let back=NSBezierPath(ovalIn:CGRect(x:x-4.9,y:y-3.9,width:13,height:12.4))
        Surface.linear(back,[NSColor(hex:0xF98563),NSColor(hex:0x7D2117)])
        let head=NSBezierPath(ovalIn:CGRect(x:x-7.3,y:y-7,width:14.6,height:13.8))
        Surface.shade(head,[NSColor(hex:0xFFBA8A),NSColor(hex:0xED5843),NSColor(hex:0x99221C),NSColor(hex:0xD0603C)],
                      center:CGPoint(x:x-2.55,y:y-3.7),radius:11.5)
        Surface.line(head,Surface.umber.opacity(0.4),0.55)
        Surface.fill(NSBezierPath(ovalIn:CGRect(x:x-4.6,y:y-4.7,width:3.9,height:2.8)),.white.opacity(0.83))
    }
}
