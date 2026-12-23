// swift Tools/RoundGallery.swift <inline captures> <mood captures> <output>
// All notes and portraits here come from the application's native view captures.
import AppKit

let args=CommandLine.arguments
precondition(args.count==4)
let timer=URL(fileURLWithPath:args[1]),faces=URL(fileURLWithPath:args[2]),out=URL(fileURLWithPath:args[3])
try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
let cream=NSColor(srgbRed:0.99,green:0.96,blue:0.88,alpha:1)
let mint=NSColor(srgbRed:0.54,green:0.91,blue:0.79,alpha:1)
let muted=NSColor(srgbRed:0.77,green:0.82,blue:0.8,alpha:1)
let peach=NSColor(srgbRed:1,green:0.77,blue:0.56,alpha:1)

struct Sheet {
    let width,height:CGFloat
    init(_ name:String,_ width:CGFloat,_ height:CGFloat,_ title:String,draw:(Sheet)->Void) throws {
        self.width=width;self.height=height
        let bits=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(width*2),pixelsHigh:Int(height*2),bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        bits.size=CGSize(width:width,height:height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bits)
        NSGraphicsContext.current?.imageInterpolation = .high
        let top=NSColor(srgbRed:0.18,green:0.235,blue:0.24,alpha:1)
        let bottom=NSColor(srgbRed:0.075,green:0.105,blue:0.125,alpha:1)
        NSGradient(starting:top,ending:bottom)!.draw(in:CGRect(x:0,y:0,width:width,height:height),angle:-65)
        text(title,28,20,23,cream,.semibold)
        text("萝卜便签     /     0.5.7",width-161,29,12,mint,.medium)
        draw(self)
        NSGraphicsContext.restoreGraphicsState()
        try bits.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(name+".png"))
    }
    func text(_ title:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat=14,_ tint:NSColor=mint,_ weight:NSFont.Weight = .medium) {
        let attr:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:tint]
        (title as NSString).draw(at:CGPoint(x:x,y:height-y-1.24*size),withAttributes:attr)
    }
    func note(_ name:String,_ x:CGFloat,_ y:CGFloat) {
        let image=NSImage(contentsOf:timer.appendingPathComponent(name+".png"))!
        image.draw(in:CGRect(x:x,y:height-y-194,width:278,height:194))
    }
    func head(_ species:Int,_ pose:String,_ x:CGFloat,_ y:CGFloat) {
        let image=NSImage(contentsOf:faces.appendingPathComponent(String(format:"mood-%02d-",species)+pose+".png"))!
        let box=CGRect(x:0,y:image.size.height*(118/178),width:image.size.width,height:image.size.height*(60/178))
        image.draw(in:CGRect(x:x,y:height-y-60,width:262,height:60),from:box,operation:.sourceOver,fraction:1)
    }
}
_ = try Sheet("focus",922,556,"一眼找到正在做的事") { sheet in
    for (i,key) in ["extra","work","other","extra-paused","pause","other-paused"].enumerated() {
        sheet.note(key,28+CGFloat(i%3)*294,i<3 ? 88:326)
    }
    sheet.text("专注中    ·    正在进行第 1 轮，共 3 轮",30,61)
    sheet.text("已暂停    ·    旁边的便签恢复原色",30,301,14,muted)
    sheet.text("隔离便签实窗采样    /    每轮 25 分钟",30,528,11,muted)
}
_ = try Sheet("rounds",630,565,"两轮专注之间，自动歇一会儿") { sheet in
    for (i,key) in ["round-one","interval","round-two","series-end"].enumerated() {
        let x:CGFloat=i%2==0 ? 28:324,y:CGFloat=i<2 ? 64:299
        sheet.text(["第一轮","轮间休息","第二轮","两轮完成，待办保留"][i],x+3,y,14,i%2==0 ? mint:peach)
        sheet.note(key,x,y+24)
    }
    sheet.text("实窗采样    /    每轮 1 分钟，轮间休息 1 分钟，全程按实际时间计时。",30,532,12,muted)
}
_ = try Sheet("faces",1140,576,"十二生肖的上班表情") { sheet in
    for side in 0...1 {
        let x:CGFloat=side==0 ? 26:590
        sheet.text("鼠标移开",x+4,64,14,peach)
        sheet.text("鼠标移入",x+284,64)
        for row in 0..<6 {
            let y=CGFloat(92+row*73)
            sheet.head(side*6+row,"idle",x,y)
            sheet.head(side*6+row,"relaxed",x+278,y)
        }
    }
    sheet.text("取自应用车头区域    /    普通待办在鼠标移入和移出时的表情",30,542,12,muted)
}
_ = try Sheet("paper",630,326,"纸质便签上的专注") { sheet in
    sheet.text("当前便签",30,62)
    sheet.text("其他便签",327,62,14,muted)
    sheet.note("full-paper",28,86)
    sheet.note("other-paper",324,86)
    sheet.text("纸面和纸纹一同变暗，保留原有墨色。",30,293,12,muted)
}

// Compare the same uncluttered stationery between steps, before composing it
// on the gallery background. A dimmed bitmap must keep the same alpha mask.
let names=["normal-b","other","other-paused","round-one-neighbor","interval-neighbor","round-two-neighbor","series-end-neighbor"]
let pictures=try names.map{try Data(contentsOf:timer.appendingPathComponent($0+".png"))}
let original=NSBitmapImageRep(data:pictures[0])!
let shadowed=NSBitmapImageRep(data:pictures[1])!
let w=original.pixelsWide,h=original.pixelsHigh
precondition(w==shadowed.pixelsWide && h==shadowed.pixelsHigh)
var normal=0.0,dim=0.0,n=0,alphaMatches=true
for y in stride(from:0,to:h,by:2) {
    for x in stride(from:0,to:w,by:2) {
        let a=original.colorAt(x:x,y:y)!,b=shadowed.colorAt(x:x,y:y)!
        if abs(a.alphaComponent-b.alphaComponent)>0.004 {alphaMatches=false}
        guard x>w*3/4,x<w*9/10,y>h*2/5,y<h*3/5 else{continue}
        func intensity(_ input:NSColor)->Double {
            let c=input.usingColorSpace(.sRGB)!
            return 0.2126*c.redComponent+0.7152*c.greenComponent+0.0722*c.blueComponent
        }
        normal+=intensity(a);dim+=intensity(b);n+=1
    }
}
let checks:[String:Bool]=[
    "unchangedAlphaSamples":alphaMatches,
    "neighborIsDarkerDuringFocus":dim<normal*0.9 && dim>normal*0.65,
    "pauseMatchesBefore":pictures[2]==pictures[0],
    "breakMatchesBefore":pictures[4]==pictures[0],
    "endMatchesBefore":pictures[6]==pictures[0],
    "sameShadeBothRounds":pictures[3]==pictures[5] && pictures[1]==pictures[3]
]
let result:[String:Any]=["checks":checks,"samples":n,"paperSampleBefore":normal/Double(n),
    "paperSampleDuring":dim/Double(n),"method":"Native PNGs of same neighbor. Compare files at each phase. Weighted sRGB channels in a clear patch. Sample alpha at 2px steps."]
try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]).write(to:out.appendingPathComponent("contrast.json"))
precondition(checks.values.allSatisfy{$0})
