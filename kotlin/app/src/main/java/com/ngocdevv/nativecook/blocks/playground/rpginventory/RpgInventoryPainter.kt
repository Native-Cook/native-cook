package com.ngocdevv.nativecook.blocks.playground.rpginventory

import android.content.Context
import android.graphics.*
import android.os.Build
import androidx.annotation.RequiresApi
import kotlin.math.*

internal class RpgPainter(context: Context) {
    private val assets = context.assets
    private val images = mutableMapOf<String, Bitmap>()
    private val regular = Typeface.createFromAsset(assets,"rpginventory/rpginventory_display-450.ttf")
    private val bold = Typeface.createFromAsset(assets,"rpginventory/rpginventory_display-700.ttf")
    private val icons = Typeface.createFromAsset(assets,"rpginventory/rpginventory_icons.ttf")
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val auraRenderers = mutableMapOf<String,RpgAuraRenderer>()
    private val shaderRenderers = mutableMapOf<String,RpgLiquidRenderer>()
    fun image(name: String) = images.getOrPut(name) { assets.open("rpginventory/rpginventory_$name").use { BitmapFactory.decodeStream(it) } }
    fun art(c:Canvas,name:String,r:RectF,alpha:Float=1f) { paint.shader=null;paint.alpha=(alpha.coerceIn(0f,1f)*255).toInt();c.drawBitmap(image(name),null,r,paint);paint.alpha=255 }
    fun color(s:String) = Color.parseColor(s)
    fun text(c:Canvas,s:String,x:Float,y:Float,size:Float=15f,tint:String="#EAF6FF",heavy:Boolean=false,align:Paint.Align=Paint.Align.CENTER) {
        textPaint.typeface=if(heavy)bold else regular;textPaint.textSize=size;textPaint.color=color(tint);textPaint.textAlign=align
        val fm=textPaint.fontMetrics;c.drawText(s,x,y-(fm.ascent+fm.descent)/2,textPaint)
    }
    fun glyph(c:Canvas,s:String,x:Float,y:Float,size:Float=18f) { textPaint.typeface=icons;textPaint.textSize=size;textPaint.color=color("#EAF6FF");textPaint.textAlign=Paint.Align.CENTER;val fm=textPaint.fontMetrics;c.drawText(s,x,y-(fm.ascent+fm.descent)/2,textPaint) }
    fun fill(c:Canvas,r:RectF,colors:List<String>,radius:Float=0f,stroke:String?=null) {
        paint.alpha=255;paint.shader=LinearGradient(r.centerX(),r.top,r.centerX(),r.bottom,colors.map(::color).toIntArray(),null,Shader.TileMode.CLAMP);paint.style=Paint.Style.FILL;c.drawRoundRect(r,radius,radius,paint);paint.shader=null
        if(stroke!=null){paint.color=color(stroke);paint.style=Paint.Style.STROKE;paint.strokeWidth=1f;c.drawRoundRect(r,radius,radius,paint);paint.style=Paint.Style.FILL}
    }
    fun glow(c:Canvas,x:Float,y:Float,r:Float,tint:String,alpha:Float=.35f) { paint.alpha=255;paint.shader=RadialGradient(x,y,r,intArrayOf((color(tint) and 0xFFFFFF) or ((alpha*255).toInt() shl 24),Color.TRANSPARENT),null,Shader.TileMode.CLAMP);c.drawCircle(x,y,r,paint);paint.shader=null }
    fun burst(c:Canvas,x:Float,y:Float,age:Float,tint:String,strength:Float) {
        if(age<0f || age>1f)return
        val life=1-age
        glow(c,x,y,12+age*80,tint,life*strength*.35f)
        paint.shader=null;paint.style=Paint.Style.STROKE;paint.strokeWidth=1.2f*life;paint.color=(color(tint) and 0xFFFFFF) or ((life*100).toInt() shl 24)
        c.drawCircle(x,y,(1-(1-age).pow(3))*strength*100,paint);paint.style=Paint.Style.FILL
        for(i in 0..23){val a=i*2.399963f;val speed=25+(i*17%43);val distance=(1-exp(-age*4))*speed*strength;val px=x+cos(a)*distance;val py=y+sin(a)*distance+age*age*8
            paint.color=(color(tint) and 0xFFFFFF) or ((life*life*220).toInt() shl 24);c.drawCircle(px,py,(1+i%3)*life*.6f,paint)
        }
    }
    fun line(c:Canvas,x:Float,y:Float,x2:Float,y2:Float,tint:String,width:Float=1f){paint.shader=null;paint.color=color(tint);paint.strokeWidth=width;c.drawLine(x,y,x2,y2,paint)}
    fun button(c:Canvas,r:RectF,label:String,tone:String="azure",size:Float=15f) {
        val colors=when(tone){"ember"->listOf("#FF8452","#F04A30","#C92B20");"steel"->listOf("#627F94","#475F72");else->listOf("#5CCBFF","#2EA8FF","#1A84E4")}
        fill(c,r,colors,minOf(14f,r.height()/2));text(c,label,r.centerX(),r.centerY(),size,"#FFFFFF",true)
    }
    fun iconButton(c:Canvas,x:Float,y:Float,glyph:String,boxed:Boolean=true) {if(boxed)fill(c,rpgRect(x+2,y+2,40f,40f),listOf("#0F2232","#0A1824"),20f,"#11283A");glyph(c,glyph,x+22,y+22,if(boxed)17f else 22f)}
    fun panel(c:Canvas,r:RectF,tabWidth:Float=150f,tab:Float=23f,radius:Float=18f) {
        val p=Path();val left=r.left;val right=r.right;val edge=r.top+tab;val cx=r.centerX();val half=tabWidth/2;val sh=minOf(14f,tab*.85f);val sl=minOf(tab*.32f,half*.3f);val cr=minOf(9f,tab*.45f)
        p.moveTo(left+radius,edge);p.lineTo(cx-half-sh,edge);p.quadTo(cx-half,edge,cx-half+sl*.45f,edge-tab*.45f);p.lineTo(cx-half+sl-sl*cr/tab,r.top+cr);p.quadTo(cx-half+sl,r.top,cx-half+sl+cr,r.top);p.lineTo(cx+half-sl-cr,r.top);p.quadTo(cx+half-sl,r.top,cx+half-sl+sl*cr/tab,r.top+cr);p.lineTo(cx+half-sl*.45f,edge-tab*.45f);p.quadTo(cx+half,edge,cx+half+sh,edge);p.lineTo(right-radius,edge);p.quadTo(right,edge,right,edge+radius);p.lineTo(right,r.bottom-radius);p.quadTo(right,r.bottom,right-radius,r.bottom);p.lineTo(left+radius,r.bottom);p.quadTo(left,r.bottom,left,r.bottom-radius);p.lineTo(left,edge+radius);p.quadTo(left,edge,left+radius,edge);p.close()
        paint.shader=LinearGradient(0f,r.top,0f,r.bottom,color("#10273A"),color("#0A1824"),Shader.TileMode.CLAMP);c.drawPath(p,paint);paint.shader=null;paint.style=Paint.Style.STROKE;paint.strokeWidth=1f;paint.color=color("#1B3E57");c.drawPath(p,paint);paint.style=Paint.Style.FILL
    }
    fun bowl(c:Canvas,l:RpgLayout,inventory:Boolean) { val dep=l.top+if(inventory)78 else 53;val bw=if(inventory)254f else 262f;val p=Path();p.moveTo(0f,0f);p.lineTo(l.w,0f);p.lineTo(l.w,-8f);p.lineTo(l.w/2+bw/2+24,-8f);p.cubicTo(l.w/2+bw/2-8,dep,l.w/2+bw/2-35,dep,l.w/2+bw/2-64,dep);p.lineTo(l.w/2-bw/2+64,dep);p.cubicTo(l.w/2-bw/2+35,dep,l.w/2-bw/2+8,dep,l.w/2-bw/2-24,-8f);p.lineTo(0f,-8f);p.close();paint.shader=LinearGradient(0f,0f,0f,dep,color("#0A1825"),color("#112739"),Shader.TileMode.CLAMP);c.drawPath(p,paint);paint.shader=null }
    fun backdrop(c:Canvas,l:RpgLayout,time:Float,calm:Boolean) {
        val b=image("backdrop.jpg");val s=max(l.w/b.width,l.h/b.height);art(c,"backdrop.jpg",rpgRect((l.w-b.width*s)/2,(l.h-b.height*s)/2,b.width*s,b.height*s))
        paint.shader=LinearGradient(0f,0f,0f,l.h,intArrayOf(0xD0050F18.toInt(),0x9A050F18.toInt(),0x30050F18,0x00050F18),floatArrayOf(0f,.42f,.75f,1f),Shader.TileMode.CLAMP);c.drawRect(0f,0f,l.w,l.h,paint);paint.shader=null
        if(!calm) for(i in 0..28){val x=((i*83.27f)%l.w+sin(time*.4+i)*8).toFloat();val y=((i*131.43f-time*(3+i%4))%l.h+l.h)%l.h;paint.color=Color.argb((22+18*sin(time+i)).toInt().coerceIn(0,255),127,200,255);c.drawCircle(x,y,if(i%4==0)1.4f else .7f,paint)}
    }
    fun aura(c:Canvas,r:RectF,kind:String,t:Float,intensity:Float,flare:Float=0f,a:String="#2E8FE0",b:String="#8AD6FF",radius:Float=17f):Boolean {
        if(Build.VERSION.SDK_INT<33)return false
        auraRenderers.getOrPut(kind){RpgAuraRenderer(kind)}.draw(c,r,t,intensity,flare,a,b,radius)
        return true
    }
    fun potion(c:Canvas,p:RpgPotion,r:RectF,time:Float,slosh:Float=0f,aura:Float=.65f,calm:Boolean=false) {
        val fit=min(r.width()/640f,r.height()/768f)*.9f;val ox=r.centerX()-320*fit;val oy=r.centerY()-384*fit;val b=rpgBottleMeta.getValue(p.kind)
        glow(c,r.centerX(),oy+(b.full+b.empty)*384*fit,max(4f,r.width()*.48f),p.tint,aura*.28f)
        c.save();c.translate(ox,oy);c.scale(fit,fit)
        val base=(b.empty+(b.full-b.empty)*p.fill)*768f;val left=b.left*640;val span=(b.right-b.left)*640;val center=320f;val width=min(639f,left+span*1.25f)-max(1f,left-span*.25f);val x0=max(1f,left-span*.25f)
        val body=Path();val lens=Path();val rim=Path();val points=Array(36){i->val x=x0+width*i/35f;val y=base+(x-center)*slosh*.08f+(if(calm)0f else (sin(time*1.9f+i*.45f)*2.2f+sin(time*1.1f-i*.3f)*1.6f));PointF(x,y)}
        points.forEachIndexed{i,v->if(i==0){body.moveTo(v.x,v.y);lens.moveTo(v.x,v.y);rim.moveTo(v.x,v.y)}else{body.lineTo(v.x,v.y);lens.lineTo(v.x,v.y);rim.lineTo(v.x,v.y)}};body.lineTo(x0+width,768f);body.lineTo(x0,768f);body.close()
        for(i in 35 downTo 0){val u=i/35f*2-1;val v=points[i];lens.lineTo(v.x,v.y-span*.09f*sqrt(max(0f,1-u*u*.45f)))};lens.close()
        val mask=image("${p.kind}-mask.png");c.saveLayer(0f,0f,640f,768f,null)
        if(Build.VERSION.SDK_INT>=33){shaderRenderers.getOrPut(p.id){RpgLiquidRenderer(mask)}.draw(c,body,lens,p,b,base,if(calm)0f else time,slosh)}else{
            paint.shader=LinearGradient(0f,base-span*.09f,0f,b.empty*768+20,intArrayOf(color(p.tint),color(p.base),color("#210D34")),null,Shader.TileMode.CLAMP);c.drawPath(body,paint);paint.shader=null;paint.color=color(p.tint);c.drawPath(lens,paint)
        }
        paint.shader=null;paint.color=Color.argb(180,245,245,255);paint.style=Paint.Style.STROKE;paint.strokeWidth=2.6f;c.drawPath(rim,paint);paint.style=Paint.Style.FILL
        if(!calm)for(i in 0..6){val rise=((time*(16+i*2)+i*37)%max(40f,b.empty*768-base));val bx=center+sin(i*9.3f)*span*.27f+sin(time*2.6f+i)*5;val by=b.empty*768-rise;paint.color=Color.argb(95,255,255,255);paint.style=Paint.Style.STROKE;paint.strokeWidth=1.2f;c.drawCircle(bx,by,2f+i%3,paint);paint.style=Paint.Style.FILL}
        paint.alpha=255;paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.DST_IN);c.drawBitmap(mask,null,rpgRect(0f,0f,640f,768f),paint);paint.xfermode=null;c.restore()
        if(Build.VERSION.SDK_INT>=33)shaderRenderers.getValue(p.id).glass(c,b,base,slosh)
        art(c,"${p.kind}-glass.png",rpgRect(0f,0f,640f,768f));c.restore()
    }
}

@RequiresApi(33)
internal class RpgLiquidRenderer(mask: Bitmap) {
    private val body=RuntimeShader(RpgShaders.liquid)
    private val lens=RuntimeShader(RpgShaders.liquid)
    private val glass=RuntimeShader(RpgShaders.glass)
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    init { val child=BitmapShader(mask,Shader.TileMode.CLAMP,Shader.TileMode.CLAMP);listOf(body,lens,glass).forEach{it.setInputShader("mask",child)} }
    fun draw(c:Canvas,b:Path,l:Path,p:RpgPotion,m:RpgBottleMeta,base:Float,t:Float,slosh:Float) {
        listOf(body,lens).forEachIndexed{i,s->
            s.setFloatUniform("uTime",t);s.setColorUniform("uTop",Color.parseColor(p.tint));s.setColorUniform("uBase",Color.parseColor(p.base));s.setFloatUniform("uSurf",320f,base,slosh*.08f,(m.right-m.left)*640);s.setFloatUniform("uFloor",m.empty*768);s.setFloatUniform("uEnergy",abs(slosh).coerceAtMost(1f),rpgPotions.indexOf(p)/5f);s.setFloatUniform("uGlow",1f);s.setFloatUniform("uLens",i.toFloat())
            paint.shader=s;c.drawPath(if(i==0)b else l,paint)
        };paint.shader=null
    }
    fun glass(c:Canvas,m:RpgBottleMeta,base:Float,slosh:Float){glass.setFloatUniform("uSurf",320f,base,slosh*.08f,(m.right-m.left)*640);glass.setFloatUniform("uTopY",m.top*768);paint.shader=glass;c.drawRect(0f,0f,640f,768f,paint);paint.shader=null}
}

@RequiresApi(33)
internal class RpgAuraRenderer(private val kind:String) {
    private val shader=RuntimeShader(when(kind){"seal"->RpgShaders.seal;"haze"->RpgShaders.haze;else->RpgShaders.sheen})
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    fun draw(c:Canvas,r:RectF,t:Float,intensity:Float,flare:Float,a:String,b:String,radius:Float){
        shader.setFloatUniform("uSize",r.width(),r.height(),.33f);shader.setFloatUniform("uTime",t);shader.setFloatUniform("uI",intensity,flare);shader.setColorUniform("uA",Color.parseColor(a));shader.setColorUniform("uB",Color.parseColor(b));shader.setFloatUniform("uRadius",radius);shader.setFloatUniform("uParams",3.6f,0f,0f,0f)
        paint.shader=shader;paint.blendMode=if(kind=="haze")BlendMode.SRC_OVER else BlendMode.PLUS
        c.save();c.translate(r.left,r.top);c.drawRect(0f,0f,r.width(),r.height(),paint);c.restore();paint.shader=null
    }
}
