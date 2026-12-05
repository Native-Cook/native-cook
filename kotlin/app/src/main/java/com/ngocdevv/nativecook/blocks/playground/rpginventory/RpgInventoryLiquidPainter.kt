package com.ngocdevv.nativecook.blocks.playground.rpginventory

import android.graphics.*
import android.os.Build
import kotlin.math.*

/** Native body/lens/rim, masked beads and pop rings, thick glass and window glints. */
internal class RpgInventoryLiquidPainter(private val host:RpgPainter) {
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val renderers=mutableMapOf<String,RpgLiquidRenderer>()
    private var aura:RuntimeShader?=null
    private fun color(rgb:Int,alpha:Float,white:Float=0f)=Color.argb((alpha.coerceIn(0f,1f)*255).roundToInt(),(Color.red(rgb)+(255-Color.red(rgb))*white).roundToInt(),(Color.green(rgb)+(255-Color.green(rgb))*white).roundToInt(),(Color.blue(rgb)+(255-Color.blue(rgb))*white).roundToInt())
    private fun radial(c:Canvas,x:Float,y:Float,r:Float,colors:IntArray,stops:FloatArray?=null){if(r<=0)return;paint.shader=RadialGradient(x,y,r,colors,stops,Shader.TileMode.CLAMP);paint.alpha=255;paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.ADD);paint.style=Paint.Style.FILL;c.drawCircle(x,y,r,paint);paint.shader=null;paint.xfermode=null}
    fun draw(c:Canvas,p:RpgPotion,r:RectF,s:RpgLiquidState,beads:List<RpgBead>,live:Boolean,calm:Boolean){
        val m=rpgBottleMeta.getValue(p.kind);val fit=min(r.width()/640,r.height()/768)*.9f;val ox=(r.width()-640*fit)/2;val oy=(r.height()-768*fit)/2;val span=(m.right-m.left)*640;val cx=(m.left+m.right)*320;val rx=span/2*fit;val ry=(m.empty-m.full)*384*fit
        c.save();c.translate(r.left,r.top)
        if(Build.VERSION.SDK_INT>=33&&(s.aura>.01f||s.glow>.01f)){
            val shader=aura?:RuntimeShader(RpgShaders.potionAura).also{aura=it}
            shader.setFloatUniform("uSize",r.width(),r.height(),1f/3);shader.setFloatUniform("uBody",cx*fit+ox,(m.full+m.empty)*384*fit+oy,max(rx,ry*.8f),max(ry,rx*.8f));shader.setFloatUniform("uFloor",cx*fit+ox,(m.empty*768+18)*fit+oy,rx);shader.setFloatUniform("uI",s.aura,s.glow,if(live&&!calm)s.time else 0f,.37f);shader.setColorUniform("uTop",Color.parseColor(p.tint));shader.setColorUniform("uBase",Color.parseColor(p.base));paint.alpha=255;paint.shader=shader;c.drawRect(0f,0f,r.width(),r.height(),paint);paint.shader=null
        }
        c.translate(ox,oy);c.scale(fit,fit)
        val base=(m.empty+(m.full-m.empty)*s.level)*768;val left=m.left*640;val x0=max(left-span*.25f,1f);val width=min(m.right*640+span*.25f,639f)-x0
        val points=Array(36){i->val x=x0+width*i/35;val idle=if(live&&!calm)sin(s.time*1.9f+i*.45f)*2.2f+sin(s.time*1.1f-i*.3f)*1.6f else 0f;PointF(x,(base+(x-cx)*tan(s.tilt)+s.heights[i]+idle).coerceIn(8f,760f))}
        val body=Path();val lens=Path();val rim=Path();for(i in points.indices){val v=points[i];if(i==0){body.moveTo(v.x,v.y);lens.moveTo(v.x,v.y);rim.moveTo(v.x,v.y)}else{body.lineTo(v.x,v.y);lens.lineTo(v.x,v.y);rim.lineTo(v.x,v.y)}}
        body.lineTo(x0+width,768f);body.lineTo(x0,768f);body.close();for(i in 35 downTo 0){val u=i/35f*2-1;lens.lineTo(points[i].x,points[i].y-span*.09f*sqrt(max(0f,1-u*u*.45f)))};lens.close()
        val mask=host.image("${p.kind}-mask.png");c.saveLayer(0f,0f,640f,768f,null)
        if(Build.VERSION.SDK_INT>=33)renderers.getOrPut(p.id){RpgLiquidRenderer(mask)}.draw(c,body,lens,p,m,base,if(live&&!calm)s.time else 0f,s.tilt,min(1f,abs(s.tiltSpeed)*.5f+abs(s.tilt)*1.5f),s.glow)else{paint.shader=LinearGradient(0f,base,0f,m.empty*768,intArrayOf(Color.parseColor(p.tint),Color.parseColor(p.base)),null,Shader.TileMode.CLAMP);c.drawPath(body,paint);paint.shader=null;paint.color=Color.parseColor(p.tint);c.drawPath(lens,paint)}
        val top=Color.parseColor(p.tint)
        for(b in beads){val x=b.x;val y=b.y;val radius=b.radius;if(radius<.5f)continue
            radial(c,x,y,radius,intArrayOf(color(top,.04f,.6f),color(top,.1f,.6f),Color.argb(107,255,255,255),Color.TRANSPARENT),floatArrayOf(0f,.6f,.86f,1f));radial(c,x,y+radius*.42f,radius*.55f,intArrayOf(color(top,.3f,.7f),color(top,0f,.7f)));radial(c,x-radius*.36f,y-radius*.38f,radius*.34f,intArrayOf(Color.argb(242,255,255,255),Color.TRANSPARENT))
        }
        for(pop in s.pops){val e=1-(1-pop.t).pow(2);paint.shader=null;paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.ADD);paint.color=color(top,.42f*(1-pop.t).pow(2),.6f);paint.style=Paint.Style.STROKE;paint.strokeWidth=1.8f*(1-pop.t)+.5f;c.save();c.translate(pop.x,pop.y);c.scale(1f,.4f);c.drawCircle(0f,0f,pop.r*(1+2.2f*e),paint);c.restore();paint.xfermode=null}
        paint.shader=null;paint.style=Paint.Style.STROKE;paint.strokeWidth=2.6f;paint.color=color(top,.8f,1-(1-.42f)*(1-.55f));c.drawPath(rim,paint);paint.style=Paint.Style.FILL
        paint.alpha=255;paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.DST_IN);c.drawBitmap(mask,null,rpgRect(0f,0f,640f,768f),paint);paint.xfermode=null;c.restore()
        if(Build.VERSION.SDK_INT>=33)renderers.getValue(p.id).glass(c,m,base,s.tilt)
        host.art(c,"${p.kind}-glass.png",rpgRect(0f,0f,640f,768f))
        for(g in s.glints){val life=g.t/.9f;val a=sin(life*PI.toFloat());val size=28*a;val x=left+g.x*span;val y=(m.full+(m.empty-m.full)*g.y)*768
            val star=Path().apply{moveTo(x,y-size);quadTo(x,y,x+size*.3f,y);quadTo(x,y,x,y+size);quadTo(x,y,x-size*.3f,y);quadTo(x,y,x,y-size);close()};paint.shader=null;paint.color=Color.argb((.9f*a*255).roundToInt().coerceIn(0,255),255,255,255);paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.ADD);c.save();c.rotate(life*40,x,y);c.drawPath(star,paint);c.restore();paint.xfermode=null
        }
        c.restore();paint.shader=null;paint.xfermode=null;paint.alpha=255
    }
}
