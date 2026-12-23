// swift Tools/VisitGIF.swift <moods> <output>
import AppKit
import ImageIO
import UniformTypeIdentifiers

let input=URL(fileURLWithPath:CommandLine.arguments[1])
let output=URL(fileURLWithPath:CommandLine.arguments[2])
let rows=try JSONSerialization.jsonObject(with:Data(contentsOf:input.appendingPathComponent("visit.json"))) as! [[String:Any]]
let scene="visit"
do {
    let dest=CGImageDestinationCreateWithURL(output.appendingPathComponent(scene+".gif") as CFURL,UTType.gif.identifier as CFString,rows.count,nil)!
    let settings=[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary
    CGImageDestinationSetProperties(dest,settings)
    for (i,row) in rows.enumerated() {
        let url=input.appendingPathComponent(scene+String(format:"-%03d.png",i+1))
        let img=CGImageSourceCreateWithURL(url as CFURL,nil)!
        let cg=CGImageSourceCreateThumbnailAtIndex(img,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:960] as CFDictionary)!
        let delay:Double=i==rows.count-1 ? 0.6 : (rows[i+1]["t"] as! Double)-(row["t"] as! Double)
        CGImageDestinationAddImage(dest,cg,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]] as CFDictionary)
    }
    precondition(CGImageDestinationFinalize(dest))
    print(scene,rows.count)
}
