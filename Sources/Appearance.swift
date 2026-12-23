import AppKit
import QuartzCore

enum PaperDesign {
    static let tearHotspot: CGFloat = 32
    static let restingCurl: CGFloat = 23
    static var realistic:Bool { AppPreferences.defaults.string(forKey:"paperAppearance") != "classic" }
    static let fiberOpacity: CGFloat = 0.45
    static let recycledOpacity: CGFloat = 0.44
    static let landingTime = 0.15
    static let tearTime = 0.44
    static let undoTime = 10.0
    static let maxAge = 14.0 * 86400
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || AppPreferences.defaults.bool(forKey:"reduceMotion") }
    static var aging: Bool { AppPreferences.defaults.object(forKey:"agingEnabled") as? Bool ?? true }
}
struct PaperRandom {
    var state: UInt64
    mutating func next() -> CGFloat { state = state &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(state >> 32) / CGFloat(UInt32.max) }
}
final class TextureCache {
    static let shared=TextureCache()
    private let cache=NSCache<NSString,NSImage>()
    private init() { cache.countLimit=48;cache.totalCostLimit=32*1024*1024 }
    func image(seed:UInt64,material:String)->NSImage {
        let key="grain5-\(seed)-\(material)" as NSString
        if let result=cache.object(forKey:key) { return result }
        let size=512;let cotton=material=="cotton",recycled=material=="recycled"
        var random=PaperRandom(state:seed)
        // Periodic height field: pulp clouds, granular tooth and tiny fibers. Derivatives
        // provide upper-left lighting instead of flat monochrome noise.
        let coarse=(0..<1024).map{_ in Double(random.next())}
        let fine=(0..<(size*size)).map{_ in Double(random.next())}
        func cloud(_ x:Int,_ y:Int)->Double {
            let fx=Double(x)/16,fy=Double(y)/16;let ix=Int(fx),iy=Int(fy)
            let tx=fx-Double(ix),ty=fy-Double(iy)
            func value(_ a:Int,_ b:Int)->Double { coarse[(b%32)*32+(a%32)] }
            return (value(ix,iy)*(1-tx)+value(ix+1,iy)*tx)*(1-ty)+(value(ix,iy+1)*(1-tx)+value(ix+1,iy+1)*tx)*ty
        }
        var height=[Double](repeating:0,count:size*size)
        for y in 0..<size { for x in 0..<size {
            let i=y*size+x
            let tooth=(fine[i]*0.42 + fine[y*size+(x+1)%size]*0.16 + fine[((y+1)%size)*size+x]*0.16)*(cotton ? 0.55 : recycled ? 0.65 : 0.8)
            let thread=cotton ? (sin(Double(x)*Double.pi/4)+sin(Double(y)*Double.pi/4))*0.074 : 0
            height[i]=tooth+cloud(x,y)*(recycled ? 0.7 : 0.36)+thread
        } }
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bitmapFormat:.alphaNonpremultiplied,bytesPerRow:size*4,bitsPerPixel:32)!
        let pixels=rep.bitmapData!
        for y in 0..<size { for x in 0..<size {
            let i=y*size+x
            let light=(height[i]-height[y*size+(x+size-1)%size])*0.8+(height[i]-height[((y+size-1)%size)*size+x])*0.8
            let luminance=light+(cloud(x,y)-0.5)*(recycled ? 0.32 : 0.11)
            let bright=luminance>0;let alpha=min(0.195,abs(luminance)*(recycled ? 0.61 : cotton ? 0.58 : 0.40))
            let offset=i*4
            pixels[offset]=bright ? 255 : 87;pixels[offset+1]=bright ? 252 : 74;pixels[offset+2]=bright ? 239 : 57;pixels[offset+3]=UInt8(alpha*255)
        } }
        rep.size=NSSize(width:256,height:256)
        let grain=NSImage(size:rep.size);grain.addRepresentation(rep)
        let image=NSImage(size:rep.size);image.lockFocus();grain.draw(at:.zero,from:.zero,operation:.sourceOver,fraction:1)
        // Embedded pulp fibers have a dark contact edge and a light upper ridge.
        for _ in 0..<(recycled ? 820 : cotton ? 430 : 580) {
            let x=random.next()*256,y=random.next()*256
            let length:CGFloat=(recycled ? 1.2 : 1.6)+random.next()*(recycled ? 7 : cotton ? 6 : 13)
            let angle = cotton ? (random.next()>0.5 ? 0:CGFloat.pi/2) : random.next()*CGFloat.pi*2
            let end=NSPoint(x:x+cos(angle)*length,y:y+sin(angle)*length*0.45)
            let path=NSBezierPath();path.move(to:NSPoint(x:x,y:y));path.curve(to:end,controlPoint1:CGPoint(x:x+(end.x-x)*0.4,y:y),controlPoint2:CGPoint(x:x+(end.x-x)*0.65,y:end.y));path.lineWidth=recycled ? 0.67 : 0.40
            NSColor(hex:0x77664B).withAlphaComponent(recycled ? 0.21 : 0.14).setStroke();path.stroke()
            let highlight=path.copy() as! NSBezierPath;let transform=AffineTransform(translationByX:-0.3,byY:0.3);highlight.transform(using:transform)
            NSColor.white.withAlphaComponent(0.32).setStroke();highlight.stroke()
            if recycled && random.next()>0.65 {
                NSColor(hex:0x806447).withAlphaComponent(0.25).setFill();NSBezierPath(ovalIn:NSRect(x:x,y:y,width:0.7+random.next()*3,height:0.5+random.next()*1.6)).fill()
            }
        }
        image.unlockFocus();cache.setObject(image,forKey:key,cost:size*size*4);return image
    }
}
final class PaperView: NSView {
    override var isFlipped: Bool { true }
    var note = Note() { didSet { needsDisplay = true } }
    var now = Date() { didSet { needsDisplay = true } }
    var playPose:CGFloat=0 {didSet{if oldValue != playPose {needsDisplay=true}}}
    var projection:CGRect? {didSet{needsDisplay=true}}
    let cat=CompanionCatView()
    // A short reply to a paw tap. Never persisted and never alters the deadline.
    private var tap:DispatchWorkItem?
    private var release:DispatchWorkItem?
    private(set) var catEncounter=false {didSet{
        if oldValue != catEncounter {
            needsDisplay=true
            (window?.windowController as? NoteWindowController)?.updateFooter()
        }
    }}
    var inspecting=false {didSet{if oldValue != inspecting && AppPreferences.zodiac {needsDisplay=true}}}
    var focusTone:FocusTone? {didSet{if oldValue != focusTone {needsDisplay=true}}}
    var focusDimmed=false {didSet{if oldValue != focusDimmed {needsDisplay=true}}}
    var mood:DeskMood {
        DeskMood(note,at:now,catEncounter:catEncounter && !PaperDesign.reduceMotion,
                 attentive:inspecting || tap != nil)
    }
    func cancelEncounter() {
        tap?.cancel();tap=nil
        release?.cancel();release=nil
        catEncounter=false;needsDisplay=true
    }
    func exchangeWithDriver() {
        guard AppPreferences.zodiac,catHere,!cat.isHidden,!PaperDesign.reduceMotion,
              !lifted,tearProgress==0,note.activeTask else{return}
        guard tap==nil,release==nil else{return}
        cat.hop(toward:1)
        let reply=DispatchWorkItem { [weak self] in
            guard let self else{return}
            self.tap=nil
            guard AppPreferences.zodiac,self.catHere,!self.cat.isHidden,!PaperDesign.reduceMotion,
                  self.note.activeTask,!self.lifted,self.tearProgress==0 else{return}
            // The first touch is harmless. Only the second paw gets a reaction.
            self.cat.hop(toward:1)
            self.catEncounter=true
            let stop=DispatchWorkItem { [weak self] in
                self?.catEncounter=false;self?.release=nil
            }
            self.release=stop
            DispatchQueue.main.asyncAfter(deadline:.now()+1.48,execute:stop)
        }
        tap=reply;needsDisplay=true
        (window?.windowController as? NoteWindowController)?.updateFooter()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.86,execute:reply)
    }
    var catZone:CGRect {
        if AppPreferences.zodiac {return AnimalPaper.Chassis(paperRect).catSeat}
        if focusTone != nil {
            let width=min(62,max(40,bounds.width-176))
            return CGRect(x:bounds.width-21-width,y:bounds.height-36,width:width,height:31)
        }
        let height:CGFloat=bounds.height>=165 ? 54:33
        let width=min(height*1.55,max(44,bounds.width*0.31))
        return CGRect(x:bounds.width-23-width,y:bounds.height-height-4,width:width,height:height)
    }
    func positionCat() {
        guard catHere else {return}
        cat.frame=catZone
    }
    func trackCat(_ event:NSEvent) {
        let point=convert(event.locationInWindow,from:nil)
        guard catHere,!cat.isHidden else{return}
        if AppPreferences.zodiac && !catZone.insetBy(dx:-6,dy:-5).contains(point) {
            cat.rest();return
        }
        if AppPreferences.zodiac && (tap != nil || catEncounter || PaperDesign.reduceMotion) {return}
        let previous=cat.pounces
        cat.watch(point)
        if AppPreferences.zodiac && previous != cat.pounces {exchangeWithDriver()}
    }
    var catHere=false {didSet{
        guard oldValue != catHere else {return}
        if catHere {
            cat.wantsLayer=true
            if cat.superview == nil {addSubview(cat)}
            cat.breed = .selected
        } else {cancelEncounter();cat.stop()}
        cat.isHidden = !catHere
        if catHere {cat.settle()}
        (window?.windowController as? NoteWindowController)?.layout()
        positionCat()
    }}
    var lifted = false { didSet { if oldValue != lifted {needsDisplay=true} } }
    var tearProgress: CGFloat = 0 { didSet { needsDisplay = true } }
    var tearHovered = false { didSet { needsDisplay = true } }
    var hoverChanged: ((Bool) -> Void)?
    private var tracking: NSTrackingArea?
    var paperRect: NSRect { NSRect(x:2,y:2,width:bounds.width-7,height:bounds.height-9) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); if let tracking { removeTrackingArea(tracking) }
        tracking = NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited,.mouseMoved,.inVisibleRect],owner:self)
        addTrackingArea(tracking!)
    }
    override func mouseEntered(with event:NSEvent) { hoverChanged?(true);trackCat(event) }
    override func mouseExited(with event:NSEvent) { hoverChanged?(false);cat.rest() }
    override func mouseMoved(with event:NSEvent) {trackCat(event)}
    var chromeVisible=false {didSet{if oldValue != chromeVisible && AppPreferences.zodiac {needsDisplay=true}}}

    override func draw(_ dirtyRect:NSRect) {
        let r=paperRect
        guard r.width>70,r.height>70 else {return}
        let stock=PaperDesign.realistic
        let car=AppPreferences.zodiac
        let paper=Paper(rawValue:note.color) ?? .cream
        let age=PaperDesign.aging && note.agingEnabled ? min(1,note.paperAge(at:now)/PaperDesign.maxAge):0
        let pulp=NSColor(hex:note.paperStyle=="recycled" ? 0xDEC7A5:note.paperStyle=="cotton" ? 0xF2ECE1:0xFCF6E5)
        let base=stock ? pulp.mix(paper.color,car ? 0.52:0.57) : paper.color
        let aged=base.mix(NSColor(hex:0xC7A76B),age*0.14)
        if car {
            let chassis=AnimalPaper.Chassis(r)
            let state=mood
            note.category.drawTab(on:r,car:true,pinned:note.pinned)
            AnimalPaper.draw(chassis,paper:paper,kind:note.species,mood:state,lifted:lifted,active:chromeVisible,cat:catHere && !cat.isHidden,impact:playPose != 0)
            Surface.clip(chassis.writingSurface) {
                drawStock(in:chassis.tray,aged:aged,age:age,realistic:stock,car:true)
            }
            if tearProgress==0 {focusTone?.trace(Surface.round(chassis.outer.insetBy(dx:1.5,dy:1.5),12))}
            AnimalPaper.finish(chassis,kind:note.species,mood:state,play:playPose)
            if note.pinned {Stationery.pin(at:CGPoint(x:16,y:15))}
            if tearHovered || tearProgress>0 {
                Stationery.fold(chassis.tray,size:min(chassis.tray.height*0.82,17+tearProgress*65),base:aged)
            }
        } else {
            let curl=min(min(r.width*0.48,r.height*0.60),(stock ? PaperDesign.restingCurl:16)+(tearHovered ? 4:0)+tearProgress*70)
            let cut=Stationery.shape(r,material:note.paperStyle,seed:note.textureSeed,curl:curl,realistic:stock)
            Stationery.edges(cut,base:aged,lifted:lifted,stock:stock)
            Surface.clip(cut) {
                drawStock(in:r,aged:aged,age:age,realistic:stock,car:false)
                if let projection {
                    Surface.cast(Surface.round(projection,4),color:.black.opacity(0.36),blur:8,dx:3,dy:3,fill:.black.opacity(0.12))
                }
            }
            Surface.line(cut,.white.opacity(0.67),0.64)
            if tearProgress==0 {Surface.clip(cut) {focusTone?.trace(cut)}}
            Stationery.fold(r,size:curl,base:aged)
            if note.pinned {Stationery.pin(at:CGPoint(x:46,y:12))}
            else if stock {Stationery.tape(r,seed:note.textureSeed,material:note.paperStyle)}
            note.category.drawTab(on:r,car:false,pinned:note.pinned)
        }
        if focusDimmed {
            // Shade only the pixels drawn by the stationery, including the
            // die-cut portrait. Never darken the desk or change window alpha,
            // text, controls, pointer handling, or the stored stock color.
            NSColor(hex:0x17202A).opacity(0.235).setFill()
            bounds.fill(using:.sourceAtop)
        }
    }

    private func drawStock(in rect:CGRect,aged:NSColor,age:CGFloat,realistic:Bool,car:Bool) {
        Stationery.light(rect,base:aged,stock:realistic && !car)
        if realistic {
            let texture=TextureCache.shared.image(seed:note.textureSeed,material:note.paperStyle)
            let strength=AppPreferences.defaults.object(forKey:"textureStrength") as? Double ?? 1
            let opacity=CGFloat(min(1.4,max(0.45,strength)))*(car ? 0.40:1)
            for y in stride(from:rect.minY,to:rect.maxY,by:256) {
                for x in stride(from:rect.minX,to:rect.maxX,by:256) {
                    texture.draw(in:CGRect(x:x,y:y,width:256,height:256),from:.zero,operation:.sourceOver,fraction:opacity,respectFlipped:true,hints:nil)
                }
            }
        }
        if age>0 {
            let warm=NSColor(hex:0x9B6C30)
            let top=CGRect(x:rect.minX,y:rect.minY,width:rect.width,height:11)
            let bottom=CGRect(x:rect.minX,y:rect.maxY-15,width:rect.width,height:15)
            Surface.linear(NSBezierPath(rect:top),[warm.opacity(age*0.18),warm.opacity(0)])
            Surface.linear(NSBezierPath(rect:bottom),[warm.opacity(0),warm.opacity(age*0.18)])
            if age>0.4 {
                let crease=NSBezierPath()
                crease.move(to:CGPoint(x:rect.maxX-38,y:rect.minY));crease.line(to:CGPoint(x:rect.maxX,y:rect.minY+35))
                Surface.line(crease,warm.opacity(age*0.14),0.7)
            }
        }
        let urgency=DeadlineState.evaluate(note,now:now)
        if urgency == .soon || urgency == .urgent || urgency == .overdue {
            let red=NSColor(hex:urgency == .soon ? 0xC67A35:0xB5483F)
            let strip=CGRect(x:rect.maxX-14,y:rect.minY,width:14,height:rect.height)
            Surface.linear(NSBezierPath(rect:strip),[red.opacity(0),red.opacity(urgency == .soon ? 0.05:0.16)],
                           from:CGPoint(x:strip.minX,y:0),to:CGPoint(x:strip.maxX,y:0))
            let edge=NSBezierPath()
            edge.move(to:CGPoint(x:rect.maxX-1,y:rect.minY+6));edge.line(to:CGPoint(x:rect.maxX-1,y:rect.maxY-8))
            Surface.line(edge,red.opacity(urgency == .soon ? 0.30:0.66),1.5)
        }
    }
}
