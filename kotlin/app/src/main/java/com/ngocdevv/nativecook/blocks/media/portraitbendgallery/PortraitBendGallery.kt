package com.ngocdevv.nativecook.blocks.media.portraitbendgallery

import android.content.Context
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.*
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.currentStateAsState
import java.util.concurrent.Executors
import kotlin.math.hypot

@Composable
fun PortraitBendGallery(autoPlay: Boolean=false) {
    val context=LocalContext.current
    val surface=remember { PortraitBendGalleryView(context) }
    val lifecycle=LocalLifecycleOwner.current.lifecycle
    val state by lifecycle.currentStateAsState()
    val active=state.isAtLeast(Lifecycle.State.STARTED)
    DisposableEffect(surface,lifecycle) {
        val observer=object: ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) { surface.readReduced() }
        }
        context.contentResolver.registerContentObserver(Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE),false,observer)
        val resumeObserver=LifecycleEventObserver { _, event ->
            if(event==Lifecycle.Event.ON_RESUME) surface.readReduced()
        }
        lifecycle.addObserver(resumeObserver)
        onDispose { lifecycle.removeObserver(resumeObserver); context.contentResolver.unregisterContentObserver(observer); }
    }
    DisposableEffect(surface) {
        onDispose { surface.close() }
    }
    SideEffect { surface.autoPlay=autoPlay; surface.running=active }
    AndroidView(factory={ surface },modifier=Modifier.fillMaxSize())
}

/** Static copy and controls are staged beneath the poster; the reveal mutates only opacity. */
internal class PortraitBendGalleryView(context: Context): FrameLayout(context),Choreographer.FrameCallback {
    val core=PortraitBendGalleryMotion()
    var autoPlay=false
    private var room: PortraitBendGalleryGlView?=null
    private val base=ImageView(context); private val pressed=ImageView(context)
    private val captions=(0..3).map { ImageView(context) }; private val poster=ImageView(context)
    private val controls=FrameLayout(context); private val gallery=PortraitBendGalleryAdjustable(context,core)
    private val header=View(context); private val button=android.widget.Button(context).apply { background=null; minWidth=0; minHeight=0; setPadding(0,0,0,0) }
    private val executor=Executors.newSingleThreadExecutor()
    private var preparing=false; private var preparedW=0; private var preparedH=0
    private var scheduled=false
    private var disposed=false
    var running=false
        set(value) {
            if(field==value) return
            field=value
            if(value) { room?.onResume(); schedule() } else { Choreographer.getInstance().removeFrameCallback(this); scheduled=false; room?.onPause() }
        }
    init {
        setBackgroundColor(PortraitBendGalleryDrawing.mean)
        for(v in listOf(base,pressed)+captions+poster) { v.scaleType=ImageView.ScaleType.FIT_XY; v.importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO; addView(v,LayoutParams(-1,-1)) }
        addView(controls,LayoutParams(-1,-1)); controls.addView(gallery); controls.addView(header); controls.addView(button)
        header.contentDescription="Muse, Studio 8. Women we shot. 48 portraits, drag the arc."
        if(android.os.Build.VERSION.SDK_INT>=28) header.isAccessibilityHeading=true
        button.contentDescription="Open gallery"; button.isClickable=true; button.setOnClickListener { core.beginInput(System.nanoTime()/1e6); core.openGallery() }
        gallery.contentDescription="Portraits"; gallery.isFocusable=true
        controls.setOnTouchListener { _,event -> touch(event) }
        // Children expose semantic hit regions; all raw gestures use the same parent state machine.
        button.setOnTouchListener { _,event -> touch(event,button.left.toFloat(),button.top.toFloat()) }
        gallery.setOnTouchListener { _,event -> touch(event,gallery.left.toFloat(),gallery.top.toFloat()) }
    }
    fun readReduced() { core.setStill(Settings.Global.getFloat(context.contentResolver,Settings.Global.ANIMATOR_DURATION_SCALE,1f)==0f) }
    fun close() { disposed=true; room?.preserveEGLContextOnPause=false; running=false; executor.shutdown() }
    private fun schedule() { if(running&&isAttachedToWindow&&!scheduled) { scheduled=true; Choreographer.getInstance().postFrameCallback(this) } }
    override fun onAttachedToWindow() { super.onAttachedToWindow(); if(running&&!disposed) { room?.preserveEGLContextOnPause=true; room?.onResume() }; schedule() }
    override fun onDetachedFromWindow() { Choreographer.getInstance().removeFrameCallback(this); scheduled=false; room?.preserveEGLContextOnPause=false; room?.onPause(); super.onDetachedFromWindow() }
    override fun onSizeChanged(w: Int,h: Int,oldw: Int,oldh: Int) {
        super.onSizeChanged(w,h,oldw,oldh); if(w>0&&h>0&&(w!=preparedW||h!=preparedH)&&!preparing) prepare(w,h)
    }
    override fun onLayout(changed: Boolean,l: Int,t: Int,r: Int,b: Int) {
        super.onLayout(changed,l,t,r,b); val d=resources.displayMetrics.density; val sy=height/d/852; val ox=(width/d-393*sy)/2
        fun place(v: View,x: Float,y: Float,w: Float,h: Float) { v.layout((x*d).toInt(),(y*d).toInt(),((x+w)*d).toInt(),((y+h)*d).toInt()) }
        place(gallery,ox+83.5f*sy,150*sy,226*sy,511*sy)
        place(header,20f,630*sy,250f,145*sy); place(button,210f,782*sy,153f,52f)
    }
    private fun prepare(w: Int,h: Int) {
        preparing=true; val d=resources.displayMetrics.density
        executor.execute {
            val scene=PortraitBendGalleryDrawing.image(context,"still-scene"); val atlas=PortraitBendGalleryDrawing.image(context,"still-ui")
            val still=PortraitBendGalleryDrawing.poster(w,h,d,scene,atlas); scene.recycle(); atlas.recycle()
            post {
                if(disposed) return@post
                poster.setImageBitmap(still)
                // Wait for a poster draw before creating the GL surface and compiling its program.
                postOnAnimation {
                    executor.execute {
                        val ui=PortraitBendGalleryDrawing.copy(context,w,h,d); val down=PortraitBendGalleryDrawing.copy(context,w,h,d,pressed=true)
                        val caps=(0..3).map { PortraitBendGalleryDrawing.copy(context,w,h,d,it) }
                        post {
                            if(disposed) return@post
                            base.setImageBitmap(ui); pressed.setImageBitmap(down); pressed.alpha=0f
                            for(k in 0..3) { captions[k].setImageBitmap(caps[k]); captions[k].alpha=if(k==0) 1f else 0f }
                            val gl=PortraitBendGalleryGlView(context) { core.armed=true }
                            room=gl; addView(gl,0,LayoutParams(-1,-1)); gl.measure(MeasureSpec.makeMeasureSpec(w,MeasureSpec.EXACTLY),MeasureSpec.makeMeasureSpec(h,MeasureSpec.EXACTLY)); gl.layout(0,0,w,h); if(running) gl.onResume() else gl.onPause()
                            preparedW=w; preparedH=h; preparing=false
                        }
                    }
                }
            }
        }
    }
    private var ticks=0; private var taps=0; private var caption=-1
    override fun doFrame(time: Long) {
        scheduled=false; if(!running) return
        val gl=room
        core.step(time/1e6,autoPlay,gl?.artReady==true)
        val f=core.out
        gl?.show(f,core.gateStart,core.inputStarted)
        val (ui,caps)=PortraitBendGalleryMotion.alphas(f)
        base.alpha=if(f.pill>0) 0f else ui.toFloat(); pressed.alpha=if(f.pill>0) ui.toFloat() else 0f
        for(k in 0..3) captions[k].alpha=caps[k].toFloat(); poster.alpha=(1-core.reveal).toFloat()
        val k=PortraitBendGalleryMotion.caption(if(f.b!=null&&f.mix>0.5) f.b else f.a).first
        if(k!=caption) { caption=k; gallery.contentDescription="Portrait ${PortraitBendGalleryMotion.numbers[k]} of 48, ${PortraitBendGalleryMotion.names[k]}" }
        if(ticks!=core.ticks) { ticks=core.ticks; performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
        if(taps!=core.taps) { taps=core.taps; performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY) }
        schedule()
    }
    private var accepted=false; private var startX=0f; private var startY=0f; private var moved=false; private var onPill=false; private var tracker: VelocityTracker?=null
    private fun touch(event: MotionEvent,offsetX: Float=0f,offsetY: Float=0f): Boolean {
        val d=resources.displayMetrics.density; val sy=height/d/852; val ox=(width/d-393*sy)/2
        val x=(event.x+offsetX)/d; val y=(event.y+offsetY)/d
        when(event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                core.beginInput(System.nanoTime()/1e6); accepted=true; startX=x; startY=y; moved=false; onPill=x>=210&&x<=363&&y>=782*sy&&y<=782*sy+52
                tracker?.recycle(); tracker=VelocityTracker.obtain().also { it.addMovement(event) }
                if(accepted) { core.touchDown(); core.pill=if(onPill) 1.0 else 0.0 }
            }
            MotionEvent.ACTION_MOVE -> if(accepted) {
                tracker?.addMovement(event); if(hypot(x-startX,y-startY)>=8) { moved=true; core.pill=0.0 }
                if(moved) core.drag(((x-startX)/sy).toDouble())
            }
            MotionEvent.ACTION_UP,MotionEvent.ACTION_CANCEL -> {
                if(accepted) {
                    tracker?.addMovement(event); tracker?.computeCurrentVelocity(1000)
                    if(!moved&&core.now-core.downAt<300&&event.actionMasked==MotionEvent.ACTION_UP) core.tap(((startX-ox)/sy).toDouble(),(startY/sy).toDouble(),onPill)
                    core.pill=0.0; core.touchUp(if(event.actionMasked==MotionEvent.ACTION_UP) (tracker?.xVelocity?:0f)/d/sy.toDouble() else 0.0,((x-startX)/sy).toDouble(),moved)
                }; accepted=false; tracker?.recycle(); tracker=null
            }
        }; return true
    }
}
private class PortraitBendGalleryAdjustable(context: Context,val core: PortraitBendGalleryMotion): View(context) {
    override fun onInitializeAccessibilityNodeInfo(info: android.view.accessibility.AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info); info.className="android.widget.SeekBar"
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD)
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD)
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK)
    }
    override fun performAccessibilityAction(action: Int,args: android.os.Bundle?): Boolean = when(action) {
        android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_FORWARD -> { core.beginInput(System.nanoTime()/1e6); core.adjust(1.0); true }
        android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD -> { core.beginInput(System.nanoTime()/1e6); core.adjust(-1.0); true }
        android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK -> { core.beginInput(System.nanoTime()/1e6); core.openGallery(); true }
        else -> super.performAccessibilityAction(action,args)
    }
}
