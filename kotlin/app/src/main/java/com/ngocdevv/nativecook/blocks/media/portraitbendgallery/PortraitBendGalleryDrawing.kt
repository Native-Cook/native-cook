package com.ngocdevv.nativecook.blocks.media.portraitbendgallery

import android.content.Context
import android.graphics.*

internal object PortraitBendGalleryDrawing {
    const val mean=0xFF61402D.toInt()
    fun image(c: Context,name: String)=c.assets.open("portraitbendgallery/portraitbendgallery_$name.webp").use { BitmapFactory.decodeStream(it)!! }
    fun bitmap(w: Int,h: Int,d: Float,draw: (Canvas)->Unit): Bitmap {
        val b=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888); val c=Canvas(b); c.scale(d,d); draw(c); return b
    }
    fun copy(context: Context,w: Int,h: Int,d: Float,caption: Int?=null,pressed: Boolean=false): Bitmap = bitmap(w,h,d) { c ->
        val sy=h/d/852
        fun text(value: String,file: String,pt: Float,tracking: Float,grow: Float,x: Float,y: Float,color: Int,center: Boolean=false) {
            val p=Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
                typeface=Typeface.createFromAsset(context.assets,"portraitbendgallery/portraitbendgallery_$file.ttf")
                textSize=pt; isLinearText=true; this.color=color
            }
            val path=Path(); val chars=value.toCharArray()
            val width=p.measureText(value)+tracking*value.length
            for(i in value.indices) {
                val advance=p.getRunAdvance(chars,0,chars.size,0,chars.size,false,i)+tracking*i
                val glyph=Path(); p.getTextPath(value,i,i+1,x+advance-(if(center) width/2 else 0f),y,glyph); path.addPath(glyph)
            }
            // One union before drawing keeps semi-transparent caption edge coverage from accumulating.
            if(grow>0) {
                val stroke=Path(); p.style=Paint.Style.STROKE; p.strokeWidth=grow; p.strokeJoin=Paint.Join.ROUND; p.strokeCap=Paint.Cap.ROUND
                p.getFillPath(path,stroke); path.op(stroke,Path.Op.UNION)
            }
            p.style=Paint.Style.FILL; c.drawPath(path,p)
        }
        if(caption!=null) {
            val k=caption
            text("No. %02d".format(PortraitBendGalleryMotion.numbers[k]),"Inter-SemiBold",12f,3f,0.2518f,30f,612*sy,0xD9FFE6D2.toInt())
            // Calibrated against ref.html at 3x; keep B2's lighter caption ink out of the target.
            text(PortraitBendGalleryMotion.names[k],"InstrumentSerif-Italic",18f,0f,0.3455f,98f,613*sy,0xD9FFE6D2.toInt())
        } else {
            val p=Paint(Paint.ANTI_ALIAS_FLAG)
            p.shader=LinearGradient(0f,540*sy,0f,h/d,intArrayOf(0x00160A07,0xDB160A07.toInt(),0xF5120806.toInt()),floatArrayOf(0f,0.45f,1f),Shader.TileMode.CLAMP)
            c.drawRect(0f,540*sy,w/d,h/d,p); p.shader=null
            text("MUSE · STUDIO 8","Inter-SemiBold",13f,6f,0.2263f,30f,92*sy,0xFFE8A27A.toInt())
            text("Women","DMSerifDisplay-Regular",66f,-2f,0.27f,28f,676*sy,0xFFFCEDE2.toInt())
            text("we shot.","DMSerifDisplay-Regular",66f,-2f,0.27f,28f,736*sy,0xFFFCEDE2.toInt())
            text("48 portraits · drag the arc","Inter-Medium",16f,0f,0.2753f,30f,766*sy,0xFFE0A585.toInt())
            c.save(); if(pressed) c.scale(0.97f,0.97f,286.5f,782*sy+26)
            p.color=if(pressed) Color.rgb((252*0.88).toInt(),(237*0.88).toInt(),(226*0.88).toInt()) else 0xFFFCEDE2.toInt()
            c.drawRoundRect(210f,782*sy,363f,782*sy+52,26f,26f,p)
            text("Open gallery","Inter-SemiBold",17f,0f,0.222f,286.5f,782*sy+32,0xFF24110B.toInt(),true); c.restore()
        }
    }
    fun poster(w: Int,h: Int,d: Float,scene: Bitmap,atlas: Bitmap): Bitmap=bitmap(w,h,d) { c ->
        val sy=h/d/852; val sw=492*h/d/874; val p=Paint(Paint.FILTER_BITMAP_FLAG)
        c.drawBitmap(scene,null,RectF((w/d-sw)/2,0f,(w/d+sw)/2,h/d),p)
        val pieces=arrayOf(
            floatArrayOf(0f,0f,582f,34f,30f,92f,0f,-10.333333f),
            floatArrayOf(584f,0f,159f,32f,30f,612f,0f,-9.666667f),
            floatArrayOf(745f,0f,238f,54f,98f,613f,-1.666667f,-14.333333f),
            floatArrayOf(0f,56f,636f,139f,28f,676f,-0.666667f,-44.333333f),
            floatArrayOf(0f,197f,678f,148f,28f,736f,-0.333333f,-47.333333f),
            floatArrayOf(0f,347f,586f,52f,30f,766f,0f,-13f),
            floatArrayOf(588f,347f,463f,160f,210f,782f,-0.666667f,-0.666667f))
        for(a in pieces) {
            val x=a[4]+a[6]; val y=a[5]*sy+a[7]
            c.drawBitmap(atlas,Rect(a[0].toInt(),a[1].toInt(),(a[0]+a[2]).toInt(),(a[1]+a[3]).toInt()),RectF(x,y,x+a[2]/3,y+a[3]/3),p)
        }
    }
}
