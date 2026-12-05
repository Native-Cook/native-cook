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
    private val textPaint = android.text.TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val auraRenderers = mutableMapOf<String,RpgAuraRenderer>()
    private var meterRenderer:RpgMeterRenderer?=null
    val effects=RpgInventoryNativeEffects()
    private val magicPainter=RpgInventoryMagicPainter()
    private val liquidPainter by lazy { RpgInventoryLiquidPainter(this) }
    fun magic(c:Canvas,key:String,r:RectF,intensity:Float,dust:Float,tint:String,ox:Float=.5f,oy:Float=.3f,reach:Float=180f,sparkle:Float=1f,rays:Float=1f){
        val state=effects.magic(key,r.width(),r.height(),intensity,dust,tint,ox,oy,reach,sparkle,rays)
        c.save();c.translate(r.left,r.top);magicPainter.draw(c,state,effects.magicOptions(key),rays,r.width()<402f-1||r.height()<rpgScreenHeight-1);c.restore()
    }
    var rpgScreenHeight=874f
    fun image(name: String) = images.getOrPut(name) { assets.open("rpginventory/rpginventory_$name").use { BitmapFactory.decodeStream(it) } }
    fun art(c:Canvas,name:String,r:RectF,alpha:Float=1f) { paint.shader=null;paint.alpha=(alpha.coerceIn(0f,1f)*255).toInt();c.drawBitmap(image(name),null,r,paint);paint.alpha=255 }
    fun color(s:String) = Color.parseColor(s)
    fun textWidth(value:String,size:Float,heavy:Boolean=false):Float { textPaint.typeface=if(heavy)bold else regular;textPaint.textSize=size;return ceil(textPaint.measureText(value)) }
    fun odometer(c:Canvas,value:String,x:Float,y:Float,size:Float,tint:String="#EAF6FF") {
        val widths=value.map{if(it in '0'..'9')round(size*.62f) else textWidth(it.toString(),size,true)}
        var left=x-widths.sum()/2
        value.forEachIndexed{i,char->text(c,char.toString(),left+widths[i]/2,y,size,tint,true);left+=widths[i]}
    }
    fun paragraph(c:Canvas,value:String,r:RectF,size:Float,tint:String="#EAF6FF",heavy:Boolean=false,maxLines:Int=2) {
        textPaint.typeface=if(heavy)bold else regular;textPaint.textSize=size;textPaint.color=color(tint);textPaint.textAlign=Paint.Align.LEFT
        val layout=android.text.StaticLayout.Builder.obtain(value,0,value.length,textPaint,r.width().roundToInt()).setAlignment(android.text.Layout.Alignment.ALIGN_CENTER).setIncludePad(false).setMaxLines(maxLines).build()
        c.save();c.translate(r.left,r.top);layout.draw(c);c.restore()
    }
    fun quote(c:Canvas,r:RectF) {
        val rows=mutableListOf(mutableListOf<String>());val widths=mutableListOf(0f)
        "“The magical seal hums beneath your hand. It could be broken — but at a cost.”".split(' ').forEach{word->
            val width=textWidth(word,16f);val gap=if(rows.last().isEmpty())0f else 4f
            if(widths.last()+gap+width>r.width()&&rows.last().isNotEmpty()){rows.add(mutableListOf());widths.add(0f)}
            widths[widths.lastIndex]+=width+if(rows.last().isEmpty())0f else 4f;rows.last().add(word)
        }
        val line=textPaint.fontSpacing
        rows.forEachIndexed{i,words->var x=r.centerX()-widths[i]/2;val y=r.centerY()+(i-(rows.size-1)/2f)*line
            words.forEach{word->text(c,word,x,y,16f,"#E3EEF6",align=Paint.Align.LEFT);x+=textWidth(word,16f)+4f}}
    }
    fun text(c:Canvas,s:String,x:Float,y:Float,size:Float=15f,tint:String="#EAF6FF",heavy:Boolean=false,align:Paint.Align=Paint.Align.CENTER) {
        textPaint.typeface=if(heavy)bold else regular;textPaint.textSize=size;textPaint.color=color(tint);textPaint.textAlign=align
        val fm=textPaint.fontMetrics;c.drawText(s,x,y-(fm.ascent+fm.descent)/2,textPaint)
    }
    fun glyph(c:Canvas,s:String,x:Float,y:Float,size:Float=18f) { textPaint.typeface=icons;textPaint.textSize=size;textPaint.color=color("#EAF6FF");textPaint.textAlign=Paint.Align.CENTER;val fm=textPaint.fontMetrics;c.drawText(s,x,y-(fm.ascent+fm.descent)/2,textPaint) }
    fun fill(c:Canvas,r:RectF,colors:List<String>,radius:Float=0f,stroke:String?=null,positions:FloatArray?=null,diagonal:Boolean=false) {
        val sx=if(diagonal)r.left+r.width()*.3f else r.centerX();val projection=if(diagonal)1.16f/(.16f/(r.width()*r.width())+1f/(r.height()*r.height())) else 0f
        val ex=if(diagonal)sx+.4f/r.width()*projection else r.centerX();val ey=if(diagonal)r.top+projection/r.height() else r.bottom
        paint.alpha=255;paint.shader=LinearGradient(sx,r.top,ex,ey,colors.map(::color).toIntArray(),positions,Shader.TileMode.CLAMP);paint.style=Paint.Style.FILL;c.drawRoundRect(r,radius,radius,paint);paint.shader=null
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
    fun button(c:Canvas,r:RectF,label:String,tone:String="azure",size:Float=15f,icon:String?=null) {
        val colors=when(tone){"ember"->listOf("#FF8452","#F04A30","#C92B20");"steel"->listOf("#627F94","#475F72");else->listOf("#5CCBFF","#2EA8FF","#1A84E4")}
        fill(c,r,colors,minOf(14f,r.height()/2),diagonal=tone!="steel")
        if(icon==null)text(c,label,r.centerX(),r.centerY(),size,"#FFFFFF",true)else{
            textPaint.typeface=icons;textPaint.textSize=size+1;val iconWidth=textPaint.measureText(icon)
            val left=r.centerX()-(iconWidth+7+textWidth(label,size,true))/2
            glyph(c,icon,left+iconWidth/2,r.centerY(),size+1);text(c,label,left+iconWidth+7,r.centerY(),size,"#FFFFFF",true,Paint.Align.LEFT)
        }
    }
    fun iconButton(c:Canvas,x:Float,y:Float,glyph:String,boxed:Boolean=true) {if(boxed)fill(c,rpgRect(x+2,y+2,40f,40f),listOf("#0F2232","#0A1824"),20f,"#11283A");glyph(c,glyph,x+22,y+22,if(boxed)17f else 22f)}
    fun meter(c:Canvas,bar:RectF,value:Float,growth:Float,time:Float,flash:Float,glint:Float,gainAge:Float,calm:Boolean,gainValue:(Float)->Float) {
        val pad=22f;val inset=(bar.height()*.14f).coerceIn(2f,4f);val view=RectF(bar).apply{this.inset(-pad,-pad)}
        c.save();c.translate(view.left,view.top);c.clipRect(0f,0f,view.width(),view.height());c.saveLayer(0f,0f,view.width(),view.height(),null)
        if(Build.VERSION.SDK_INT>=33){val renderer=meterRenderer?:RpgMeterRenderer().also{meterRenderer=it};renderer.draw(c,view.width(),view.height(),inset,value,growth,time,flash,glint,calm)}else{
            val track=rpgRect(pad,pad,bar.width(),bar.height());fill(c,track,listOf("#081B2A","#102736"),bar.height()/2,"#17384F")
            val fh=bar.height()-2*inset;val fw=max(fh,(bar.width()-2*inset)*value);val r=rpgRect(pad+inset,pad+inset,fw,fh)
            fill(c,r,listOf("#2298E8","#0479D8"),fh/2)
            c.save();val clip=Path().apply{addRoundRect(r,fh/2,fh/2,Path.Direction.CW)};c.clipPath(clip)
            paint.shader=null;paint.color=Color.argb(100,42,166,236)
            for(i in -2..(bar.width()/24+3).toInt()){val x=pad+i*24+if(calm)0f else (time*22)%24;val stripe=Path().apply{moveTo(x,pad+inset);lineTo(x+12,pad+inset);lineTo(x+12-fh*.9f,pad+inset+fh);lineTo(x-fh*.9f,pad+inset+fh);close()};c.drawPath(stripe,paint)}
            paint.shader=LinearGradient(0f,r.top,0f,r.bottom,intArrayOf(Color.argb(56,255,255,255),Color.TRANSPARENT),null,Shader.TileMode.CLAMP);paint.alpha=255;c.drawRect(r,paint);paint.shader=null;c.restore()
        }
        if(!calm&&gainAge>=0&&gainAge<1.1f){for(i in 0..23){
            val born=.035f+i*.018f;val age=gainAge-born;val r1=((i*971+671)%1000)/1000f;val r2=((i*619+919)%1000)/1000f;val life=.28f+r2*.3f
            if(age<0||age>=life)continue
            val decay=exp(-3*age);val travel=(1-decay)/3;val vx0=70+r2*130;val vy0=(r1-.5f)*170;val sz=.8f+r1*1.2f
            val fw=max(bar.height()-2*inset,(bar.width()-2*inset)*gainValue(born));val x=pad+inset+fw+1+vx0*travel;val y=pad+inset+r1*(bar.height()-2*inset)+vy0*travel+70f/3*(age-travel)
            val vx=vx0*decay;val vy=vy0*decay+70f/3*(1-decay);val speed=sqrt(vx*vx+vy*vy);val trail=(speed*.06f).coerceIn(sz,14f);val tx=x-vx/max(speed,.01f)*trail;val ty=y-vy/max(speed,.01f)*trail
            val f=age/life;val a=sin(f*PI.toFloat())*(1-f*.4f)
            paint.alpha=255;paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.ADD);paint.style=Paint.Style.STROKE;paint.strokeCap=Paint.Cap.ROUND;paint.strokeWidth=sz*.9f
            paint.shader=LinearGradient(tx,ty,x,y,intArrayOf(color("#002AA6EC"),Color.argb((.95f*a*255).toInt(),223,242,252)),null,Shader.TileMode.CLAMP);c.drawLine(tx,ty,x,y,paint)
            paint.style=Paint.Style.FILL;paint.shader=RadialGradient(x,y,sz*2.2f,intArrayOf(Color.argb((.55f*a*255).toInt(),42,166,236),Color.TRANSPARENT),null,Shader.TileMode.CLAMP);c.drawCircle(x,y,sz*2.2f,paint)
        }}
        paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.DST_OUT);paint.alpha=255;paint.style=Paint.Style.FILL;paint.strokeCap=Paint.Cap.BUTT
        val w=view.width();val h=view.height();val fade=20f
        fun edge(x0:Float,y0:Float,x1:Float,y1:Float,r:RectF){paint.shader=LinearGradient(x0,y0,x1,y1,Color.WHITE,Color.TRANSPARENT,Shader.TileMode.CLAMP);c.drawRect(r,paint)}
        edge(0f,0f,0f,fade,rpgRect(0f,0f,w,fade));edge(0f,h,0f,h-fade,rpgRect(0f,h-fade,w,fade));edge(0f,0f,fade,0f,rpgRect(0f,0f,fade,h));edge(w,0f,w-fade,0f,rpgRect(w-fade,0f,fade,h))
        c.restore();c.restore();paint.shader=null;paint.xfermode=null;paint.alpha=255
    }
    private fun notchTab(p:Path,cx:Float,width:Float,depth:Float,edge:Float,sign:Float,round:Float) {
        val half=width/2;if(half<1||depth<.5f)return
        val shoulder=min(14f,depth*.85f);val slant=min(depth*.32f,half*.3f);val corner=min(round,min(depth*.45f,half*.4f))
        val ax=cx-half;val tx=ax+slant;val ty=edge+sign*depth;val f=min(.45f,shoulder/depth)
        val px=ax+slant*f;val py=edge+sign*depth*f;val qx=tx-slant*corner/depth;val qy=ty-sign*corner
        p.lineTo(ax-shoulder,edge);p.quadTo(ax,edge,px,py);p.lineTo(qx,qy);p.quadTo(tx,ty,tx+corner,ty);p.lineTo(2*cx-tx-corner,ty)
        p.quadTo(2*cx-tx,ty,2*cx-qx,qy);p.lineTo(2*cx-px,py);p.quadTo(2*cx-ax,edge,2*cx-ax+shoulder,edge)
    }
    private fun corner(p:Path,x0:Float,y0:Float,cx:Float,cy:Float,x1:Float,y1:Float){p.cubicTo(x0+(cx-x0)*.55f,y0+(cy-y0)*.55f,x1+(cx-x1)*.55f,y1+(cy-y1)*.55f,x1,y1)}
    private fun notchStroke(c:Canvas,path:Path,cx:Float,y:Float,width:Float,glow:Float,stroke:String,time:Float?) {
        paint.shader=null;paint.color=color(stroke);paint.style=Paint.Style.STROKE;paint.strokeWidth=1f;c.drawPath(path,paint)
        val sweep=if(time==null)0f else sin(time*.7f)*max(width,60f)*.4f
        val tint=color("#2EA8FF");val hot=Color.rgb((46+(255-46)*.55f).roundToInt(),(168+(255-168)*.55f).roundToInt(),255)
        paint.shader=RadialGradient(cx+sweep,y,max(width*1.25f,110f),intArrayOf(hot,(tint and 0xFFFFFF) or (191 shl 24),tint and 0xFFFFFF),floatArrayOf(0f,.45f,1f),Shader.TileMode.CLAMP)
        if(glow>.01f){paint.alpha=(glow*.8f*255).roundToInt();paint.strokeWidth=5f;paint.maskFilter=BlurMaskFilter(6f,BlurMaskFilter.Blur.NORMAL);paint.xfermode=PorterDuffXfermode(PorterDuff.Mode.ADD);c.drawPath(path,paint)}
        paint.maskFilter=null;paint.xfermode=null;paint.alpha=((glow*2.2f).coerceIn(0f,1f)*255).roundToInt();paint.strokeWidth=1.3f;c.drawPath(path,paint)
        paint.shader=null;paint.alpha=255;paint.style=Paint.Style.FILL
    }
    fun panel(c:Canvas,r:RectF,tabWidth:Float=150f,tab:Float=23f,radius:Float=18f,depth:Float=tab,center:Float=r.centerX(),glow:Float=.07f,top:String="#10273A",bottom:String="#0C1D2C",stroke:String="#16324A",shimmerTime:Float?=null) {
        val left=r.left+.75f;val right=r.right-.75f;val edge=r.top+tab;val base=r.bottom-.75f
        val rad=min(radius,min((right-left)/2,(base-edge)/2));val lo=left+rad+tabWidth/2+14;val hi=right-rad-tabWidth/2-14
        val cx=if(right-left<2*rad+tabWidth+28)r.centerX() else center.coerceIn(lo,hi)
        val p=Path();p.moveTo(left,base-rad);p.lineTo(left,edge+rad);corner(p,left,edge+rad,left,edge,left+rad,edge)
        notchTab(p,cx,tabWidth,depth,edge,-1f,9f);p.lineTo(right-rad,edge);corner(p,right-rad,edge,right,edge,right,edge+rad)
        p.lineTo(right,base-rad);corner(p,right,base-rad,right,base,right-rad,base);p.lineTo(left+rad,base);corner(p,left+rad,base,left,base,left,base-rad);p.close()
        paint.alpha=255;paint.shader=LinearGradient(0f,edge-depth,0f,base,color(top),color(bottom),Shader.TileMode.CLAMP);c.drawPath(p,paint)
        notchStroke(c,p,cx,edge-depth*.5f,tabWidth,glow,stroke,shimmerTime)
    }
    fun bowl(c:Canvas,l:RpgLayout,inventory:Boolean,shimmerTime:Float?=null) {
        val depth=l.top+if(inventory)78 else 53;val width=if(inventory)254f else 262f;val edge=-8f
        val line=Path();line.moveTo(-4f,edge);notchTab(line,l.w/2,width,depth,edge,1f,64f);line.lineTo(l.w+4,edge)
        val body=Path(line);body.lineTo(l.w+4,-4f);body.lineTo(-4f,-4f);body.close()
        val top=color("#0A1825");paint.alpha=255;paint.shader=LinearGradient(0f,0f,0f,edge+depth,intArrayOf(top and 0xFFFFFF,top,color("#112739")),floatArrayOf(0f,.5f,1f),Shader.TileMode.CLAMP);c.drawPath(body,paint)
        notchStroke(c,line,l.w/2,edge+depth,width,.05f,"#0F2334",shimmerTime)
    }
    fun backdrop(c:Canvas,l:RpgLayout,time:Float,calm:Boolean) {
        val b=image("backdrop.jpg");val s=max(l.w/b.width,l.h/b.height);art(c,"backdrop.jpg",rpgRect((l.w-b.width*s)/2,(l.h-b.height*s)/2,b.width*s,b.height*s))
        paint.shader=LinearGradient(0f,0f,0f,l.h,intArrayOf(0xD0050F18.toInt(),0x9A050F18.toInt(),0x30050F18,0x00050F18),floatArrayOf(0f,.42f,.75f,1f),Shader.TileMode.CLAMP);c.drawRect(0f,0f,l.w,l.h,paint);paint.shader=null

    }
    fun aura(c:Canvas,r:RectF,kind:String,t:Float,intensity:Float,flare:Float=0f,a:String="#2E8FE0",b:String="#8AD6FF",radius:Float=17f):Boolean {
        if(Build.VERSION.SDK_INT<33)return false
        auraRenderers.getOrPut(kind){RpgAuraRenderer(kind)}.draw(c,r,t,intensity,flare,a,b,radius)
        return true
    }
    fun potion(c:Canvas,p:RpgPotion,r:RectF,time:Float,slosh:Float=0f,aura:Float=0f,calm:Boolean=false,viewKey:String="slot",glow:Float=.6f){
        val state=effects.liquid(viewKey,rpgPotions.indexOf(p),glow,aura)
        liquidPainter.draw(c,p,r,state,effects.beads(viewKey),effects.live(viewKey),calm)
    }

}

@RequiresApi(33)
internal class RpgLiquidRenderer(mask: Bitmap) {
    private val body=RuntimeShader(RpgShaders.liquid)
    private val lens=RuntimeShader(RpgShaders.liquid)
    private val glass=RuntimeShader(RpgShaders.glass)
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    init { val child=BitmapShader(mask,Shader.TileMode.CLAMP,Shader.TileMode.CLAMP);listOf(body,lens,glass).forEach{it.setInputShader("mask",child)} }
    fun draw(c:Canvas,b:Path,l:Path,p:RpgPotion,m:RpgBottleMeta,base:Float,t:Float,tilt:Float,energy:Float,glow:Float) {
        listOf(body,lens).forEachIndexed{i,s->
            s.setFloatUniform("uTime",t);s.setColorUniform("uTop",Color.parseColor(p.tint));s.setColorUniform("uBase",Color.parseColor(p.base));s.setFloatUniform("uSurf",(m.left+m.right)*320,base,tan(tilt),(m.right-m.left)*640);s.setFloatUniform("uFloor",m.empty*768);s.setFloatUniform("uEnergy",energy,.37f);s.setFloatUniform("uGlow",(glow+.35f).coerceAtMost(1.2f));s.setFloatUniform("uLens",i.toFloat())
            paint.shader=s;c.drawPath(if(i==0)b else l,paint)
        };paint.shader=null
    }
    fun glass(c:Canvas,m:RpgBottleMeta,base:Float,tilt:Float){glass.setFloatUniform("uSurf",(m.left+m.right)*320,base,tan(tilt),(m.right-m.left)*640);glass.setFloatUniform("uTopY",when(m){rpgBottleMeta["round"]->331f;rpgBottleMeta["hex"]->315f;rpgBottleMeta["cone"]->292f;rpgBottleMeta["drop"]->284f;else->296f});paint.shader=glass;c.drawRect(0f,0f,640f,768f,paint);paint.shader=null}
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

@RequiresApi(33)
internal class RpgMeterRenderer {
    private val shader=RuntimeShader(RpgShaders.meter)
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    fun draw(c:Canvas,w:Float,h:Float,inset:Float,value:Float,growth:Float,time:Float,flash:Float,glint:Float,calm:Boolean){
        shader.setFloatUniform("uSize",w,h,1f/3);shader.setFloatUniform("uPad",22f);shader.setFloatUniform("uInset",inset);shader.setFloatUniform("uFill",value,growth);shader.setFloatUniform("uTime",time);shader.setFloatUniform("uFlash",flash);shader.setFloatUniform("uGlint",glint);shader.setFloatUniform("uStripe",24f,if(calm)0f else 22f)
        shader.setColorUniform("uA",Color.parseColor("#0479D8"));shader.setColorUniform("uB",Color.parseColor("#2AA6EC"));shader.setColorUniform("uTrack",Color.parseColor("#081B2A"));paint.shader=shader;c.drawRect(0f,0f,w,h,paint);paint.shader=null
    }
}
