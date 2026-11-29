package com.ngocdevv.nativecook.blocks.media.portraitbendgallery

import kotlin.math.*

/** Numeric port of cbe5634a6; the display clock never runs through a covered startup. */
internal class PortraitBendGalleryMotion {
    data class Scene(val rot: Double=0.0,val speed: Double=0.0,val shift: Double=0.0,val zoom: Double=0.0)
    data class Frame(val a: Scene=Scene(),val b: Scene?=null,val mix: Double=0.0,val flash: Double=0.0,val dust: Double=0.0,val grain: Double=0.0,val pill: Double=0.0)
    data class Fade(val from: Scene,val to: Scene,val at: Double)
    companion object {
        private const val RESUME_GAP_NANOS = 1_000_000_000L
        val names=listOf("Inès, in rust","Mara, champagne","Lou, in tulle","Noor, velvet")
        val numbers=listOf(7,12,19,23)
        fun clamp(x: Double)=x.coerceIn(0.0,1.0)
        fun seg(x: Double,a: Double,b: Double)=clamp((x-a)/(b-a))
        fun mod(x: Double,n: Double=4.0)=x-n*floor(x/n)
        fun back(x: Double)=if(x<=0) 0.0 else if(x>=1) 1.0 else 1+2.1*(x-1).pow(3)+1.1*(x-1).pow(2)
        fun ease(x: Double)=if(x<0.5) 2*x*x else 1-(-2*x+2).pow(2)/2
        fun rot(t: Double)=listOf(0.9,2.9,4.9,6.9).sumOf { back(seg(t,it,it+0.85)) }
        fun speed(t: Double)=(rot(t)-rot(max(0.0,t-0.01)))/0.01
        fun loopFrame(time: Double,free: Double=time): Frame {
            val t=mod(time,8.0); val freeClock=mod(free,8.0); val end=exp(-6*0.505)
            val flash=listOf(0.9,2.9,4.9,6.9).maxOf { val x=t-it-0.85*0.7; if(x>0&&x<0.505) (exp(-6*x)-end)/(1-end) else 0.0 }
            return Frame(a=Scene(rot(t),speed(t)),flash=flash,dust=freeClock,grain=mod(freeClock*7,1.0))
        }
        fun stillFrame(time: Double): Frame {
            val t=mod(time,8.0); var n=0.0; var mix=0.0
            listOf(0.9,2.9,4.9,6.9).forEachIndexed { i,a -> if(t>=a) { n=(i+1).toDouble(); mix=seg(t,a,a+0.3) } }
            val fading=n>0&&mix<1
            return Frame(a=Scene(shift=if(fading) n-1 else mod(n)),b=if(fading) Scene(shift=n) else null,mix=if(fading) mix else 0.0)
        }
        fun caption(s: Scene): Pair<Int,Double> { val n=floor(s.rot+0.5); return mod(n+s.shift).toInt() to (1-clamp(abs(s.rot-n)*2.2)) }
        fun alphas(f: Frame): Pair<Double,DoubleArray> {
            val za=f.a.zoom; val zb=f.b?.zoom?:za
            val ui=if(f.b==null) 1-za else (1-f.mix)*(1-za)+f.mix*(1-zb)
            val caps=DoubleArray(4); val (ka,aa)=caption(f.a)
            if(f.b==null) caps[ka]=aa*ui else {
                val (kb,ab)=caption(f.b)
                if(ka==kb) caps[ka]=aa*(1-f.mix)*(1-za)+ab*f.mix*(1-zb)
                else { caps[ka]=aa*(1-clamp(f.mix/0.4))*(1-za); caps[kb]=ab*clamp((f.mix-0.6)/0.4)*(1-zb) }
            }
            return (if(ui<=0.001) 0.0 else ui) to caps
        }
    }
    var hold=true; var started=false; var armed=false
    var phase=0; var onTime=0; var reveal=0.0; var gateLast=-1.0
    var gateStart=-1.0
        private set
    var inputStarted=false
        private set
    private var lastFrameNanos: Long?=null
    fun beginInput(timeNanos: Long) {
        if(hold) { now=timeNanos/1e6; lastFrameNanos=timeNanos; hold=false; inputStarted=true }
    }
    var now=0.0; var mode=0; var t=0.0; var freeClock=0.0
    var pos=0.0; var vel=0.0; var rv=0.0; var down=false; var downAt=0.0; var grab=0.0; var lastTouch=0.0
    var spring=false; var target=0.0; var home=false; var h0=0.0; var h1=0.0; var hAt=0.0; var hDur=0.0
    var open=false; var zFrom=0.0; var zAt=-1e9; var seen=0.0; var tickAt=-1e9; var ticks=0; var taps=0; var pill=0.0
    var rmTouched=false; var rmScene=Scene(); var fade: Fade?=null; var next: Scene?=null; var out=Frame()
    fun zoom()=zFrom+((if(open) 1.0 else 0.0)-zFrom)*ease(seg(now,zAt,zAt+400))
    fun changeOpen(value: Boolean) { if(open!=value) { zFrom=zoom(); open=value; zAt=now; taps++ } }
    fun setStill(on: Boolean) {
        if(on==(mode==2)) return
        mode=if(on) 2 else 0; t=0.0; down=false; spring=false; home=false; open=false; zFrom=0.0; zAt=-1e9
        rmTouched=false; rmScene=Scene(); fade=null; next=null
    }
    fun fadeTo(s: Scene) {
        if(fade?.let { now-it.at<300 }==true) { next=s; rmScene=s; return }
        fade=Fade(fade?.to?:rmScene,s,now); rmScene=s
    }
    fun tick() { if(now-tickAt>=100) { ticks++; tickAt=now } }
    fun takeOver() { if(mode==0) { pos=rot(t); vel=speed(t); rv=vel; mode=1; seen=floor(pos+0.5) }; home=false }
    fun touchDown() {
        if(hold) return
        down=true; downAt=now; lastTouch=now
        if(mode==2) {
            if(!rmTouched) { val f=stillFrame(t); rmScene=f.b?:f.a; fade=f.b?.let { Fade(f.a,it,now-f.mix*300) }; rmTouched=true }; return
        }
        takeOver(); spring=false; grab=pos
    }
    fun drag(dx: Double) { if(hold) return; lastTouch=now; if(mode==1&&!open) pos=grab-dx/246 }
    fun touchUp(vx: Double,dx: Double,moved: Boolean) {
        if(hold) return
        down=false; lastTouch=now
        if(mode==2) { if(moved&&!open&&abs(dx)>40) { fadeTo(rmScene.copy(shift=rmScene.shift+if(dx<0) 1 else -1)); tick() }; return }
        if(mode!=1) return
        vel=if(moved&&!open) -vx/246 else 0.0; target=floor(pos+vel*0.3+0.5); spring=true
    }
    fun tap(x: Double,y: Double,pill: Boolean) {
        if(hold) return
        val centre=x>=83.5&&x<=309.5&&y>=150&&y<=661
        if(mode==2) { val s=rmScene; if(s.zoom>0.5) fadeTo(s.copy(zoom=0.0)) else if(centre||pill) fadeTo(s.copy(zoom=1.0)) else return; taps++; return }
        if(open) changeOpen(false) else if(centre||pill) { changeOpen(true); target=floor(pos+0.5); spring=true }
    }
    fun openGallery() { if(hold) return; touchDown(); tap(-1.0,-1.0,true); touchUp(0.0,0.0,false) }
    fun adjust(d: Double) {
        if(hold) return
        lastTouch=now
        if(mode==2) { touchDown(); down=false; fadeTo(rmScene.copy(shift=rmScene.shift+d)); tick(); return }
        takeOver(); target=(if(spring) target else floor(pos+0.5))+d; spring=true
    }
    fun stepTouch(dt: Double) {
        val prev=pos
        if(!down) {
            if(spring) {
                val n=max(1,ceil(dt*240).toInt()); val h=dt/n; val w=2*PI/0.55
                repeat(n) { vel+=(-w*w*(pos-target)-2*0.75*w*vel)*h; pos+=vel*h }
                if(abs(pos-target)<1e-4&&abs(vel)<1e-3) { pos=target; vel=0.0; spring=false }
            } else if(home) {
                val u=seg(now,hAt,hAt+hDur*1000); pos=h0+(h1-h0)*back(u)
                if(u>=1) { home=false; mode=0; t=0.0; pos=0.0; rv=0.0; return }
            }
        }
        val r=floor(pos+0.5); if(r!=seen) { if(down||spring) tick(); seen=r }
        val inst=if(dt>0) (pos-prev)/dt else 0.0; rv=if(down) rv*0.5+inst*0.5 else inst
        if(!down&&!spring&&!home&&now-lastTouch>=2000) {
            if(open) { changeOpen(false); taps-- } else if(zoom()<=0) {
                val to=4*floor(pos/4+0.5)
                if(abs(to-pos)<1e-6) { mode=0; t=0.0; pos=0.0; rv=0.0 }
                else { home=true; h0=pos; h1=to; hAt=now; hDur=0.85+0.3*max(0.0,abs(to-pos)-1) }
            }
        }
    }
    fun stepStill(loopElapsed: Double,autoPlay: Boolean): Frame {
        if(!rmTouched) { if(autoPlay) t=mod(t+loopElapsed,8.0); return stillFrame(t) }
        fade?.let { if(now-it.at>=300) { val shown=it.to; fade=next?.let { n -> Fade(shown,n,now) }; next=null } }
        if(!down&&fade==null&&now-lastTouch>=2000) {
            if(rmScene.zoom>0) fadeTo(rmScene.copy(zoom=0.0)) else if(mod(rmScene.shift)!=0.0) fadeTo(Scene())
            else { rmTouched=false; t=0.0; rmScene=Scene(); return stillFrame(0.0) }
        }
        return Frame(a=fade?.from?:rmScene,b=fade?.to,mix=fade?.let { seg(now,it.at,it.at+300) }?:0.0)
    }
    fun step(frameTimeNanos: Long,autoPlay: Boolean,artReady: Boolean=true) {
        val previous=if(started) min(lastFrameNanos ?: frameTimeNanos,frameTimeNanos) else frameTimeNanos
        lastFrameNanos=frameTimeNanos; started=true
        val time=frameTimeNanos/1e6
        if(hold) { now=time; out=(if(mode==2) stillFrame(0.0) else loopFrame(0.0)).copy(pill=pill) }
        else {
            val elapsed=(time-previous/1e6)/1000
            val dt=min(0.05, elapsed)
            // Compare integer timestamps before rounding can move the 1 s boundary.
            val gapNanos=frameTimeNanos-previous
            val loopElapsed=when {
                gapNanos < RESUME_GAP_NANOS -> elapsed
                gapNanos == RESUME_GAP_NANOS -> 1.0
                else -> 0.0
            }
            now=time
            if(mode==2) out=stepStill(loopElapsed,autoPlay && phase==2) else {
                if(mode==1) { freeClock=mod(freeClock+dt,8.0); stepTouch(dt) }
                else if(autoPlay && phase==2) { freeClock=mod(freeClock+loopElapsed,8.0) }
                if(mode==0) { if(autoPlay && phase==2) t=mod(t+loopElapsed,8.0); out=loopFrame(t,freeClock) }
                else out=Frame(a=Scene(pos,rv,zoom=zoom()),dust=freeClock,grain=mod(freeClock*7,1.0))
            }; out=out.copy(pill=pill)
        }
        if(!artReady) return
        if(gateStart<0) gateStart=time
        val gap=if(gateLast<0) -1.0 else time-gateLast; gateLast=time
        if(phase==0) { if(armed) { onTime=if(gap>=0&&gap<=50) onTime+1 else 0; if(onTime>=3 || inputStarted || time-gateStart>=1800) phase=1 }; reveal=0.0 }
        else if(phase==1) { val k=reveal+min(max(gap,0.0),1000.0/60)/1000/0.2; reveal=if(k>=1-1e-6) 1.0 else k; if(reveal==1.0) phase=2 }
        if(phase==2) hold=false
    }
}
