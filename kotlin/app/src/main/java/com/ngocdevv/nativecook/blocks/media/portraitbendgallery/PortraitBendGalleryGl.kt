package com.ngocdevv.nativecook.blocks.media.portraitbendgallery

import android.content.Context
import android.graphics.*
import android.opengl.GLES30.*
import android.opengl.GLSurfaceView
import android.opengl.GLUtils
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

/** RGBA8 GLES surface on every supported Android version; full renderer quality remains fixed. */
internal class PortraitBendGalleryGlView(context: Context,val gpuReady: ()->Unit): GLSurfaceView(context) {
    private val engine=Engine(context.applicationContext) { post(gpuReady) }
    init { setEGLContextClientVersion(3); setEGLConfigChooser(8,8,8,8,0,0); preserveEGLContextOnPause=true; setRenderer(engine); renderMode=RENDERMODE_WHEN_DIRTY; importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO }
    val artReady get()=engine.artReady
    fun show(f: PortraitBendGalleryMotion.Frame,start: Double,input: Boolean) {
        engine.frame=f
        engine.gateStart=start
        engine.inputStarted=input
        requestRender()
    }
    private class Engine(val context: Context,val ready: ()->Unit): GLSurfaceView.Renderer {
        @Volatile var frame=PortraitBendGalleryMotion.Frame()
        @Volatile var artReady=false
        @Volatile var gateStart=-1.0
        @Volatile var inputStarted=false
        private var submitted=false
        private var warmed=false
        private fun skipWarm()=inputStarted || (gateStart>=0 && System.nanoTime()/1e6-gateStart>=1800)
        var program=0; var w=1; var h=1; var first=true
        private val locations=mutableMapOf<String,Int>()
        fun loc(n: String)=locations.getOrPut(n) { glGetUniformLocation(program,n) }
        fun compile(type: Int,source: String): Int {
            val s=glCreateShader(type); glShaderSource(s,source); glCompileShader(s); val ok=IntArray(1); glGetShaderiv(s,GL_COMPILE_STATUS,ok,0)
            check(ok[0]!=0) { "PortraitBendGallery shader: "+glGetShaderInfoLog(s) }; return s
        }
        override fun onSurfaceCreated(gl: GL10?,config: EGLConfig?) {
            val v=compile(GL_VERTEX_SHADER,"""#version 300 es
                void main(){gl_Position=vec4(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.,0.,1.);}
            """.trimIndent())
            val f=compile(GL_FRAGMENT_SHADER,PORTRAIT_BEND_GLSL)
            program=glCreateProgram(); glAttachShader(program,v); glAttachShader(program,f); glLinkProgram(program)
            val ok=IntArray(1); glGetProgramiv(program,GL_LINK_STATUS,ok,0); check(ok[0]!=0) { glGetProgramInfoLog(program) }
            glDeleteShader(v); glDeleteShader(f); locations.clear(); glUseProgram(program)
            var images=listOf("ines","mara","lou","noor").map { PortraitBendGalleryDrawing.image(context,it) }
            val levels=mutableListOf(images)
            for(level in 1..4) { images=images.map { Bitmap.createScaledBitmap(it,1024 shr level,1536 shr level,true) }; levels.add(images) }
            val ids=IntArray(4); glGenTextures(4,ids,0)
            for((i,level) in listOf(0,1,2,4).withIndex()) {
                val cw=1024 shr level; val ch=1536 shr level; val atlas=Bitmap.createBitmap(cw*4,ch,Bitmap.Config.ARGB_8888)
                val c=Canvas(atlas); val p=Paint(Paint.FILTER_BITMAP_FLAG)
                for(k in 0..3) { val r=Rect(k*cw,0,(k+1)*cw,ch); p.alpha=255; c.drawBitmap(levels[level][k],null,r,p)
                    if(level==1||level==2) { p.alpha=128; c.drawBitmap(levels[level+1][k],null,r,p) } }
                glActiveTexture(GL_TEXTURE0+i); glBindTexture(GL_TEXTURE_2D,ids[i])
                glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR); glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR)
                glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE); glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE)
                GLUtils.texImage2D(GL_TEXTURE_2D,0,atlas,0); atlas.recycle(); glUniform1i(loc("uA$i"),i)
            }
            levels.flatten().forEach { it.recycle() }; first=true; submitted=false; warmed=false; artReady=true
            glEnable(GL_BLEND); glBlendFunc(GL_ONE,GL_ONE_MINUS_SRC_ALPHA)
        }
        fun draw(f: PortraitBendGalleryMotion.Frame) {
            val d=context.resources.displayMetrics.density; val sy=h/d/852; val ox=(w/d-393*sy)/2
            glUseProgram(program); glViewport(0,0,w,h); glClearColor(97/255f,64/255f,45/255f,1f); glClear(GL_COLOR_BUFFER_BIT)
            glUniform2f(loc("uResolution"),w.toFloat(),h.toFloat()); glUniform1f(loc("uDensity"),d)
            glUniform2f(loc("uOrigin"),ox,0f); glUniform1f(loc("uScale"),sy)
            glUniform1f(loc("uSamples"),4f); glUniform1f(loc("uFloor"),0f)
            glUniform1f(loc("uDust"),f.dust.toFloat()); glUniform1f(loc("uGrain"),f.grain.toFloat()); glUniform1f(loc("uFlash"),f.flash.toFloat())
            fun scene(s: PortraitBendGalleryMotion.Scene,alpha: Double) {
                glUniform1f(loc("uRot"),(PortraitBendGalleryMotion.mod(s.rot)*0.205).toFloat()); glUniform1f(loc("uRotV"),(s.speed.coerceIn(-4.8,4.8)*0.205).toFloat())
                glUniform1f(loc("uShift"),PortraitBendGalleryMotion.mod(s.shift).toFloat()); glUniform1f(loc("uZoom"),s.zoom.toFloat()); glUniform1f(loc("uAlpha"),alpha.toFloat())
                glDrawArrays(GL_TRIANGLES,0,3)
            }
            scene(f.a,1.0); f.b?.let { scene(it,f.mix) }
        }
        override fun onSurfaceChanged(gl: GL10?,width: Int,height: Int) {
            w=width; h=height
        }
        private fun warm() {
            // Compile and actually execute the first, turn, flash and translucent paths off screen at full size.
            val fb=IntArray(1); val tex=IntArray(1); glGenFramebuffers(1,fb,0); glGenTextures(1,tex,0)
            glActiveTexture(GL_TEXTURE4); glBindTexture(GL_TEXTURE_2D,tex[0]); glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,w,h,0,GL_RGBA,GL_UNSIGNED_BYTE,null)
            glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR); glBindFramebuffer(GL_FRAMEBUFFER,fb[0]); glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,tex[0],0)
            for(f in listOf(PortraitBendGalleryMotion.loopFrame(0.0),PortraitBendGalleryMotion.loopFrame(1.0),PortraitBendGalleryMotion.loopFrame(1.5),PortraitBendGalleryMotion.stillFrame(1.05))) {
                if(skipWarm()) break
                draw(f); glFinish()
            }
            glFinish(); glBindFramebuffer(GL_FRAMEBUFFER,0); glDeleteFramebuffers(1,fb,0); glDeleteTextures(1,tex,0)
        }
        override fun onDrawFrame(gl: GL10?) {
            if(gateStart<0) return
            if(!warmed) {
                if(!skipWarm()) warm()
                warmed=true
            }
            // GLSurfaceView swaps after onDrawFrame returns. A second draw follows that swap.
            if(first && submitted) { first=false; ready() }
            draw(frame); glFinish()
            submitted=true
        }
    }
}
