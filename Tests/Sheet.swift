import AppKit
import AVFoundation
let args=CommandLine.arguments
let items=Array(args.dropFirst(4))
let cols=Int(args[1])!,width=Int(args[2])!,height=width/2,rows=(items.count+cols-1)/cols
let canvas=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*cols,pixelsHigh:height*rows,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:canvas)
var gen:AVAssetImageGenerator?
if args[3] != "-"{
 gen=AVAssetImageGenerator(asset:AVURLAsset(url:URL(fileURLWithPath:args[3])))
 gen?.requestedTimeToleranceBefore=CMTime(seconds:0.1,preferredTimescale:600)
 gen?.requestedTimeToleranceAfter=CMTime(seconds:0.1,preferredTimescale:600)
}
for (i,item) in items.enumerated(){
 let im:NSImage
 if let gen,let sec=Double(item),let cg=try? gen.copyCGImage(at:CMTime(seconds:sec,preferredTimescale:600),actualTime:nil){im=NSImage(cgImage:cg,size:.zero)}
 else if let file=NSImage(contentsOfFile:item){im=file}else{continue}
 let w=Int(im.size.width),h=Int(im.size.height)
 let rect=w==974 ? NSRect(x:26,y:h-467,width:652,height:324):.zero
 im.draw(in:NSRect(x:i%cols*width,y:(rows-1-i/cols)*height,width:width-1,height:height-1),from:rect,operation:.copy,fraction:1)
}
try canvas.representation(using:.jpeg,properties:[:])!.write(to:URL(fileURLWithPath:"Build/sheet.jpg"))
