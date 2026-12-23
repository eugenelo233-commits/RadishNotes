import AppKit
import QuartzCore

enum CatBreed:String,CaseIterable {
    case ragdoll, ginger, silver
    var title:String {
        switch self {case .ragdoll:return "布偶猫"; case .ginger:return "大橘"; case .silver:return "银渐层"}
    }
    static var selected:Self {
        Self(rawValue:AppPreferences.defaults.string(forKey:"catBreed") ?? "") ?? .ragdoll
    }
}

enum CompanionArt {
    private static var pictures=[String:NSImage]()
    static func image(_ name:String)->NSImage? {
        if let loaded=pictures[name] {return loaded}
        guard let url=Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"Companions"),
              let loaded=NSImage(contentsOf:url) else {return nil}
        pictures[name]=loaded
        return loaded
    }
    static func draw(_ name:String,in rect:CGRect,flipped:Bool) {
        guard let image=image(name) else {return}
        let ratio=min(rect.width/image.size.width,rect.height/image.size.height)
        let w=image.size.width*ratio,h=image.size.height*ratio
        let target=CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in:target,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:flipped,hints:nil)
    }
}

enum CatPose:Int {case rest,swat,walk,jump,fall,hang,climb}

final class CompanionCatView:NSView {
    var breed=CatBreed.selected {didSet{if breed != oldValue {needsDisplay=true}}}
    private(set) var facingLeft=false
    private(set) var pose=CatPose.rest
    private(set) var frameIndex=0
    private(set) var pounces=0
    private(set) var lastInteraction = -Double.infinity
    private var lastAim:CGPoint?
    private var beat:Timer?
    private var started=CACurrentMediaTime()
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func draw(_ dirtyRect:NSRect) {
        CatCutout.draw(breed,pose:pose,frame:frameIndex,left:facingLeft,in:bounds)
    }
    func setPose(_ next:CatPose,frame:Int,left:Bool) {
        let index=max(0,min(15,frame))
        if pose != next || frameIndex != index || left != facingLeft {
            pose=next;frameIndex=index;facingLeft=left;needsDisplay=true
        }
    }
    func stop() {beat?.invalidate();beat=nil;lastAim=nil}
    func resumeIfNeeded() {if beat==nil && !PaperDesign.reduceMotion {settle()}}
    func settle() {
        stop();started=CACurrentMediaTime()
        setPose(.rest,frame:0,left:facingLeft)
        guard !PaperDesign.reduceMotion else {return}
        startBeat(interval:0.22)
    }
    private func startBeat(interval:Double) {
        beat?.invalidate()
        let timer=Timer(timeInterval:interval,repeats:true){[weak self] clock in
            guard let self else {clock.invalidate();return}
            guard self.window?.isVisible==true,!self.isHidden else {self.stop();return}
            let elapsed=CACurrentMediaTime()-self.started
            if self.pose == .swat && elapsed>=0.66 {self.settle();return}
            guard self.window?.occlusionState.contains(.visible)==true else {return}
            let index=self.pose == .swat ? min(15,Int(elapsed/0.66*16)):Int(elapsed/0.22)%16
            self.setPose(self.pose,frame:index,left:self.facingLeft)
        }
        beat=timer;RunLoop.main.add(timer,forMode:.common)
    }
    func rest() {lastAim=nil}
    func watch(_ point:CGPoint) {
        let dx=point.x-frame.midX
        guard hypot(dx,point.y-frame.midY)<80 else {rest();return}
        let now=CACurrentMediaTime(),left=abs(dx)<4 ? facingLeft:dx<0
        let fresh=lastAim.map{hypot(point.x-$0.x,point.y-$0.y)>16} ?? true
        guard (fresh || facingLeft != left),now-lastInteraction>0.72 else{return}
        lastInteraction=now;lastAim=point;pounces += 1
        hop(toward:left ? -1:1)
    }
    func hop(toward sign:CGFloat) {
        if PaperDesign.reduceMotion {setPose(.rest,frame:0,left:sign<0);return}
        started=CACurrentMediaTime()
        setPose(.swat,frame:0,left:sign<0)
        startBeat(interval:1.0/26)
    }
}
