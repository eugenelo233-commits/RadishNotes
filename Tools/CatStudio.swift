// Rebuild the animation sheets with: swift Tools/CatStudio.swift Resources/Companions
// The camera, clay materials and joint poses are shared by all three breeds.
import AppKit
import SceneKit
import Metal

func color(_ rgb:Int)->NSColor {
    NSColor(srgbRed:CGFloat((rgb>>16)&255)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
}
func point(_ x:Double,_ y:Double,_ z:Double)->SCNVector3 { SCNVector3(x,y,z) }
func node(_ parent:SCNNode,_ x:Double=0,_ y:Double=0,_ z:Double=0)->SCNNode {
    let n=SCNNode();n.position=point(x,y,z);parent.addChildNode(n);return n
}
func clay(_ rgb:Int)->SCNMaterial {
    let m=SCNMaterial();m.diffuse.contents=color(rgb);m.lightingModel = .blinn
    m.specular.contents=NSColor(white:0.22,alpha:1);m.shininess=0.28
    return m
}
@discardableResult func oval(_ parent:SCNNode,_ rgb:Int,_ x:Double,_ y:Double,_ z:Double,_ w:Double,_ h:Double,_ d:Double)->SCNNode {
    let n=node(parent,x,y,z);let sphere=SCNSphere(radius:1);sphere.segmentCount=32
    sphere.firstMaterial=clay(rgb);n.geometry=sphere;n.scale=point(w,h,d);return n
}
func ear(_ parent:SCNNode,_ side:Double,_ base:Int) {
    let n=node(parent,side*0.39,0.40,-0.01);n.eulerAngles.z = -side*0.14
    func shell(_ r:Double,_ z:Double,_ tint:Int) {
        let p=NSBezierPath();p.move(to:CGPoint(x:-0.23*r,y:0));p.curve(to:CGPoint(x:-0.058*r,y:0.40*r),controlPoint1:CGPoint(x:-0.22*r,y:0.15*r),controlPoint2:CGPoint(x:-0.12*r,y:0.38*r));p.curve(to:CGPoint(x:0.04*r,y:0.40*r),controlPoint1:CGPoint(x:-0.02*r,y:0.45*r),controlPoint2:CGPoint(x:0.01*r,y:0.44*r));p.curve(to:CGPoint(x:0.23*r,y:0),controlPoint1:CGPoint(x:0.12*r,y:0.3*r),controlPoint2:CGPoint(x:0.23*r,y:0.1*r));p.close()
        let shape=SCNShape(path:p,extrusionDepth:0.115*r);shape.chamferRadius=0.045*r;shape.firstMaterial=clay(tint)
        let part=node(n,0,0.018,z);part.geometry=shape
    }
    shell(1,0,base);shell(0.63,0.089,0xEAB4A6)
}
final class Kitten {
    let scene=SCNScene(),camera=SCNNode()
    let torso=SCNNode(),head=SCNNode(),tail=SCNNode()
    var eyes=[SCNNode](),arms=[SCNNode](),upperArms=[SCNNode](),feet=[SCNNode]()
    let shade:SCNNode
    init(_ breed:String) {
        let ginger=breed=="ginger",rag=breed=="ragdoll"
        let coat=ginger ? 0xE8A05A : rag ? 0xEEE0C9 : 0xCED1D0
        let dark=ginger ? 0xA96036 : rag ? 0x816957 : 0x879295
        let white=ginger ? 0xF4D6A7 : 0xF4EADE
        let root=scene.rootNode
        root.addChildNode(torso);torso.addChildNode(head)
        // Plump rear, chest and a slightly oversized rounded kitten head.
        oval(torso,coat,0,0.49,-0.15,0.55,0.52,0.66)
        oval(torso,white,0,0.53,0.31,0.38,0.37,0.32)
        head.position=point(0,1.01,0.32)
        oval(head,coat,0,0,0,0.69,0.57,0.51)
        for side:Double in [-1,1] {
            ear(head,side,rag ? dark:coat)
            if rag {
                let mask=oval(head,dark,side*0.27,0.066,0.393,0.245,0.18,0.11)
                mask.eulerAngles.z=side*0.22
            }
            let eye=node(head,side*0.26,0.075,0.488);eyes.append(eye)
            oval(eye,0x403A37,0,0,0,0.104,0.118,0.048)
            oval(eye,rag ? 0x70AEBC:ginger ? 0xCA934D:0x8AAB84,0,-0.006,0.032,0.083,0.091,0.032)
            oval(eye,0x302E2E,0.004,0.008,0.053,0.052,0.075,0.024)
            oval(eye,0xFFFFFF,-0.025,0.043,0.074,0.026,0.026,0.012)
            oval(head,white,side*0.102,-0.098,0.475,0.143,0.103,0.079)
            oval(head,ginger ? 0xE39473:0xE4B2A6,side*0.414,-0.086,0.377,0.073,0.032,0.035)
            for j in 0..<3 {
                oval(head,0x9D8272,side*(0.133+Double(j%2)*0.042),-0.10-Double(j/2)*0.039,0.55,0.012,0.012,0.009)
            }
            let foot=node(torso,side*0.39,0.15,-0.12);feet.append(foot)
            oval(foot,coat,0,0.08,0,0.245,0.24,0.30)
            oval(foot,white,0,-0.02,0.12,0.19,0.125,0.20)
            let upper=oval(torso,coat,side*0.28,0.53,0.36,0.143,0.15,0.143)
            upperArms.append(upper)
            let arm=node(torso,side*0.30,0.55,0.39);arms.append(arm)
            oval(arm,coat,0,-0.15,0,0.15,0.24,0.16)
            oval(arm,rag ? dark:white,0,-0.32,0.056,0.166,0.14,0.185)
            oval(arm,0xD89D92,0,-0.34,0.214,0.059,0.043,0.019)
        }
        oval(head,0xC98C84,0,-0.031,0.558,0.075,0.044,0.038)
        if !rag {
            for i in -1...1 {
                let stripe=oval(head,dark,Double(i)*0.145,0.353,0.373,0.035,0.093,0.022)
                stripe.eulerAngles.x = -0.47;stripe.eulerAngles.z=Double(i)*0.22
            }
        }
        torso.addChildNode(tail);tail.position=point(-0.38,0.35,-0.44)
        // Overlapping tapered beads describe one rounded, curling tail.
        for i in 0...16 {
            let t=Double(i)/16
            let x = -0.58*sin(t*2.15), y=0.98*t, z=0.20*sin(t*3)
            let r=(rag ? 0.155:0.118)*(0.82+0.22*sin(t*Double.pi))
            let ring=(!rag && (i==5 || i==6 || i==11 || i==12)) || (rag && i>8)
            oval(tail,ring ? dark:coat,x,y,z,r,r*1.12,r)
        }
        shade=node(root,0,-0.013,0);let shadow=SCNPlane(width:1.95,height:1.52)
        let tex=NSImage(size:NSSize(width:96,height:96),flipped:false){ r in
            NSGradient(starting:NSColor(white:0.17,alpha:0.27),ending:NSColor(white:0.2,alpha:0))!.draw(fromCenter:CGPoint(x:48,y:48),radius:0,toCenter:CGPoint(x:48,y:48),radius:46,options:[])
            return true
        }
        let mat=SCNMaterial();mat.lightingModel = .constant;mat.diffuse.contents=tex;mat.writesToDepthBuffer=false
        shadow.firstMaterial=mat;shade.geometry=shadow;shade.eulerAngles.x = -.pi/2
        root.addChildNode(camera);camera.camera=SCNCamera();camera.camera!.usesOrthographicProjection=true;camera.camera!.orthographicScale=1.16
        camera.position=point(0,2.65,6.8);camera.look(at:point(0,0.91,0))
        func light(_ type:SCNLight.LightType,_ intensity:CGFloat,_ x:Double,_ y:Double,_ z:Double,_ tint:Int) {
            let n=node(root,x,y,z);let l=SCNLight();l.type=type;l.intensity=intensity;l.color=color(tint);n.light=l;n.look(at:point(0,0.8,0))
        }
        light(.ambient,365,0,0,0,0xFFF3E8);light(.directional,690,-3,5,5,0xFFF2DC)
        light(.directional,230,3,2,-3,0xE4F0FF)
    }
    func pose(_ clip:Int,_ frame:Int) {
        let t=Double(frame)/16,phase=t*2*Double.pi,wave=sin(phase)
        let swat=(clip==1 || clip==4) ? pow(max(0,sin(t * .pi)),2):0
        let walk=clip==2,air=clip==3
        let direction=clip==4 ? -1.0:1.0
        let liftedPaw=clip==4 ? 0:1
        let reach=swat
        torso.eulerAngles.y=0.25+(walk ? 0.75:0)+(air ? 0.8*sin(t * .pi):0)+0.10*wave+reach*0.22*direction
        torso.eulerAngles.z = -0.09*swat + (walk ? wave*0.05:0)
        torso.position.y=walk ? 0.045*abs(wave):0.016*sin(phase)
        torso.scale=point(1,1+0.018*wave+(air ? 0.06*wave:0),1)
        head.eulerAngles=point((air ? -0.13:0.05)*wave,0.09*wave+0.27*swat*direction,-0.055*wave+0.14*swat*direction)
        let blink=clip==0 && frame==12 ? 0.13 : clip==0 && (frame==11 || frame==13) ? 0.68 : 1
        shade.opacity=air ? 1-0.92*sin(t * .pi):1
        for eye in eyes {eye.scale=point(1.28,1.25*blink,1.1)}
        tail.eulerAngles=point(0.13*wave,0.24*sin(phase+0.6),0.16*wave-swat*0.26)
        for i in arms.indices {
            let side=i==0 ? -1.0:1.0
            arms[i].eulerAngles.x = walk ? wave*side*0.64 : air ? -0.75-0.33*wave : (i==liftedPaw ? -2.2*reach:0)
            arms[i].eulerAngles.z = i==liftedPaw ? -0.72*swat*direction:0
            arms[i].position.x=side*0.30+(i==liftedPaw ? side*0.34*swat:0)
            arms[i].position.y=0.55+(i==liftedPaw ? 0.42*swat:0)
            arms[i].position.z=0.39+(i==liftedPaw ? 0.31*swat:0)
            let shoulder=SIMD3<Float>(Float(side)*0.27,0.54,0.31)
            let elbow=arms[i].simdPosition
            let bone=elbow-shoulder
            upperArms[i].simdPosition=(shoulder+elbow)/2
            upperArms[i].simdScale=SIMD3<Float>(0.15,simd_length(bone)/2+0.105,0.15)
            upperArms[i].simdOrientation=simd_quatf(from:SIMD3<Float>(0,1,0),to:simd_normalize(bone))
            feet[i].eulerAngles.x = walk ? -wave*side*0.48 : air ? 0.45:0
        }
    }
}
let destination=URL(fileURLWithPath:CommandLine.arguments[1])
let renderer=SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil)
let size=CGSize(width:160,height:128)
for breed in ["ragdoll","ginger","silver"] {
    let kitten=Kitten(breed);renderer.scene=kitten.scene;renderer.pointOfView=kitten.camera
    let sheet=NSImage(size:CGSize(width:16*size.width,height:5*size.height))
    sheet.lockFocus()
    for clip in 0..<5 {for frame in 0..<16 {
        autoreleasepool {
            SCNTransaction.begin();SCNTransaction.animationDuration=0;kitten.pose(clip,frame);SCNTransaction.commit()
            let img=renderer.snapshot(atTime:0,with:size,antialiasingMode:.multisampling4X)
            img.draw(in:CGRect(x:CGFloat(frame)*size.width,y:CGFloat(4-clip)*size.height,width:size.width,height:size.height))
        }
    }}
    sheet.unlockFocus()
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:2560,pixelsHigh:640,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    let context=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.current=context
    sheet.draw(in:CGRect(origin:.zero,size:sheet.size));context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using:.png,properties:[:])!.write(to: destination.appendingPathComponent(breed+"-poses.png"))
}
