// Contact sheets of native window captures. No mock notes, no added window shadows.
// swift Tools/MaterialGallery.swift <baseline> <candidate> <output>
import AppKit

let args=CommandLine.arguments
precondition(args.count==4)
let old=URL(fileURLWithPath:args[1]),new=URL(fileURLWithPath:args[2]),output=URL(fileURLWithPath:args[3])
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
let light=NSColor(srgbRed:0.965,green:0.944,blue:0.88,alpha:1)
let quiet=NSColor(srgbRed:0.72,green:0.79,blue:0.76,alpha:1)
let accent=NSColor(srgbRed:1,green:0.77,blue:0.51,alpha:1)
var height:CGFloat=0
func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight = .regular) {
    let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color]
    (text as NSString).draw(at:CGPoint(x:x,y:height-y-1.24*size),withAttributes:attrs)
}
func draw(_ base:URL,_ name:String,_ x:CGFloat,_ y:CGFloat,_ size:CGSize,part:CGRect?=nil) {
    let url=base.appendingPathComponent(name+".png")
    guard let image=NSImage(contentsOf:url) else{fatalError("Missing \(url.path)")}
    let target=CGRect(x:x,y:height-y-size.height,width:size.width,height:size.height)
    let source=part.map{CGRect(x:$0.minX*image.size.width,y:$0.minY*image.size.height,width:$0.width*image.size.width,height:$0.height*image.size.height)} ?? .zero
    image.draw(in:target,from:source,operation:.sourceOver,fraction:1)
}
func sheet(_ name:String,_ w:CGFloat,_ h:CGFloat,body:()->Void) throws {
    height=h
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(w*2),pixelsHigh:Int(h*2),bitsPerSample:8,
                             samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    rep.size=CGSize(width:w,height:h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let top=NSColor(srgbRed:0.218,green:0.282,blue:0.293,alpha:1)
    let bottom=NSColor(srgbRed:0.123,green:0.172,blue:0.196,alpha:1)
    NSGradient(starting:top,ending:bottom)!.draw(in:CGRect(x:0,y:0,width:w,height:h),angle:-65)
    body()
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name+".png"))
}
try sheet("comparison",618,574) {
    label("十二生肖碰碰车",36,20,17,light,.semibold)
    label("纤维纸与布偶猫",313,20,17,light,.semibold)
    for (i,path) in [old,new].enumerated() {
        let y=CGFloat(i)*257
        label(i==0 ? "0.5.3    原版":"0.5.4    新版",36,y+51,12,i==0 ? quiet:accent,.medium)
        draw(path,"zodiac-02",36,y+73,CGSize(width:248,height:207))
        draw(path,"paper-fiber",313,y+67,CGSize(width:266,height:215))
    }
    label("萝卜便签   /   同尺寸原生窗口采样   ·   演示数据",36,541,11,quiet)
}
try sheet("zodiac",1100,772) {
    label("十二生肖碰碰车",30,22,23,light,.semibold)
    label("萝卜便签   /   0.5.4",946,30,13,accent,.medium)
    for i in 0..<12 {
        let x=CGFloat(i%4)*265+30,y=CGFloat(i/4)*223+70
        draw(new,String(format:"zodiac-%02d",i),x,y,CGSize(width:248,height:207))
    }
    label("隔离便签的运行画面   ·   按生肖顺序排列",30,737,11,quiet)
}
try sheet("paper",881,565) {
    label("纸张与陪伴猫咪",28,20,22,light,.semibold)
    label("萝卜便签   /   0.5.4",726,29,13,accent,.medium)
    for (i,material) in ["fiber","recycled","cotton"].enumerated() {
        let x=28+CGFloat(i)*280
        draw(new,"paper-"+material,x,66,CGSize(width:266,height:215))
        label(["纤维纸   ·   布偶猫","再生纸   ·   大橘","棉麻纸   ·   银渐层"][i],x+2,294,14,light,.medium)
        let source=CGRect(x:165.0/266,y:6.0/215,width:83.0/266,height:54.0/215)
        draw(new,"pose-\(i)-\(i+1)",x+2,333,CGSize(width:258,height:168),part:source)
        label(["挥爪","下落","挂在纸边"][i]+"   /   窗口局部放大",x+2,516,12,quiet)
    }
}
