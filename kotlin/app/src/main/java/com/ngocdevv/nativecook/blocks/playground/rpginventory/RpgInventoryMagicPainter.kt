package com.ngocdevv.nativecook.blocks.playground.rpginventory

import android.graphics.*
import kotlin.math.*

/** Literal MagicCanvasView draw order, additive gradients, ray wedges and lens sparks. */
internal class RpgInventoryMagicPainter {
    private val p=Paint(Paint.ANTI_ALIAS_FLAG)
    private val add=PorterDuffXfermode(PorterDuff.Mode.ADD)
    private val erase=PorterDuffXfermode(PorterDuff.Mode.DST_OUT)
    private val blur4=BlurMaskFilter(4f,BlurMaskFilter.Blur.NORMAL)
    private val blur6=BlurMaskFilter(6f,BlurMaskFilter.Blur.NORMAL)
    private fun color(rgb:FloatArray,alpha:Float,white:Float=0f)=Color.argb((alpha.coerceIn(0f,1f)*255).roundToInt(),((rgb[0]+(1-rgb[0])*white).coerceIn(0f,1f)*255).roundToInt(),((rgb[1]+(1-rgb[1])*white).coerceIn(0f,1f)*255).roundToInt(),((rgb[2]+(1-rgb[2])*white).coerceIn(0f,1f)*255).roundToInt())
    private fun reset(){p.shader=null;p.maskFilter=null;p.style=Paint.Style.FILL;p.strokeCap=Paint.Cap.BUTT;p.alpha=255;p.xfermode=add}
    private fun radial(c:Canvas,x:Float,y:Float,r:Float,colors:IntArray,stops:FloatArray?=null){if(r<=0)return;reset();p.shader=RadialGradient(x,y,r,colors,stops,Shader.TileMode.CLAMP);c.drawCircle(x,y,r,p)}
    private fun spike(x:Float,y:Float,len:Float,thick:Float)=Path().apply{moveTo(x,y-len);quadTo(x,y,x+thick,y);quadTo(x,y,x,y+len);quadTo(x,y,x-thick,y);quadTo(x,y,x,y-len);close()}
    fun draw(c:Canvas,s:RpgMagicState,options:RpgMagicOptions,rays:Float,fade:Boolean){
        val width=options.width;val height=options.height;val ox=width*options.originX;val oy=height*options.originY;val reach=options.reach
        val t=if(options.calm)0f else s.time;val tint=s.color;val intensity=s.intensity
        val saved=c.save();c.clipRect(0f,0f,width,height);c.saveLayer(0f,0f,width,height,null)
        if(intensity>.01f){
            radial(c,ox,oy,reach,intArrayOf(color(tint,.7f*intensity,.6f),color(tint,.28f*intensity),color(tint,0f)),floatArrayOf(0f,.35f,1f))
            if(rays>.01f)for(i in 0 until 12){
                val a=i*.5236f+t*.06f*(if(i%2==1)1f else -1f);val spread=.035f+.025f*sin(t*.9f+i*1.7f);val len=reach*(1+.4f*sin(t*.6f+i*2.3f))
                val wedge=Path().apply{moveTo(ox,oy);lineTo(ox+cos(a-spread)*len,oy+sin(a-spread)*len);lineTo(ox+cos(a+spread)*len,oy+sin(a+spread)*len);close()}
                reset();p.shader=RadialGradient(ox,oy,reach*1.5f,intArrayOf(color(tint,.5f*intensity,.7f),color(tint,0f)),null,Shader.TileMode.CLAMP);p.maskFilter=blur4;p.alpha=((.45f+.35f*sin(t*1.3f+i*.9f))*rays*255).roundToInt().coerceIn(0,255);c.drawPath(wedge,p)
            }
        }
        for(ring in s.rings){
            if(ring.age<0)continue
            val life=ring.age/ring.life;val radius=ring.radius*(1-(1-life).pow(3));val alpha=(1-life).pow(1.6f)
            if(life<.35f){val f=1-life/.35f;radial(c,ring.x,ring.y,ring.radius*.55f,intArrayOf(color(tint,.85f*f,.7f),color(tint,.3f*f),color(tint,0f)),floatArrayOf(0f,.4f,1f))}
            reset();p.style=Paint.Style.STROKE;p.strokeWidth=10*(1-life)+2;p.color=color(tint,.55f*alpha);p.maskFilter=blur6;c.drawCircle(ring.x,ring.y,radius,p)
            reset();p.style=Paint.Style.STROKE;p.strokeWidth=2.2f*(1-life)+.6f;p.color=color(tint,.9f*alpha,.65f);c.drawCircle(ring.x,ring.y,radius,p)
        }
        for(spark in s.sparks){
            val life=spark.age/spark.life;var alpha=sin(life*PI.toFloat())
            if(spark.kind==2){val twinkle=.55f+.45f*sin(t*2.4f+spark.spin*3);radial(c,spark.x,spark.y,spark.size*3,intArrayOf(color(tint,.5f*alpha*twinkle,.5f),color(tint,0f)));continue}
            if(spark.kind==0){reset();p.color=color(tint,.7f*alpha,.6f);c.drawCircle(spark.x,spark.y,spark.size,p);continue}
            alpha*=if(spark.vx==0f).72f+.28f*sin(t*17+spark.spin*7)else 1f
            val radius=spark.size*(.4f+.6f*alpha);val speed=hypot(spark.vx,spark.vy)
            if(speed>60){val trail=min(speed*.045f,18f);val tx=spark.x-spark.vx/speed*trail;val ty=spark.y-spark.vy/speed*trail
                reset();p.style=Paint.Style.STROKE;p.strokeCap=Paint.Cap.ROUND;p.strokeWidth=radius*.7f;p.shader=LinearGradient(tx,ty,spark.x,spark.y,intArrayOf(color(tint,0f),color(tint,.8f*alpha,.6f)),null,Shader.TileMode.CLAMP);c.drawLine(tx,ty,spark.x,spark.y,p)
            }
            radial(c,spark.x,spark.y,radius*2.6f,intArrayOf(color(tint,.45f*alpha),color(tint,0f)))
            c.save();c.rotate(spark.spin*30+life*50,spark.x,spark.y);reset();p.color=color(tint,alpha,.75f);c.drawPath(spike(spark.x,spark.y,radius*2.1f,radius*1.5f),p)
            c.rotate(45f,spark.x,spark.y);reset();p.color=color(tint,.55f*alpha,.5f);c.drawPath(spike(spark.x,spark.y,radius*.95f,radius*.8f),p)
            radial(c,spark.x,spark.y,radius*.6f,intArrayOf(Color.argb((alpha*255).roundToInt().coerceIn(0,255),255,255,255),Color.TRANSPARENT));c.restore()
        }
        if(fade&&width>28&&height>28){
            fun edge(x0:Float,y0:Float,x1:Float,y1:Float,x:Float,y:Float,w:Float,h:Float){reset();p.xfermode=erase;p.shader=LinearGradient(x0,y0,x1,y1,Color.BLACK,Color.TRANSPARENT,Shader.TileMode.CLAMP);c.drawRect(x,y,x+w,y+h,p)}
            edge(0f,0f,0f,14f,0f,0f,width,14f);edge(0f,height,0f,height-14,0f,height-14,width,14f);edge(0f,0f,14f,0f,0f,0f,14f,height);edge(width,0f,width-14,0f,width-14,0f,14f,height)
        }
        c.restoreToCount(saved);reset();p.xfermode=null
    }
}
