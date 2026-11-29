package com.ngocdevv.nativecook.blocks.splash.doorwaysplash

import android.animation.ValueAnimator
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
import android.widget.Button
import android.widget.FrameLayout
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.*
import java.nio.ByteBuffer

/** Drawable-pixel ES 3 pipeline on every supported Android API (26+), including pre-RuntimeShader OSes. */
@Composable
fun DoorwaySplash(modifier: Modifier = Modifier, autoPlay: Boolean = false) {
    AndroidView(factory = { DoorwaySplashView(it,autoPlay) },modifier = modifier,onRelease = { it.stop() })
}

internal class DoorwaySplashView(context: Context,private val autoPlay: Boolean): FrameLayout(context), Choreographer.FrameCallback {
    val motion=DoorwayMotion()
    private val density=resources.displayMetrics.density
    private val gl=GLSurfaceView(context)
    private val renderer=DoorwayRenderer(context,density)
    private val type=DoorwayTypeView(context)
    private val door=Button(context); private val pill=Button(context)
    private var active=false
    private val observer=object: ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) { motion.reduced(!ValueAnimator.areAnimatorsEnabled()) }
    }
    init {
        setBackgroundColor(Color.BLACK)
        gl.setEGLContextClientVersion(3); gl.setEGLConfigChooser(8,8,8,8,0,0)
        gl.preserveEGLContextOnPause=true; gl.setRenderer(renderer); gl.renderMode=GLSurfaceView.RENDERMODE_WHEN_DIRTY
        addView(gl,LayoutParams(-1,-1)); addView(type,LayoutParams(-1,-1))
        for(b in listOf(door,pill)) { b.setBackgroundColor(Color.TRANSPARENT); b.text=""; b.minimumWidth=0; b.minimumHeight=0; addView(b) }
        door.contentDescription="Door"; pill.contentDescription="Open the door"
        door.setOnClickListener { motion.tap() }; pill.setOnClickListener { motion.tap() }
        pill.setOnTouchListener { _,e -> when(e.actionMasked) { MotionEvent.ACTION_DOWN -> motion.down(); MotionEvent.ACTION_UP,MotionEvent.ACTION_CANCEL -> motion.up() }; false }
        var x0=0f; var dragging=false; var tracker: VelocityTracker?=null
        door.setOnTouchListener { v,e ->
            when(e.actionMasked) {
                MotionEvent.ACTION_DOWN -> { motion.down(); x0=e.rawX; dragging=false; tracker=VelocityTracker.obtain(); tracker?.addMovement(e); parent?.requestDisallowInterceptTouchEvent(true) }
                MotionEvent.ACTION_MOVE -> {
                    tracker?.addMovement(e)
                    if(!dragging && abs(e.rawX-x0)>ViewConfiguration.get(context).scaledTouchSlop) { dragging=true; motion.dragStart() }
                    if(dragging) motion.drag(((e.rawX-x0)/density/(height/density/852)).toDouble())
                }
                MotionEvent.ACTION_UP,MotionEvent.ACTION_CANCEL -> {
                    tracker?.addMovement(e); tracker?.computeCurrentVelocity(1000)
                    if(dragging) motion.release(((tracker?.xVelocity?:0f)/density/(height/density/852)).toDouble())
                    else if(e.actionMasked==MotionEvent.ACTION_UP) v.performClick()
                    motion.up(); tracker?.recycle(); tracker=null; parent?.requestDisallowInterceptTouchEvent(false)
                }
            }; true
        }
        motion.onThud={ performHapticFeedback(if(Build.VERSION.SDK_INT>=30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CONTEXT_CLICK); Unit }
        motion.onStep={ performHapticFeedback(if(Build.VERSION.SDK_INT>=34) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK); Unit }
        motion.reduced(!ValueAnimator.areAnimatorsEnabled())
    }
    override fun onAttachedToWindow() {
        super.onAttachedToWindow(); active=true; gl.onResume()
        context.contentResolver.registerContentObserver(Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE),false,observer)
        Choreographer.getInstance().postFrameCallback(this)
    }
    override fun onDetachedFromWindow() { stop(); super.onDetachedFromWindow() }
    fun stop() {
        active=false; Choreographer.getInstance().removeFrameCallback(this)
        context.contentResolver.unregisterContentObserver(observer); gl.onPause()
    }
    override fun onMeasure(widthMeasureSpec: Int,heightMeasureSpec: Int) {
        val w=MeasureSpec.getSize(widthMeasureSpec); val h=MeasureSpec.getSize(heightMeasureSpec)
        val sy=h/density/852; val ox=(w/density-393)/2
        fun place(v: View,x: Float,y: Float,width: Float,height: Float) {
            (v.layoutParams as LayoutParams).apply {
                this.width=(width*density).roundToInt(); this.height=(height*density).roundToInt()
                leftMargin=(x*density).roundToInt(); topMargin=(y*density).roundToInt()
            }
        }
        place(door,w/density/2+(60-196.5f)*sy,72*sy,270*sy,528*sy)
        place(pill,ox+32,772*sy,329f,58f)
        super.onMeasure(widthMeasureSpec,heightMeasureSpec)
    }
    override fun doFrame(frameTimeNanos: Long) {
        if(!active) return
        // Do not advance the first-loop clock until textures and pipelines have been prepared.
        if(renderer.ready) {
            motion.advance(frameTimeNanos/1e9,autoPlay)
            val packet=DoorwayPacket(motion.out.copy(),if(motion.mode==DoorwayMotion.Mode.STILL) motion.fade else null)
            renderer.packet=packet; type.packet=packet; type.invalidate()
        }
        gl.requestRender(); Choreographer.getInstance().postFrameCallback(this)
    }
}

internal data class DoorwayPacket(val frame: DoorwayFrame=DoorwayFrame(),val fade: Double?=null)

private class DoorwayRenderer(private val context: Context,private val density: Float): GLSurfaceView.Renderer {
    @Volatile var ready=false
    @Volatile var packet=DoorwayPacket()
    private var sceneProgram=0; private var lensProgram=0; private var mixProgram=0
    private val art=IntArray(5); private val targets=IntArray(3); private val fbos=IntArray(3)
    private var width=1; private var height=1
    private val locations=mutableMapOf<Pair<Int,String>,Int>()
    private fun shader(type: Int,source: String): Int {
        val s=GL.glCreateShader(type); GL.glShaderSource(s,source); GL.glCompileShader(s)
        val ok=IntArray(1); GL.glGetShaderiv(s,GL.GL_COMPILE_STATUS,ok,0)
        check(ok[0]!=0) { GL.glGetShaderInfoLog(s) }; return s
    }
    private fun program(fragment: String): Int {
        val vertex=shader(GL.GL_VERTEX_SHADER,"#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}")
        val fs=shader(GL.GL_FRAGMENT_SHADER,fragment); val p=GL.glCreateProgram()
        GL.glAttachShader(p,vertex); GL.glAttachShader(p,fs); GL.glLinkProgram(p)
        val ok=IntArray(1); GL.glGetProgramiv(p,GL.GL_LINK_STATUS,ok,0); check(ok[0]!=0) { GL.glGetProgramInfoLog(p) }
        GL.glDeleteShader(vertex); GL.glDeleteShader(fs); return p
    }
    private fun source(name: String)=context.assets.open("doorwaysplash/doorwaysplash_$name.glsl").bufferedReader().use { it.readText() }
    override fun onSurfaceCreated(unused: GL10?,config: EGLConfig?) {
        ready=false; locations.clear()
        sceneProgram=program(source("scene")); lensProgram=program(source("lens"))
        mixProgram=program("#version 300 es\nprecision highp float;uniform sampler2D a,b;uniform vec2 uRes;uniform float k;out vec4 o;void main(){vec2 p=gl_FragCoord.xy/uRes;o=mix(texture(a,p),texture(b,p),k);}")
        GL.glGenTextures(5,art,0)
        fun upload(i: Int,b: Bitmap) {
            GL.glBindTexture(GL.GL_TEXTURE_2D,art[i]); params(); GLUtils.texImage2D(GL.GL_TEXTURE_2D,0,b,0)
        }
        fun load(name: String)=context.assets.open("doorwaysplash/doorwaysplash_$name.webp").use {
            BitmapFactory.decodeStream(it,null,BitmapFactory.Options().apply { inScaled=false; inPreferredConfig=Bitmap.Config.ARGB_8888; inPreferredColorSpace=ColorSpace.get(ColorSpace.Named.SRGB) })!!
        }
        val plate=load("plate"); val leaf=load("leaf"); var girl=load("girl")
        upload(0,plate); upload(1,leaf); upload(2,girl); plate.recycle(); leaf.recycle()
        // Exact 2x2 premultiplied boxes, round-half-up at each level. Bitmap's scaled draw
        // truncates coverage instead; matching the source avoids a 1–2 LSB LOD alpha difference.
        repeat(3) { level ->
            val half=boxHalf(girl); girl.recycle(); girl=half
            if(level==1) upload(3,girl); if(level==2) upload(4,girl)
        }; girl.recycle()
        GL.glGenTextures(3,targets,0); GL.glGenFramebuffers(3,fbos,0)
    }
    private fun boxHalf(source: Bitmap): Bitmap {
        val input=ByteBuffer.allocate(source.byteCount)
        source.copyPixelsToBuffer(input)
        val bytes=input.array()
        val output=Bitmap.createBitmap(source.width/2,source.height/2,Bitmap.Config.ARGB_8888)
        val result=ByteArray(output.byteCount)
        for(y in 0 until output.height) for(x in 0 until output.width) for(channel in 0..3) {
            val i=2*y*source.rowBytes+2*x*4+channel
            val sum=(bytes[i].toInt() and 255)+(bytes[i+4].toInt() and 255)+
                (bytes[i+source.rowBytes].toInt() and 255)+(bytes[i+source.rowBytes+4].toInt() and 255)
            result[y*output.rowBytes+x*4+channel]=((sum+2)/4).toByte()
        }
        output.copyPixelsFromBuffer(ByteBuffer.wrap(result))
        return output
    }
    private fun params() {
        GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_MIN_FILTER,GL.GL_LINEAR); GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_MAG_FILTER,GL.GL_LINEAR)
        GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_WRAP_S,GL.GL_CLAMP_TO_EDGE); GL.glTexParameteri(GL.GL_TEXTURE_2D,GL.GL_TEXTURE_WRAP_T,GL.GL_CLAMP_TO_EDGE)
    }
    override fun onSurfaceChanged(unused: GL10?,w: Int,h: Int) {
        width=w; height=h; GL.glViewport(0,0,w,h)
        val halfFloat=GL.glGetString(GL.GL_EXTENSIONS)?.contains("GL_EXT_color_buffer_half_float")==true || GL.glGetString(GL.GL_EXTENSIONS)?.contains("GL_EXT_color_buffer_float")==true
        for(i in 0..2) {
            GL.glBindTexture(GL.GL_TEXTURE_2D,targets[i]); params()
            // ES3 guarantees RGBA8 renderability; older GPUs without half-float color buffers retain
            // both full-resolution passes and all 24 rays, with an 8-bit intermediate precision limit.
            val floating=i==0 && halfFloat
            GL.glTexImage2D(GL.GL_TEXTURE_2D,0,if(floating) GL.GL_RGBA16F else GL.GL_RGBA8,w,h,0,GL.GL_RGBA,if(floating) GL.GL_HALF_FLOAT else GL.GL_UNSIGNED_BYTE,null)
            GL.glBindFramebuffer(GL.GL_FRAMEBUFFER,fbos[i]); GL.glFramebufferTexture2D(GL.GL_FRAMEBUFFER,GL.GL_COLOR_ATTACHMENT0,GL.GL_TEXTURE_2D,targets[i],0)
            check(GL.glCheckFramebufferStatus(GL.GL_FRAMEBUFFER)==GL.GL_FRAMEBUFFER_COMPLETE)
        }
        // Execute the complete 24-step pipelines once, without changing their resolution or quality.
        render(DoorwayMotion.frame(3.0),fbos[1]); GL.glFinish(); ready=true
    }
    private fun loc(p: Int,n: String)=locations.getOrPut(p to n) { GL.glGetUniformLocation(p,n) }
    private fun scalar(p: Int,n: String,v: Double) { GL.glUniform1f(loc(p,n),v.toFloat()) }
    private fun bind(p: Int,name: String,t: Int,unit: Int) {
        GL.glActiveTexture(GL.GL_TEXTURE0+unit); GL.glBindTexture(GL.GL_TEXTURE_2D,t); GL.glUniform1i(loc(p,name),unit)
    }
    private fun uniforms(p: Int,f: DoorwayFrame) {
        GL.glUniform2f(loc(p,"uRes"),width.toFloat(),height.toFloat())
        GL.glUniform2f(loc(p,"uMap"),width/density/2,height/density/852)
        scalar(p,"uPd",density.toDouble())
        val values=arrayOf("uXf" to f.xf,"uO" to f.o,"uBreath" to f.breath,"uT" to f.dustT,"uGx" to f.gx,"uGy" to f.gy,"uGs" to f.gs,
            "uStir" to f.stir,"uLens" to f.lens,"uDust" to f.dust,"uTh" to f.th,"uGa" to f.ga,"uRoll" to f.roll,"uSwing" to f.swing,
            "uFlareP" to f.flareP,"uFlareS" to if(f.lens>0) f.flareS else 0.0,"uFlareX" to f.flareX)
        for((n,v) in values) scalar(p,n,v)
    }
    private fun render(f: DoorwayFrame,dest: Int) {
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER,fbos[0]); GL.glUseProgram(sceneProgram); uniforms(sceneProgram,f)
        for((i,n) in arrayOf("uP","uL","uG","uG2","uG3").withIndex()) bind(sceneProgram,n,art[i],i)
        GL.glDrawArrays(GL.GL_TRIANGLES,0,3)
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER,dest); GL.glUseProgram(lensProgram); uniforms(lensProgram,f)
        bind(lensProgram,"image",targets[0],5); GL.glDrawArrays(GL.GL_TRIANGLES,0,3)
    }
    override fun onDrawFrame(unused: GL10?) {
        if(!ready) return
        val p=packet
        if(p.fade==null) render(p.frame,0)
        else {
            render(DoorwayMotion.still(false),fbos[1]); render(DoorwayMotion.still(true),fbos[2])
            GL.glBindFramebuffer(GL.GL_FRAMEBUFFER,0); GL.glUseProgram(mixProgram)
            GL.glUniform2f(loc(mixProgram,"uRes"),width.toFloat(),height.toFloat()); scalar(mixProgram,"k",p.fade)
            bind(mixProgram,"a",targets[1],0); bind(mixProgram,"b",targets[2],1); GL.glDrawArrays(GL.GL_TRIANGLES,0,3)
        }

    }
}

private class DoorwayTypeView(context: Context): View(context) {
    var packet=DoorwayPacket()
    private val d=resources.displayMetrics.density
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG)
    private val titleFont=Typeface.createFromAsset(context.assets,"doorwaysplash/doorwaysplash_InstrumentSerif-Italic.ttf")
    private val medium=Typeface.createFromAsset(context.assets,"doorwaysplash/doorwaysplash_Inter-Medium.ttf")
    private val semibold=Typeface.createFromAsset(context.assets,"doorwaysplash/doorwaysplash_Inter-SemiBold.ttf")
    private val phrase="TAKE THE NEXT DOOR · ELSEWHERE · TAKE THE NEXT DOOR · ELSEWHERE · "
    private val title="Elsewhere"
    private val positions=FloatArray(title.length)
    private val widths=FloatArray(phrase.length)
    init {
        // Hardware Canvas supports shadows for these paths on API 28+. Keep the complete
        // software path on 26–27, where non-text shadow layers are not hardware accelerated.
        if(Build.VERSION.SDK_INT<28) setLayerType(LAYER_TYPE_SOFTWARE,null)
        contentDescription="Elsewhere. Weekend trips that start at your door."; importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_YES
        paint.typeface=titleFont; paint.textSize=78f
        val advances=FloatArray(title.length)
        paint.getTextRunAdvances(title.toCharArray(),0,title.length,0,title.length,false,advances,0)
        var x=0f; for(i in positions.indices) { positions[i]=x; x+=advances[i]-4 }
        paint.typeface=semibold; paint.textSize=15f; paint.isFakeBoldText=true
        for(i in widths.indices) widths[i]=paint.measureText(phrase,i,i+1)
        paint.isFakeBoldText=false
    }
    private fun color(r: Int,g: Int,b: Int,a: Double=1.0)=Color.argb((a.coerceIn(0.0,1.0)*255).roundToInt(),r,g,b)
    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas); canvas.save(); canvas.scale(d,d)
        val fade=packet.fade
        if(fade==null) drawUI(canvas,packet.frame)
        else {
            val n=canvas.saveLayerAlpha(0f,0f,width/d,height/d,((1-fade)*255).roundToInt()); drawUI(canvas,DoorwayMotion.still(false)); canvas.restoreToCount(n)
            val blend=Paint().apply { alpha=(fade*255).roundToInt(); xfermode=PorterDuffXfermode(PorterDuff.Mode.ADD) }
            val m=canvas.saveLayer(0f,0f,width/d,height/d,blend); drawUI(canvas,DoorwayMotion.still(true)); canvas.restoreToCount(m)
        }; canvas.restore()
    }
    private fun drawUI(c: Canvas,f: DoorwayFrame) {
        val w=width/d; val h=height/d; val sy=h/852; val ox=(w-393)/2; val o=f.open
        paint.reset(); paint.isAntiAlias=true; paint.isSubpixelText=true
        paint.shader=LinearGradient(0f,560*sy,0f,h,intArrayOf(color(18,8,6,0.0),color(18,8,6,.92),color(18,8,6,.96)),floatArrayOf(0f,.45f,1f),Shader.TileMode.CLAMP)
        c.drawRect(0f,560*sy,w,h,paint); paint.shader=null
        c.save(); c.translate(ox-4,176*sy); c.rotate((f.ring*180/PI).toFloat())
        val total=widths.sum(); var angle=0.0; val ta=.25+.75*o
        paint.typeface=semibold; paint.textSize=15f; paint.isFakeBoldText=true
        for(i in widths.indices) {
            val a=angle+PI*widths[i]/total; angle+=2*PI*widths[i]/total
            c.save(); c.translate((112*sin(a)).toFloat(),(-112*cos(a)).toFloat()); c.rotate((a*180/PI).toFloat())
            paint.color=color(255,215,168,ta); paint.setShadowLayer(14f/6,0f,0f,color(255,140,40,.8*o*ta))
            c.drawText(phrase,i,i+1,-widths[i]/2,0f,paint); c.restore()
        }; c.restore(); paint.isFakeBoldText=false; paint.clearShadowLayer()
        paint.typeface=titleFont; paint.textSize=78f
        for(i in positions.indices) {
            val k=((f.sw*1.3-i.toDouble()/title.length)*4).coerceIn(0.0,1.0)*f.titleMul; val a=.15+.85*k
            paint.color=color(255,242,228,a); if(k>0) paint.setShadowLayer((22.0/6*k).toFloat(),0f,0f,color(255,150,60,.9*k*a)) else paint.clearShadowLayer()
            c.drawText(title,i,i+1,ox+28+positions[i],702*sy,paint)
        }; paint.clearShadowLayer()
        paint.typeface=medium; paint.textSize=15f; paint.color=color(255,207,166,.35+.65*o)
        c.drawText("Weekend trips that start at your door.",ox+30,740*sy,paint)
        paint.color=color(255,122,26); if(o>0) paint.setShadowLayer((26.0/6*o).toFloat(),0f,0f,color(255,122,26,.7*o))
        c.drawRoundRect(ox+32,772*sy,ox+361,772*sy+58,29f,29f,paint); paint.clearShadowLayer()
        paint.typeface=semibold; paint.textSize=17f; paint.color=color(26,8,0)
        c.drawText("Open the door",w/2-paint.measureText("Open the door")/2,772*sy+35,paint)
    }
}
