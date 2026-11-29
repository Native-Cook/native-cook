import UIKit
import CoreText

enum PortraitBendGalleryDrawing {
    static let mean = UIColor(red:97/255,green:64/255,blue:45/255,alpha:1)
    static func image(_ name: String) -> UIImage {
        let url = Bundle.main.url(forResource:"PortraitBendGallery-"+name,withExtension:"webp")!
        return UIImage(contentsOfFile:url.path)!
    }
    static func bitmap(_ size: CGSize, _ scale: CGFloat, _ draw: (CGContext)->Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = scale; format.preferredRange = .standard
        return UIGraphicsImageRenderer(size:size,format:format).image { draw($0.cgContext) }
    }
    static func font(_ file: String, _ size: CGFloat) -> CTFont {
        let url = Bundle.main.url(forResource:"PortraitBendGallery-"+file,withExtension:"ttf")!
        return CTFontCreateWithGraphicsFont(CGFont(CGDataProvider(url:url as CFURL)!)!,size,nil,nil)
    }
    static func ink(_ text: String, _ file: String, _ size: CGFloat, _ tracking: CGFloat, _ grow: CGFloat) -> (CGPath,CGFloat) {
        let f = font(file,size)
        var attributes: [NSAttributedString.Key:Any] = [.font:f]
        if file != "InstrumentSerif-Italic" && file != "Inter-Medium" { attributes[.kern] = tracking }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attributes))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run); var glyphs = [CGGlyph](repeating:0,count:count), points = [CGPoint](repeating:.zero,count:count)
            CTRunGetGlyphs(run,CFRange(),&glyphs); CTRunGetPositions(run,CFRange(),&points)
            for i in 0..<count { if let p = CTFontCreatePathForGlyph(f,glyphs[i],nil) {
                let tr = CGAffineTransform(translationX:points[i].x,y:points[i].y); path.addPath(p,transform:tr)
            } }
        }
        // Fill + round stroke expands the outline by grow/2, the approved Canvas/Skia ink convention.
        let filled = CGMutablePath(); filled.addPath(path)
        if grow > 0 { filled.addPath(path.copy(strokingWithWidth:grow,lineCap:.round,lineJoin:.round,miterLimit:10)) }
        return (filled,CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil)))
    }
    static func copy(_ size: CGSize, _ scale: CGFloat, _ caption: Int? = nil, pressed: Bool = false) -> UIImage {
        bitmap(size,scale) { c in
            let s = size.height/852
            func text(_ value: String,_ file: String,_ pt: CGFloat,_ tracking: CGFloat,_ grow: CGFloat,_ x: CGFloat,_ y: CGFloat,_ color: UIColor,center: Bool = false) {
                let (p,w) = ink(value,file,pt,tracking,grow)
                c.saveGState(); c.translateBy(x:x-(center ? w/2 : 0),y:y); c.scaleBy(x:1,y:-1)
                c.setFillColor(color.cgColor); c.addPath(p); c.fillPath(using:.winding); c.restoreGState()
            }
            if let k = caption {
                let color = UIColor(red:1,green:230/255,blue:210/255,alpha:0.85)
                text(String(format:"No. %02d",PortraitBendGalleryMotion.numbers[k]),"Inter-SemiBold",12,3,0.2529,30,612*s,color)
                // Calibrated against ref.html at 3x; B2's lighter caption ink is not the type target.
                text(PortraitBendGalleryMotion.names[k],"InstrumentSerif-Italic",18,0,0.3345,98,613*s,color)
            } else {
                let colors = [UIColor(red:22/255,green:10/255,blue:7/255,alpha:0),UIColor(red:22/255,green:10/255,blue:7/255,alpha:0.86),UIColor(red:18/255,green:8/255,blue:6/255,alpha:0.96)]
                c.saveGState(); c.clip(to:CGRect(x:0,y:540*s,width:size.width,height:size.height-540*s))
                let g = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors.map(\.cgColor) as CFArray,locations:[0,0.45,1])!
                c.drawLinearGradient(g,start:CGPoint(x:0,y:540*s),end:CGPoint(x:0,y:size.height),options:[]); c.restoreGState()
                let cream = UIColor(red:252/255,green:237/255,blue:226/255,alpha:1)
                text("MUSE · STUDIO 8","Inter-SemiBold",13,6,0.2264,30,92*s,UIColor(red:232/255,green:162/255,blue:122/255,alpha:1))
                text("Women","DMSerifDisplay-Regular",66,-2,0.27,28,676*s,cream)
                text("we shot.","DMSerifDisplay-Regular",66,-2,0.27,28,736*s,cream)
                text("48 portraits · drag the arc","Inter-Medium",16,0,0.2696,30,766*s,UIColor(red:224/255,green:165/255,blue:133/255,alpha:1))
                c.saveGState(); if pressed { c.translateBy(x:286.5,y:782*s+26); c.scaleBy(x:0.97,y:0.97); c.translateBy(x:-286.5,y:-782*s-26) }
                c.setFillColor((pressed ? UIColor(red:252/255*0.88,green:237/255*0.88,blue:226/255*0.88,alpha:1) : cream).cgColor)
                c.addPath(UIBezierPath(roundedRect:CGRect(x:210,y:782*s,width:153,height:52),cornerRadius:26).cgPath); c.fillPath()
                text("Open gallery","Inter-SemiBold",17,0,0.222,286.5,782*s+32,UIColor(red:36/255,green:17/255,blue:11/255,alpha:1),center:true); c.restoreGState()
            }
        }
    }
    static func poster(_ size: CGSize, _ scale: CGFloat, _ scene: UIImage, _ atlas: UIImage) -> UIImage {
        bitmap(size,scale) { c in
            let s = size.height/852, sh = size.height/874, sw = 492*sh
            scene.draw(in:CGRect(x:(size.width-sw)/2,y:0,width:sw,height:size.height))
            let pieces: [(CGRect,CGFloat,CGFloat,CGFloat,CGFloat)] = [
                (CGRect(x:0,y:0,width:582,height:34),30,92,0,-10.333333),
                (CGRect(x:584,y:0,width:159,height:32),30,612,0,-9.666667),
                (CGRect(x:745,y:0,width:238,height:54),98,613,-1.666667,-14.333333),
                (CGRect(x:0,y:56,width:636,height:139),28,676,-0.666667,-44.333333),
                (CGRect(x:0,y:197,width:678,height:148),28,736,-0.333333,-47.333333),
                (CGRect(x:0,y:347,width:586,height:52),30,766,0,-13),
                (CGRect(x:588,y:347,width:463,height:160),210,782,-0.666667,-0.666667)]
            for (r,x,y,dx,dy) in pieces { if let p = atlas.cgImage?.cropping(to:r) {
                UIImage(cgImage:p).draw(in:CGRect(x:x+dx,y:y*s+dy,width:r.width/3,height:r.height/3))
            } }
        }
    }
}
