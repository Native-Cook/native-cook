package com.ngocdevv.nativecook.blocks.splash.doorwaysplash

import kotlin.math.*

internal data class DoorwayFrame(
    var th: Double = 0.0, var dustT: Double = 0.0, var gx: Double = 515.0, var gy: Double = 1000.0,
    var gs: Double = .34, var ga: Double = 0.0, var roll: Double = 0.0, var swing: Double = 0.0,
    var breath: Double = 1.0, var stir: Double = 0.0, var flareP: Double = 1.0, var flareS: Double = 0.0,
    var flareX: Double = 0.0, var ring: Double = 0.0, var sw: Double = 0.0, var titleMul: Double = 1.0,
    var lens: Double = 1.0, var dust: Double = 1.0,
) {
    val xf get() = DoorwayMotion.freeX(th)
    val o get() = ((714-xf)/408).coerceIn(0.0,1.0)
    val open get() = min(1.0,th/1.4)
}

// A direct port of ds-motion.ts: a live door driver and play clock preserve the pose on takeover.
internal class DoorwayMotion {
    companion object {
        const val LOOP = 6.0
        private const val RESUME_GAP_NANOS = 1_000_000_000L
        fun seg(t: Double,a: Double,b: Double) = ((t-a)/(b-a)).coerceIn(0.0,1.0)
        fun io(x: Double) = if(x<.5) 2*x*x else 1-(-2*x+2).pow(2)/2
        fun oc(x: Double) = 1-(1-x).pow(3)
        fun smooth(x: Double) = x*x*(3-2*x)
        fun freeX(th: Double) = 512+(-206+408*cos(th))*1500/(1500+408*sin(th))
        fun curve(x: Double) = 1.4*oc(x)+.06*sin(x*PI)*x
        fun theta(t: Double): Double = when {
            t<.4 -> 0.0; t<1.9 -> curve(seg(t,.4,1.9)); t<5 -> 1.4
            t<5.8 -> 1.4*(1-io(seg(t,5.0,5.8))); else -> 0.0
        }
        fun frame(t: Double,th: Double = theta(t),still: Boolean = false): DoorwayFrame {
            val k = when {
                t<.9 -> 0.0; t<3.2 -> io(seg(t,.9,3.2))*.75
                t<4.9 -> .75+.25*seg(t,3.2,4.9); t<5.6 -> 1+1.4*seg(t,4.9,5.6).pow(1.6); else -> 0.0
            }
            val f = DoorwayFrame(th=th,dustT=t,ring=t*PI/6,gx=515+25*k,gy=1000+290*k,gs=.34+.44*k)
            f.ga = when { t<.75 -> 0.0; t<1.1 -> seg(t,.75,1.1); t<5.25 -> 1.0; t<5.6 -> 1-seg(t,5.25,5.6); else -> 0.0 }
            if(!still && t>.9 && t<5.6) {
                val ph=max(0.0,t-.9)*PI/1.15
                f.gx+=sin(ph)*6*f.gs; f.gy-=abs(sin(ph))*16*f.gs
                f.roll=sin(ph)*.021; f.swing=sin(ph+.6)*.045
            }
            f.breath=if(still || t<3.2 || t>4.9) 1.0 else 1+.14*sin((t-3.2)/1.7*PI*4)
            f.stir=if(still || t<1.5) 0.0 else if(t<4.9) min(1.0,(t-1.5)/1.2) else max(0.0,1-(t-4.9)/.6)
            f.flareS=if(still) 0.0 else smooth(seg(t,3.35,3.45))*(1-smooth(seg(t,4.55,4.65)))
            f.flareP=1-f.flareS; f.flareX=seg(t,3.4,4.6); f.sw=seg(t,1.6,3.0)
            f.titleMul=if(t<5.4) 1.0 else 1-seg(t,5.4,5.9)
            if(still) { f.lens=0.0; f.dust=0.0; f.dustT=0.0; f.ring=0.0 }
            return f
        }
        fun still(open: Boolean) = frame(if(open) 3.2 else 0.0,if(open) 1.4 else 0.0,true)
    }
    enum class Mode { AUTO,LIVE,STILL }
    enum class Driver { FOLLOW,TWEEN,DRAG,SPRING,HOLD }
    var mode=Mode.AUTO; var driver=Driver.HOLD
    var t=0.0; var pt=0.0; var th=0.0; var velocity=0.0; var clock=0.0; var ring=0.0
    var ringOff=0.0; var dustOff=0.0; var idle=0.0
    private var lastFrameNanos: Long?=null
    var playing=false; var fresh=false; var touching=false; var armed=true
    var tw0=0.0; var tw1=0.0; var twDur=1.0; var twAge=0.0; var twOpen=false; var target=0.0; var edge0=714.0
    var fade=0.0; var fadeOpen=true; var fadeWait=.4
    var onThud: () -> Unit = {}; var onStep: () -> Unit = {}
    var out=DoorwayFrame()
    fun reduced(enabled: Boolean) {
        if(enabled && mode!=Mode.STILL) { mode=Mode.STILL; fade=0.0; fadeOpen=true; fadeWait=.4 }
        else if(!enabled && mode==Mode.STILL) { mode=Mode.AUTO; t=0.0; lastFrameNanos=null; ringOff=0.0; dustOff=0.0 }
    }
    fun takeOver() {
        if(mode!=Mode.AUTO) return
        mode=Mode.LIVE; pt=t; th=theta(t); playing=t>=.4 && t<5.9
        driver=if(t>=.4 && t<1.9) Driver.FOLLOW else Driver.HOLD
        clock=t+dustOff; ring=t*PI/6+ringOff; velocity=0.0; fresh=true; armed=th<1.39
    }
    fun tween(to: Double,duration: Double,opening: Boolean=false) {
        driver=Driver.TWEEN; tw0=th; tw1=to; twDur=max(.05,duration); twAge=0.0; twOpen=opening
    }
    val opening get() = when(driver) { Driver.FOLLOW -> true; Driver.TWEEN -> tw1>tw0; Driver.SPRING -> target>0; else -> th>.7 }
    fun openDoor() {
        if(!(playing && pt>.75 && pt<5.6)) {
            var a=0.0; var b=1.0
            repeat(24) { val m=(a+b)/2; if(curve(m)<th) a=m else b=m }
            pt=if(th<=0) .4 else .4+1.5*a; playing=true
            if(pt<1.9 && abs(theta(pt)-th)<.02) { driver=Driver.FOLLOW; return }
        }
        tween(1.4,1.5*(1-th/1.4),true)
    }
    fun tap() {
        if(mode==Mode.STILL) { fadeOpen=!fadeOpen; fadeWait=0.0; return }
        takeOver(); val first=fresh; fresh=false; idle=0.0
        if(!first && opening) tween(0.0,.8*th/1.4) else openDoor()
    }
    fun down() { touching=true; idle=0.0; takeOver() }
    fun up() { touching=false; idle=0.0 }
    fun dragStart() { if(mode!=Mode.LIVE) return; fresh=false; driver=Driver.DRAG; edge0=freeX(th); velocity=0.0 }
    fun drag(dx: Double) {
        if(driver!=Driver.DRAG) return
        val lo=freeX(1.4); val x=edge0+dx/(568.0/1024); val q=x.coerceIn(lo,714.0)
        var a=0.0; var b=PI/2
        repeat(28) { val m=(a+b)/2; if(freeX(m)>q) a=m else b=m }; th=(a+b)/2
        if(x>714) th-=.08*(1-exp(-(x-714)/120)); if(x<lo) th+=.08*(1-exp(-(lo-x)/120))
    }
    fun release(vx: Double) {
        if(driver!=Driver.DRAG) return
        velocity=-vx/((714-freeX(1.4))*568/1024)*1.4
        val open=vx< -300 || (vx<=300 && th>.7); driver=Driver.SPRING; target=if(open) 1.4 else 0.0
        if(open && !(playing && pt>.75 && pt<5.6)) { pt=.75; playing=true }
    }
    fun advance(frameTimeNanos: Long,autoPlay: Boolean) {
        val previous=min(lastFrameNanos ?: frameTimeNanos,frameTimeNanos)
        val gapNanos=frameTimeNanos-previous
        val elapsed=frameTimeNanos/1e9-previous/1e9
        val dt=min(0.1, elapsed)
        lastFrameNanos=frameTimeNanos
        if(mode==Mode.STILL) {
            if(fadeWait>0) fadeWait=max(0.0,fadeWait-dt) else fade=(fade+if(fadeOpen) dt/.4 else -dt/.4).coerceIn(0.0,1.0)
            out=still(false); return
        }
        if(mode==Mode.AUTO) {
            // Skip long gaps in autoplay. Interaction and still fades use the capped step.
            if(autoPlay && gapNanos<=RESUME_GAP_NANOS) {
                val loopElapsed=if(gapNanos==RESUME_GAP_NANOS) 1.0 else elapsed
                t=(t+loopElapsed)%LOOP
            }
            out=frame(t); out.ring+=ringOff; out.dustT+=dustOff; return
        }
        clock+=dt; ring+=dt*PI/6
        val shut=!opening && pt>.4 && frame(pt).gy<=1064
        if(playing && !shut) {
            val before=pt; pt=min(5.9,pt+dt)
            for(n in 1..4) { val s=.9+n*1.15; if(s<5.6 && before<s && pt>=s) onStep() }
            if(pt>=5.9) playing=false
        }
        val before=th
        when(driver) {
            Driver.FOLLOW -> { th=if(pt>=1.9) 1.4 else theta(pt); if(pt>=1.9) driver=Driver.HOLD }
            Driver.TWEEN -> { twAge+=dt; val x=seg(twAge,0.0,twDur); th=tw0+(tw1-tw0)*(if(twOpen) oc(x) else io(x)); if(x>=1) driver=Driver.HOLD }
            Driver.SPRING -> {
                val w=2*PI/.45; val h=min(dt,1.0/30); velocity+=(-w*w*(th-target)-1.6*w*velocity)*h; th+=velocity*h
                if(abs(th-target)<.0005 && abs(velocity)<.01) { th=target; velocity=0.0; driver=Driver.HOLD }
            }
            else -> Unit
        }
        if(armed && before<1.399 && th>=1.399) { onThud(); armed=false }; if(th<.7) armed=true
        if(shut && th<=.0005 && driver==Driver.HOLD) { pt=0.0; playing=false }
        if(!touching) idle+=dt
        if(autoPlay && !touching && idle>=2 && !playing) {
            if(th>.0005 && driver==Driver.HOLD) tween(0.0,.8*th/1.4)
            else if(th<=.0005 && driver==Driver.HOLD) {
                mode=Mode.AUTO; t=0.0; th=0.0; ringOff=ring; dustOff=clock
                out=frame(0.0); out.ring=ring; out.dustT=clock; return
            }
        }
        out=frame(pt,th); out.dustT=clock; out.ring=ring
    }
}
