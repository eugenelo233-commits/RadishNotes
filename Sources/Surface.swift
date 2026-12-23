import AppKit

// Draw in the note's top-left coordinate system. Use the same softbox for metal,
// paper, lacquer and flock, with different falloff and highlight widths.
enum Surface {
    static let umber=NSColor(hex:0x553622)
    static let ink=NSColor(hex:0x231D24)
    static func round(_ r:CGRect,_ radius:CGFloat)->NSBezierPath {
        let k=min(radius,min(r.height,r.width)*0.5)
        return NSBezierPath(roundedRect:r,xRadius:k,yRadius:k)
    }
    static func fill(_ p:NSBezierPath,_ c:NSColor) { c.setFill();p.fill() }
    static func line(_ p:NSBezierPath,_ c:NSColor,_ thickness:CGFloat=1) {
        c.setStroke();p.lineWidth=thickness;p.lineJoinStyle = .round;p.lineCapStyle = .round;p.stroke()
    }
    static func clip(_ shape:NSBezierPath,_ body:()->Void) {
        NSGraphicsContext.saveGraphicsState()
        shape.addClip();body()
        NSGraphicsContext.restoreGraphicsState()
    }
    static func linear(_ shape:NSBezierPath, _ colors:[NSColor], from a:CGPoint?=nil,to b:CGPoint?=nil) {
        let r=shape.bounds
        guard !r.isEmpty,let ramp=NSGradient(colors:colors) else {return}
        clip(shape) {
            ramp.draw(from:a ?? CGPoint(x:r.midX,y:r.minY),to:b ?? CGPoint(x:r.midX,y:r.maxY),
                      options:[.drawsBeforeStartingLocation,.drawsAfterEndingLocation])
        }
    }
    static func shade(_ p:NSBezierPath, _ colors:[NSColor], center:CGPoint, radius:CGFloat) {
        guard let ramp=NSGradient(colors:colors) else {return}
        clip(p) { ramp.draw(fromCenter:center,radius:0,toCenter:center,radius:radius,options:.drawsAfterEndingLocation) }
    }
    // Elliptical contact shadow or reflected light. Never blur an entire window.
    static func pool(_ r:CGRect,_ color:NSColor) {
        guard r.width>0,r.height>0,let cg=NSGraphicsContext.current?.cgContext else {return}
        cg.saveGState()
        cg.translateBy(x:r.midX,y:r.midY);cg.scaleBy(x:r.width/2,y:r.height/2)
        NSGradient(colors:[color,color.withAlphaComponent(0.52*color.alphaComponent),color.withAlphaComponent(0)])?.draw(fromCenter:.zero,radius:0,toCenter:.zero,radius:1,options:[])
        cg.restoreGState()
    }
    static func cast(_ p:NSBezierPath,color:NSColor,blur:CGFloat,dx:CGFloat,dy:CGFloat,fill:NSColor) {
        NSGraphicsContext.saveGraphicsState()
        let s=NSShadow();s.shadowColor=color;s.shadowBlurRadius=blur;s.shadowOffset=CGSize(width:dx,height:dy);s.set()
        self.fill(p,fill);NSGraphicsContext.restoreGraphicsState()
    }
}

extension NSColor {
    func mix(_ tone:NSColor,_ amount:CGFloat)->NSColor {
        blended(withFraction:amount,of:tone) ?? self
    }
    func opacity(_ a:CGFloat)->NSColor { withAlphaComponent(a) }
}
