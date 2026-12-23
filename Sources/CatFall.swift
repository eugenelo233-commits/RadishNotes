import Foundation

struct CatLedge {
    let id:UUID
    let paper:CGRect
    let home:CGPoint
    func edge(left:Bool)->CGFloat {left ? paper.maxX:paper.minX}
    func faceLeft(from x:CGFloat,in screen:CGRect,width:CGFloat)->Bool {
        if paper.maxX+width*0.8>screen.maxX && paper.minX-width*0.8>=screen.minX {return false}
        if paper.minX-width*0.8<screen.minX && paper.maxX+width*0.8<=screen.maxX {return true}
        return abs(x-paper.maxX)<abs(x-paper.minX)
    }
}

// All positions are AppKit screen coordinates. During free fall we integrate the
// extended paw, so the same contact point is used by collision and drawing.
final class CatFall {
    enum Stage {case approach,fall,hang,climb,settle,finished}
    private(set) var stage=Stage.approach
    private(set) var center:CGPoint
    private(set) var pose=CatPose.walk
    private(set) var left:Bool
    private(set) var caught:CatLedge?
    private(set) var wraps=0
    private(set) var paw=CGPoint.zero
    private let source:UUID,desired:UUID,screen:CGRect,size:CGSize,start:CGPoint
    private let launch:CGPoint
    private var velocity=CGPoint.zero
    private var age=0.0
    private var grip=CGPoint.zero
    private var settleFrom=CGPoint.zero
    private let approachDuration:Double
    init(source:UUID,target:CatLedge,from:CGRect,sourcePaper:CGRect,screen:CGRect) {
        self.source=source;desired=target.id;self.screen=screen;size=from.size
        start=CGPoint(x:from.midX,y:from.midY);center=start
        left=target.faceLeft(from:start.x,in:screen,width:size.width)
        let edge=target.edge(left:left)
        let sourceEdge=abs(edge-sourcePaper.maxX)<abs(edge-sourcePaper.minX) ? sourcePaper.maxX:sourcePaper.minX
        let offset=CatCutout.clawOffset(from.size,left:left)
        launch=CGPoint(x:sourceEdge-offset.x,y:from.midY)
        approachDuration=max(0.20,abs(launch.x-start.x)/200)
    }
    private func mix(_ a:CGPoint,_ b:CGPoint,_ t:CGFloat)->CGPoint {
        let s=min(1,max(0,t));return CGPoint(x:a.x+(b.x-a.x)*s,y:a.y+(b.y-a.y)*s)
    }
    private func placePaw() {
        let offset=CatCutout.clawOffset(size,left:left)
        center=CGPoint(x:paw.x-offset.x,y:paw.y-offset.y)
    }
    private func transition(_ next:Stage){stage=next;age=0}
    func advance(_ dt:Double,ledges:[CatLedge]) {
        age+=dt
        switch stage {
        case .approach:
            center=mix(start,launch,age/approachDuration)
            guard age>=approachDuration else{return}
            let offset=CatCutout.clawOffset(size,left:left)
            paw=CGPoint(x:center.x+offset.x,y:center.y+offset.y)
            if let dest=ledges.first(where:{$0.id==desired}) {
                let seconds=sqrt(2*max(30,paw.y-dest.paper.midY)/930)
                velocity.x=max(-145,min(145,(dest.edge(left:left)-paw.x)/seconds))
            }
            velocity.y = -35;pose = .fall;transition(.fall)
        case .fall:
            let old=paw
            paw.x+=velocity.x*dt;paw.y+=velocity.y*dt-465*dt*dt;velocity.y-=930*dt
            // Sweep both axes through the contact band, including a fast frame that
            // passes completely through a short edge.
            func interval(_ a:CGFloat,_ b:CGFloat,_ lo:CGFloat,_ hi:CGFloat)->ClosedRange<CGFloat>? {
                if abs(b-a)<0.0001 {return lo...hi ~= a ? 0...1:nil}
                let t0=(lo-a)/(b-a),t1=(hi-a)/(b-a)
                let low=max(0,min(t0,t1)),high=min(1,max(t0,t1))
                return low<=high ? low...high:nil
            }
            var hit:(CatLedge,CGFloat)?
            for (index,sheet) in ledges.enumerated() where wraps>0 || sheet.id != source {
                let x=sheet.edge(left:left)
                guard let tx=interval(old.x,paw.x,x-3,x+3),
                      let ty=interval(old.y,paw.y,sheet.paper.minY+3,sheet.paper.maxY-3) else{continue}
                let t=max(tx.lowerBound,ty.lowerBound)
                let tip=CGPoint(x:x,y:old.y+(paw.y-old.y)*t)
                guard screen.contains(tip),!ledges[..<index].contains(where:{$0.paper.contains(tip)}) else {continue}
                if t<=min(tx.upperBound,ty.upperBound),t<(hit?.1 ?? 2) {hit=(sheet,t)}
            }
            if let (sheet,t)=hit {
                paw=CGPoint(x:sheet.edge(left:left),y:old.y+(paw.y-old.y)*t)
                caught=sheet;grip=paw;velocity = .zero;pose = .hang;transition(.hang)
            } else if paw.y < screen.minY-size.height {
                // Re-enter only after completely exiting. Aim the next descent at a
                // current, eligible edge so even a very wide gap has a way home.
                if let next=(wraps==0 ? ledges.first(where:{$0.id==desired}):nil) ?? ledges.first {
                    left=next.faceLeft(from:paw.x,in:screen,width:size.width)
                    paw.x=next.edge(left:left)
                }
                paw.y=screen.maxY+size.height;velocity = .zero;wraps+=1
            }
            placePaw()
        case .hang,.climb,.settle:
            guard let sheet=caught,ledges.contains(where:{$0.id==sheet.id && $0.paper==sheet.paper}) else {
                let offset=CatCutout.clawOffset(size,left:left)
                paw=CGPoint(x:center.x+offset.x,y:center.y+offset.y);caught=nil;velocity=CGPoint(x:0,y:-40)
                pose = .fall;transition(.fall);return
            }
            if stage == .hang {
                if age>=0.72 {pose = .climb;transition(.climb)}
            } else if stage == .climb {
                let y=sheet.home.y+CatCutout.clawOffset(size,left:left).y
                let t=age/max(0.36,abs(grip.y-y)/180)
                paw=mix(grip,CGPoint(x:grip.x,y:y),t);placePaw()
                if t>=1 {settleFrom=center;pose = .walk;left=sheet.home.x<center.x;transition(.settle)}
            } else {
                let t=age/max(0.3,abs(sheet.home.x-settleFrom.x)/200)
                center=mix(settleFrom,sheet.home,t)
                if t>=1 {transition(.finished)}
            }
        case .finished:break
        }
    }
}
