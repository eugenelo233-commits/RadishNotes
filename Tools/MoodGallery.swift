// Contact sheets of native window captures. No mock notes, no added window shadows.
// swift Tools/MoodGallery.swift <baseline> <candidate> <moods> <output>
import AppKit

let args=CommandLine.arguments
precondition(args.count==5)
let old=URL(fileURLWithPath:args[1]),new=URL(fileURLWithPath:args[2]),moods=URL(fileURLWithPath:args[3]),output=URL(fileURLWithPath:args[4])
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
    let top=NSColor(srgbRed:0.193,green:0.250,blue:0.245,alpha:1)
    let bottom=NSColor(srgbRed:0.094,green:0.124,blue:0.131,alpha:1)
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
        label(i==0 ? "0.5.4    原版":"0.5.5    新版",36,y+51,12,i==0 ? quiet:accent,.medium)
        draw(path,"zodiac-02",36,y+73,CGSize(width:248,height:207))
        draw(path,"paper-fiber",313,y+67,CGSize(width:266,height:215))
    }
    label("萝卜便签   /   同尺寸原生窗口采样   ·   演示数据",36,541,11,quiet)
}
try sheet("zodiac",1100,772) {
    label("十二生肖碰碰车",30,22,23,light,.semibold)
    label("萝卜便签   /   0.5.5",946,30,13,accent,.medium)
    for i in 0..<12 {
        let x=CGFloat(i%4)*265+30,y=CGFloat(i/4)*223+70
        draw(new,String(format:"zodiac-%02d",i),x,y,CGSize(width:248,height:207))
    }
    label("隔离便签的运行画面   ·   按生肖顺序排列",30,737,11,quiet)
}
try sheet("paper",881,565) {
    label("纸张与陪伴猫咪",28,20,22,light,.semibold)
    label("萝卜便签   /   0.5.5",726,29,13,accent,.medium)
    for (i,material) in ["fiber","recycled","cotton"].enumerated() {
        let x=28+CGFloat(i)*280
        draw(new,"paper-"+material,x,66,CGSize(width:266,height:215))
        label(["纤维纸   ·   布偶猫","再生纸   ·   大橘","棉麻纸   ·   银渐层"][i],x+2,294,14,light,.medium)
        let source=CGRect(x:165.0/266,y:6.0/215,width:83.0/266,height:54.0/215)
        draw(new,"pose-\(i)-\(i+1)",x+2,333,CGSize(width:258,height:168),part:source)
        label(["挥爪","下落","挂在纸边"][i]+"   /   窗口局部放大",x+2,516,12,quiet)
    }
}
try sheet("shift",607,553) {
    label("申猴的交稿日",30,18,22,light,.semibold)
    label("萝卜便签   /   0.5.5",456,26,12,accent,.medium)
    let frames=["mood-08-idle","mood-08-worried","mood-08-angry","visit"]
    let titles=["平时","剩 1 小时 48 分","剩 12 分钟","大橘串门"]
    let lines=["这版叫最终版","最终版又多了个二","改回第一版？！","你也来提意见？"]
    for i in 0..<frames.count {
        let x=28+CGFloat(i%2)*287,y=65+CGFloat(i/2)*227
        label(titles[i],x+2,y,12,accent,.medium)
        let line="「"+lines[i]+"」"
        let width=(line as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:14,weight:.medium)]).width
        label(line,x+262-width,y-2,14,light,.medium)
        draw(moods,frames[i],x,y+28,CGSize(width:262,height:178))
    }
    label("隔离便签窗口采样    /    悬停时可读到各阶段的吐槽，猫咪抬爪时会自动回嘴。",30,517,11,quiet)
}
try sheet("expressions",1132,1034) {
    label("十二生肖的工作日",28,18,22,light,.semibold)
    label("萝卜便签   /   0.5.5",977,26,13,accent,.medium)
    let keys=["idle","worried","angry","heckled"]
    let caps=["日常","还有 3 小时以内","最后 30 分钟","猫咪来访"]
    for i in 0..<4 {
        let x=26+CGFloat(i)*272
        label(caps[i],x+7,61,15,accent,.medium)
        for animal in 0..<12 {
            let y=91+CGFloat(animal)*75
            let strip=CGRect(x:0,y:117.0/178.0,width:1,height:61.0/178.0)
            draw(moods,String(format:"mood-%02d-",animal)+keys[i],x,y,CGSize(width:262,height:61),part:strip)
        }
    }
    label("隔离便签的原生车头区域    /    最后一列为大橘碰爪后的反应，互动结束会恢复当前时间对应的神态。",31,1000,12,quiet)
}
