package com.ngocdevv.nativecook.blocks.progress.rebuildfundprogress

import android.content.Context
import android.database.ContentObserver
import android.graphics.*
import android.opengl.GLES30 as GL
import android.opengl.GLSurfaceView
import android.opengl.GLUtils
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.*
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import java.nio.ByteBuffer
import java.util.Locale
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.*

/** Full drawable ES3 scene on API 26+, retaining all samples on software GPUs. */
@Composable
fun RebuildFundProgress(modifier: Modifier=Modifier,autoPlay: Boolean=false) {
    AndroidView(factory={ RebuildFundView(it,autoPlay) },modifier=modifier,onRelease={ it.stop() })
}

internal class RebuildFundView(context: Context,private val autoPlay: Boolean): FrameLayout(context),Choreographer.FrameCallback {
    val motion=RebuildFundMotion()
    private val density=resources.displayMetrics.density
    private val gl=GLSurfaceView(context); private val renderer=RebuildFundRenderer(context,density)
    private val type=RebuildFundTypeView(context); private val pill=Button(context); private val progress=View(context)
    private val gate=RebuildFundGate(); private val poster=ImageView(context)
    private var posterMade=false
    private var active=false; private var hold=false; private var pointerClick=false
    // Read the setting itself: ValueAnimator may still cache the prior scale in this callback.
    private fun systemReduceMotion() = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    private val observer=object: ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) { motion.reduced(systemReduceMotion()) }
    }
    init {
        setBackgroundColor(Color.rgb(10,16,32)); gl.setEGLContextClientVersion(3); gl.setEGLConfigChooser(8,8,8,8,0,0)
        gl.preserveEGLContextOnPause=true; gl.setRenderer(renderer); gl.renderMode=GLSurfaceView.RENDERMODE_WHEN_DIRTY
        addView(gl,LayoutParams(-1,-1)); addView(type,LayoutParams(-1,-1)); type.visibility=INVISIBLE
        poster.scaleType=ImageView.ScaleType.FIT_XY; poster.importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO
        addView(poster,LayoutParams(-1,-1))
        renderer.onPoster={ bitmap -> post {
            if(motion.held && active && !gate.inputStarted && !gate.deadlinePassed(System.nanoTime() / 1e9)) {
                type.frame=motion.out; type.draw(Canvas(bitmap))
                poster.setImageBitmap(bitmap); posterMade=true
            } else bitmap.recycle()
        } }
        progress.importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_YES
        progress.contentDescription="Lakeview Library fund, 18 percent, 18,000 dollars of 100,000"
        progress.accessibilityDelegate=object: AccessibilityDelegate() {
            @Suppress("DEPRECATION") // The range API is available across the supported API 26+ baseline.
            override fun onInitializeAccessibilityNodeInfo(host: View,info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host,info); info.className="android.widget.ProgressBar"
                info.rangeInfo=AccessibilityNodeInfo.RangeInfo.obtain(AccessibilityNodeInfo.RangeInfo.RANGE_TYPE_INT,0f,100f,(motion.out.prog*100).roundToInt().toFloat())
            }
        }
        addView(progress); pill.setBackgroundColor(Color.TRANSPARENT); pill.text=""; pill.minimumWidth=0; pill.minimumHeight=0
        pill.contentDescription="Give 25 dollars, light a window"; addView(pill)
        pill.setOnTouchListener { _,e ->
            when(e.actionMasked) {
                MotionEvent.ACTION_DOWN -> { pointerClick=true; beginInput(pill = true) }
                MotionEvent.ACTION_UP -> motion.up()
                MotionEvent.ACTION_CANCEL -> { motion.up(); pointerClick=false }
            }; false
        }
        pill.setOnClickListener { if(!pointerClick) { beginInput(pill = true); motion.up() }; pointerClick=false }
        motion.onLaunch={ performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY) }
        motion.onBurst={ performHapticFeedback(if(Build.VERSION.SDK_INT>=30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CONTEXT_CLICK) }
        motion.onFunded={ @Suppress("DEPRECATION") progress.announceForAccessibility("Funded") }
        motion.reduced(systemReduceMotion())
    }
    override fun dispatchTouchEvent(e: MotionEvent): Boolean {
        if(e.actionMasked==MotionEvent.ACTION_DOWN && !(e.x>=pill.left && e.x<=pill.right && e.y>=pill.top && e.y<=pill.bottom)) { hold=true; beginInput(pill = false) }
        val result=super.dispatchTouchEvent(e)
        if(hold && (e.actionMasked==MotionEvent.ACTION_UP || e.actionMasked==MotionEvent.ACTION_CANCEL)) { motion.up(); hold=false }
        return result || hold || e.actionMasked==MotionEvent.ACTION_UP
    }
    private fun beginInput(pill: Boolean) {
        gate.requestInput()
        renderer.skipWarmup = true
        if (motion.held) motion.release()
        motion.down(pill)
    }
    override fun onAttachedToWindow() {
        super.onAttachedToWindow(); active=true
        gl.onResume()
        context.contentResolver.registerContentObserver(Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE),false,observer)
        Choreographer.getInstance().postFrameCallback(this)
    }
    override fun onDetachedFromWindow() { stop(); super.onDetachedFromWindow() }
    fun stop() {
        active=false; Choreographer.getInstance().removeFrameCallback(this)
        context.contentResolver.unregisterContentObserver(observer); gl.onPause()
    }
    override fun onMeasure(widthMeasureSpec: Int,heightMeasureSpec: Int) {
        val h=MeasureSpec.getSize(heightMeasureSpec); val sy=h/density/852
        fun place(v: View,x: Float,y: Float,w: Float,h: Float) {
            (v.layoutParams as LayoutParams).apply { width=(w*density).roundToInt(); height=(h*density).roundToInt(); leftMargin=(x*density).roundToInt(); topMargin=(y*density).roundToInt() }
        }
        place(pill,32f,770*sy,329f,58f); place(progress,28f,70*sy,337f,200*sy)
        super.onMeasure(widthMeasureSpec,heightMeasureSpec)
    }
    override fun doFrame(frameTimeNanos: Long) {
        if(!active) return
        val now = frameTimeNanos / 1e9
        motion.advance(now,autoPlay)
        if (renderer.artReady) {
            gate.start(now)
            if (renderer.startupDeadline.isInfinite()) renderer.startupDeadline = now + RebuildFundGate.timeout
        }
        // Prior EGL swap return is readiness. Cadence is advisory once the deadline passes.
        gate.armed=renderer.ready && (posterMade || gate.inputStarted || gate.deadlinePassed(now))
        val run=renderer.artReady && gate.step(now)
        if(run && motion.held) motion.release()
        poster.alpha=(1-gate.sceneIn).toFloat()
        if(gate.phase==RebuildFundGate.Phase.SHOWN) { poster.setImageDrawable(null); poster.visibility=GONE }
        if(renderer.ready || !motion.held) {
            val f=motion.out; type.frame=f; type.visibility=VISIBLE; type.invalidate()
            val pct=(f.prog*100).roundToInt(); val amount=(f.prog*1000).roundToInt()*100
            progress.contentDescription="Lakeview Library fund, $pct percent, ${String.format(Locale.US,"%,d",amount)} dollars of 100,000"
            pill.contentDescription=if(f.swap>.5) "Share the good news" else "Give 25 dollars, light a window"
        }
        renderer.frame=motion.out
        gl.requestRender(); Choreographer.getInstance().postFrameCallback(this)
    }
}

private class RebuildFundRenderer(private val context: Context,private val density: Float): GLSurfaceView.Renderer {
    @Volatile var ready=false
    @Volatile var artReady=false
    @Volatile var skipWarmup=false
    @Volatile var startupDeadline = Double.POSITIVE_INFINITY
    var onPoster: ((Bitmap) -> Unit)?=null
    @Volatile var frame=RebuildFundMotion.frame(0.0)
    private var program=0; private var width=1; private var height=1; private var warmed=false
    private val art=IntArray(7); private val locations=mutableMapOf<String,Int>()
    private fun shader(type: Int,s: String): Int {
        val id=GL.glCreateShader(type); GL.glShaderSource(id,s); GL.glCompileShader(id)
        val ok=IntArray(1); GL.glGetShaderiv(id,GL.GL_COMPILE_STATUS,ok,0); check(ok[0]!=0) { GL.glGetShaderInfoLog(id) }; return id
    }
    override fun onSurfaceCreated(unused: GL10?,config: EGLConfig?) {
        ready=false; artReady=false; warmed=false; locations.clear()
        val vs=shader(GL.GL_VERTEX_SHADER,"#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}")
        val fs=shader(GL.GL_FRAGMENT_SHADER,context.assets.open("rebuildfundprogress/rebuildfundprogress_scene.glsl").bufferedReader().use { it.readText() })
        program=GL.glCreateProgram(); GL.glAttachShader(program,vs); GL.glAttachShader(program,fs); GL.glLinkProgram(program)
        val ok=IntArray(1); GL.glGetProgramiv(program,GL.GL_LINK_STATUS,ok,0); check(ok[0]!=0) { GL.glGetProgramInfoLog(program) }; GL.glDeleteShader(vs); GL.glDeleteShader(fs)
        GL.glGenTextures(7,art,0)
        fun load(name: String)=context.assets.open("rebuildfundprogress/rebuildfundprogress_$name.webp").use { BitmapFactory.decodeStream(it,null,BitmapFactory.Options().apply { inScaled=false; inPreferredConfig=Bitmap.Config.ARGB_8888; inPreferredColorSpace=ColorSpace.get(ColorSpace.Named.SRGB) })!! }
        fun upload(i: Int,b: Bitmap) {
            GL.glBindTexture(GL.GL_TEXTURE_2D,art[i]); GLUtils.texImage2D(GL.GL_TEXTURE_2D,0,b,0)
            GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_MIN_FILTER,GL.GL_LINEAR); GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_MAG_FILTER,GL.GL_LINEAR)
            GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_WRAP_S,GL.GL_CLAMP_TO_EDGE); GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_WRAP_T,GL.GL_CLAMP_TO_EDGE)
        }
        var p=load("library"); upload(0,p)
        for(level in 1..5) { val next=half(p); p.recycle(); p=next; if(level==1) upload(1,p); if(level==2) upload(2,p); if(level==5) upload(3,p) }; p.recycle()
        var h=load("couple"); upload(4,h)
        for(level in 1..2) { val next=half(h); h.recycle(); h=next; upload(4+level,h) }; h.recycle()
        artReady=true
    }
    private fun half(b: Bitmap): Bitmap {
        val input=ByteBuffer.allocate(b.byteCount); b.copyPixelsToBuffer(input); val bytes=input.array()
        val w=max(1,b.width/2); val h=max(1,b.height/2); val result=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888); val output=ByteArray(result.byteCount)
        for(y in 0 until h) for(x in 0 until w) {
            val sx=(x+.5)*b.width/w-.5; val sy=(y+.5)*b.height/h-.5; val x0=sx.toInt(); val y0=sy.toInt(); val fx=sx-x0; val fy=sy-y0
            for(k in 0..3) {
                fun at(xx: Int,yy: Int)=(bytes[yy*b.rowBytes+xx*4+k].toInt() and 255).toDouble()
                val a=at(x0,y0); val bb=at(min(b.width-1,x0+1),y0); val c=at(x0,min(b.height-1,y0+1)); val d=at(min(b.width-1,x0+1),min(b.height-1,y0+1))
                output[y*result.rowBytes+x*4+k]=((a*(1-fx)+bb*fx)*(1-fy)+(c*(1-fx)+d*fx)*fy).roundToInt().toByte()
            }
        }; result.copyPixelsFromBuffer(ByteBuffer.wrap(output)); return result
    }
    override fun onSurfaceChanged(unused: GL10?,w: Int,h: Int) { width=w; height=h; GL.glViewport(0,0,w,h); warmed=false; ready=false }
    private fun loc(n: String)=locations.getOrPut(n) { GL.glGetUniformLocation(program,n) }
    private fun render(f: RebuildFundFrame) {
        GL.glUseProgram(program)
        GL.glUniform2f(loc("uRes"),width.toFloat(),height.toFloat()); GL.glUniform1f(loc("uPd"),density)
        val s=height/density/852; GL.glUniform1f(loc("uS"),s); GL.glUniform2f(loc("uOrigin"),width/density/2-196.5f*s,0f)
        for((n,v) in arrayOf("uProg" to f.prog,"uNight" to f.night,"uT" to f.t,"uC" to f.cloud,"uRain" to f.rain,"uHx" to f.hx,"uHy" to f.hy,"uHs" to f.hs,"uHa" to f.ha,"uRoll" to f.roll,"uHit" to f.hit,"uFund" to f.fund)) GL.glUniform1f(loc(n),v.toFloat())
        GL.glUniform1fv(loc("uOn"),25,f.on.map { it.toFloat() }.toFloatArray(),0)
        for((i,n) in arrayOf("uP0","uP1","uP2","uP5","uH0","uH1","uH2").withIndex()) { GL.glActiveTexture(GL.GL_TEXTURE0+i); GL.glBindTexture(GL.GL_TEXTURE_2D,art[i]); GL.glUniform1i(loc(n),i) }
        GL.glDrawArrays(GL.GL_TRIANGLES,0,3)
    }
    override fun onDrawFrame(unused: GL10?) {
        if (!warmed && (skipWarmup || System.nanoTime() / 1e9 >= startupDeadline)) {
            render(frame); warmed=true; return
        }
        if(!warmed) {
            // Compile/render the complete authored scene offscreen, then retain its exact t=0
            // pixels as the poster. The live default framebuffer uses this same 8-bit pipeline.
            val tex=IntArray(1); val fb=IntArray(1)
            GL.glGenTextures(1,tex,0); GL.glBindTexture(GL.GL_TEXTURE_2D,tex[0])
            GL.glTexImage2D(GL.GL_TEXTURE_2D,0,GL.GL_RGBA8,width,height,0,GL.GL_RGBA,GL.GL_UNSIGNED_BYTE,null)
            GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_MIN_FILTER,GL.GL_LINEAR)
            GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_MAG_FILTER,GL.GL_LINEAR)
            GL.glGenFramebuffers(1,fb,0); GL.glBindFramebuffer(GL.GL_FRAMEBUFFER,fb[0])
            GL.glFramebufferTexture2D(GL.GL_FRAMEBUFFER,GL.GL_COLOR_ATTACHMENT0,GL.GL_TEXTURE_2D,tex[0],0)
            check(GL.glCheckFramebufferStatus(GL.GL_FRAMEBUFFER)==GL.GL_FRAMEBUFFER_COMPLETE)
            // Draw the poster first. Extra warm-up draws yield to the live path on a slow GPU.
            val openingFrame = frame
            render(openingFrame); GL.glFinish()
            if (!skipWarmup && System.nanoTime() / 1e9 < startupDeadline) {
                val pixels=ByteBuffer.allocateDirect(width*height*4)
                GL.glReadPixels(0,0,width,height,GL.GL_RGBA,GL.GL_UNSIGNED_BYTE,pixels)
                val colors=IntArray(width*height)
                for(y in 0 until height) for(x in 0 until width) {
                    val i=((height-1-y)*width+x)*4
                    colors[y*width+x]=Color.argb(pixels.get(i+3).toInt() and 255,pixels.get(i).toInt() and 255,pixels.get(i+1).toInt() and 255,pixels.get(i+2).toInt() and 255)
                }
                val bitmap=Bitmap.createBitmap(width,height,Bitmap.Config.ARGB_8888)
                bitmap.setPixels(colors,0,width,0,0,width,height); onPoster?.invoke(bitmap)
            }
            for (t in doubleArrayOf(.0,.8,1.3,2.0,4.0,5.41,6.0,6.79)) {
                if (skipWarmup || System.nanoTime() / 1e9 >= startupDeadline) break
                render(RebuildFundMotion.frame(t))
                GL.glFinish()
            }
            GL.glBindFramebuffer(GL.GL_FRAMEBUFFER,0); GL.glDeleteFramebuffers(1,fb,0); GL.glDeleteTextures(1,tex,0)
            render(frame); warmed=true
        } else {
            render(frame)
            // GLSurfaceView calls us again only after swapping the previous opening draw.
            if(!ready) ready=true
        }
    }
}

private class RebuildFundTypeView(context: Context): View(context) {
    var frame=RebuildFundMotion.frame(0.0)
    private val d=resources.displayMetrics.density; private val p=Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG)
    private val onest=Typeface.createFromAsset(context.assets,"rebuildfundprogress/rebuildfundprogress_Onest-ExtraBold.ttf")
    private val display=Typeface.createFromAsset(context.assets,"rebuildfundprogress/rebuildfundprogress_InterDisplay-Bold.ttf")
    private val semi=Typeface.createFromAsset(context.assets,"rebuildfundprogress/rebuildfundprogress_Inter-SemiBold.ttf")
    init { importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO; if(Build.VERSION.SDK_INT<28) setLayerType(LAYER_TYPE_SOFTWARE,null) }
    private fun color(r: Int,g: Int,b: Int,a: Double=1.0)=Color.argb((a.coerceIn(0.0,1.0)*255).roundToInt(),r,g,b)
    private fun text(c: Canvas,s: String,font: Typeface,size: Float,x: Float,y: Float,fill: Int,tracking: Float=0f,center: Boolean=false,alpha: Double=1.0) {
        if(alpha<=.001) return
        p.reset(); p.isAntiAlias=true; p.isSubpixelText=true; p.typeface=font; p.textSize=size; p.color=fill; p.alpha=(alpha*255).roundToInt()
        val advances=FloatArray(s.length); p.getTextRunAdvances(s.toCharArray(),0,s.length,0,s.length,false,advances,0)
        val total=advances.sum()+tracking*s.length; var at=if(center) x-total/2 else x
        if(tracking==0f) c.drawText(s,at,y,p) else for(i in s.indices) { c.drawText(s,i,i+1,at,y,p); at+=advances[i]+tracking }
    }
    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas); val c=canvas; c.save(); c.scale(d,d)
        val f=frame; val w=width/d; val h=height/d; val sy=h/852
        p.reset(); p.isAntiAlias=true
        p.shader=LinearGradient(0f,0f,0f,h,intArrayOf(color(8,16,34,.85),color(8,16,34,0.0),color(8,16,34,0.0),color(8,16,34,.92)),floatArrayOf(0f,.36f,.72f,1f),Shader.TileMode.CLAMP)
        c.drawRect(0f,0f,w,h,p); p.shader=null
        text(c,"LAKEVIEW · COMMUNITY FUND",semi,12f,30f,92*sy,color(255,200,112),4f)
        for((i,s) in arrayOf("Rebuild","Lakeview","Library").withIndex()) text(c,s,onest,56f,28f,(150+52*i)*sy,Color.WHITE,-2f,alpha=RebuildFundMotion.swapOut(f.swap))
        for((i,s) in arrayOf("Funded.","Thank you.").withIndex()) text(c,s,onest,48f,28f,(150+52*i)*sy,Color.WHITE,-2f,alpha=RebuildFundMotion.swapIn(f.swap))
        val cx=318f; val cy=152*sy; val ring=RectF(cx-44,cy-44,cx+44,cy+44)
        p.reset(); p.isAntiAlias=true; p.style=Paint.Style.STROKE; p.strokeWidth=8f; p.color=color(255,255,255,.18); c.drawOval(ring,p)
        p.strokeCap=Paint.Cap.ROUND; p.color=color(255,176,32); p.setShadowLayer(((12+16*f.fund+18*f.hit)/6).toFloat(),0f,0f,p.color)
        c.drawArc(ring,-90f,(360*f.prog).toFloat(),false,p); p.clearShadowLayer()
        val gradient=SweepGradient(cx,cy,intArrayOf(color(255,176,32),color(255,224,138),color(255,176,32)),floatArrayOf(0f,.5f,1f))
        gradient.setLocalMatrix(Matrix().apply { setRotate((-90+f.t*90).toFloat(),cx,cy) }); p.shader=gradient
        c.drawArc(ring,-90f,(360*f.prog).toFloat(),false,p); p.shader=null
        text(c,"${(f.prog*100).roundToInt()}%",display,22f,cx,cy+8,Color.WHITE,center=true)
        val amount=(f.prog*1000).roundToInt()*100; val neighbours=(146+f.prog*740).roundToInt()
        text(c,"$${String.format(Locale.US,"%,d",amount)} of \$100k · $neighbours neighbours",semi,15f,30f,746*sy,color(255,226,176))
        for(g in 0..6) if(f.orbs[g]>=0) gift(c,g,f.orbs[g],sy,w)
        p.reset(); p.isAntiAlias=true; p.color=color(255,194,74); p.setShadowLayer(((18+20*f.hit)/6).toFloat(),0f,0f,color(255,176,32,.4+.6*f.hit))
        c.drawRoundRect(32f,770*sy,361f,770*sy+58,29f,29f,p); p.clearShadowLayer()
        text(c,"Give \$25 · light a window",semi,17f,196.5f,770*sy+35,color(42,26,0),center=true,alpha=RebuildFundMotion.swapOut(f.swap))
        text(c,"Share the good news",semi,17f,196.5f,770*sy+35,color(42,26,0),center=true,alpha=RebuildFundMotion.swapIn(f.swap)); c.restore()
    }
    private fun gift(c: Canvas,g: Int,age: Double,sy: Float,w: Float) {
        val pane=RebuildFundMotion.panes[RebuildFundMotion.groups[g][0]]; val k=568.0/1024
        val x=w/2-196.5*sy+((pane[0]+pane[2])/2*k-87.5)*sy; val y=(max(pane[1],560.0)+pane[3])/2*k*sy
        fun at(a: Double): Pair<Double,Double> { val e=RebuildFundMotion.oc(a); val arc=sin(a*PI); return (196+(x-196)*e+40*arc*(if(g%2==0) -1 else 1)) to (786*sy+(y-786*sy)*e-70*arc) }
        fun dot(x: Double,y: Double,r: Double,fill: Int,blur: Double=0.0,halo: Int=fill) {
            p.reset(); p.isAntiAlias=true; p.color=fill; if(blur>0) p.setShadowLayer((blur/6).toFloat(),0f,0f,halo)
            c.drawCircle(x.toFloat(),y.toFloat(),r.toFloat(),p); p.clearShadowLayer()
        }
        if(age<.45) {
            val a=age/.45
            for(i in 14 downTo 1) { val pt=at(max(0.0,a-i*.025)); dot(pt.first,pt.second,max(.8,6-i*.35),color(255,190,90,.55-i*.035)) }
            val pt=at(a); dot(pt.first,pt.second,8.0,color(255,241,201),34.0,color(255,176,32)); return
        }
        val b=min(1.0,(age-.45)/.55); val r=8+34*b
        for(i in 0..17) { val a=i/18.0*6.283+RebuildFundMotion.gifts[g]; dot(x+cos(a)*r,y+sin(a)*r*.8+14*b*b,2.2*(1-b)+.6,color(255,215,140,1-b),16*(1-b),color(255,176,32,1-b)) }
        p.reset(); p.isAntiAlias=true; p.style=Paint.Style.STROKE; p.strokeWidth=2f; p.color=color(255,220,150,(1-b)*.8)
        c.drawCircle(x.toFloat(),y.toFloat(),(6+30*b).toFloat(),p)
    }
}
