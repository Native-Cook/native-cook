package com.ngocdevv.nativecook.blocks.progress.rebuildfundprogress

import kotlin.math.*

internal data class RebuildFundFrame(
    var prog: Double=.18, var night: Double=0.0, var fund: Double=0.0, var hit: Double=0.0, var swap: Double=0.0,
    var on: DoubleArray=DoubleArray(25), var orbs: DoubleArray=DoubleArray(7) { -1.0 },
    var t: Double=0.0, var cloud: Double=0.0, var rain: Double=1.0,
    var hx: Double=560.0, var hy: Double=1360.0, var hs: Double=.27, var ha: Double=0.0, var roll: Double=0.0,
)

/** Pure reference loop; live gifts and the environmental clock remain independent. */
internal class RebuildFundMotion {
    enum class Mode { AUTO, LIVE, STILL }
    var mode=Mode.AUTO; private set
    var held=true; private set
    var out=frame(0.0); private set
    private var last: Double?=null; private var start: Double?=null
    var clock=0.0; private set
    private var t0=0.0; private var launch=DoubleArray(7) { NONE }
    private var user=BooleanArray(7); private var burstSeen=BooleanArray(7)
    private var sched=0; private var night=0.0; private var swap=0.0; private var back=NONE; private var from=RebuildFundFrame()
    private var fundSeen=false; private var touches=0; private var idle=0.0; private var watching=false
    var onLaunch: (() -> Unit)?=null; var onBurst: (() -> Unit)?=null; var onFunded: (() -> Unit)?=null
    private fun resetGifts() {
        launch=DoubleArray(7) { NONE }; user=BooleanArray(7); burstSeen=BooleanArray(7); back=NONE; fundSeen=false; sched=0
    }
    fun reduced(enabled: Boolean) {
        if(enabled && mode!=Mode.STILL) {
            mode=Mode.STILL; clock=0.0; t0=0.0; night=0.0; swap=0.0; resetGifts(); watching=false; out=giftFrame(true)
        } else if(!enabled && mode==Mode.STILL) { mode=Mode.AUTO; start=null; last=null }
    }
    private fun takeOver(t: Double) {
        mode=Mode.LIVE; clock=0.0; t0=t; resetGifts()
        for(g in 0..6) if(gifts[g]<=t) { launch[g]=gifts[g]-t; burstSeen[g]=true }
        fundSeen=t>=5.4; night=nightAt(t)
        swap=swapAt(t)
        if(t>=6.8) { back=6.8-t; from=frame(6.8) }
    }
    private fun nextGroup()=launch.indexOfFirst { it>=NONE }
    private fun lastLaunch()=if(launch.any { it>=NONE }) NONE else launch.max()
    fun down(pill: Boolean) {
        if(held) return
        idle=0.0
        if(mode==Mode.AUTO) takeOver(if(start==null) 0.0 else ((last?:start!!)-start!!)%8)
        if(mode!=Mode.STILL) touches++
        if(!pill || back<NONE) return
        val g=nextGroup()
        if(g>=0) { launch[g]=clock; user[g]=true; watching=true; onLaunch?.invoke() }
        else if(mode==Mode.STILL && clock-lastLaunch()>=1.9) { back=clock; from=out; watching=false }
    }
    fun up() { if(held) return; touches=max(0,touches-1); idle=0.0 }
    private fun giftFrame(still: Boolean): RebuildFundFrame {
        val f=RebuildFundFrame(); f.on[5]=1.0; f.on[17]=1.0
        for(g in 0..6) {
            val age=clock-launch[g]
            f.prog+=STEP*oc(seg(age,0.0,.45))
            if(!still) { f.hit=max(f.hit,hit(age)); f.orbs[g]=if(age>=0 && age<1) age else -1.0 }
            for((k,i) in groups[g].withIndex()) f.on[i]=if(still) seg(age,0.0,.3) else flick((age-.45-k*.12)/.25)
        }
        val last=lastLaunch(); val s=clock-last-.5
        f.prog=min(1.0,f.prog); f.night=night; f.fund=if(last<NONE && s>0 && s<1.4) sin(PI*s/1.4) else 0.0; f.swap=swap
        if(still) f.rain=0.0 else { val env=t0+clock; f.t=env%8; f.cloud=env; people(f.t,f) }
        return f
    }
    /** The next step advances no clock, including Reduce Motion. */
    fun release() { held=false; last=null }
    /** The poster holds every clock until the native scene gate releases it. */
    fun advance(now: Double,autoPlay: Boolean) {
        val dt=last?.let { (now-it).coerceIn(0.0,.05) }?:0.0; last=now
        if(held) { start=null; out=if(mode==Mode.STILL) giftFrame(true) else frame(0.0); return }
        if(mode==Mode.AUTO) {
            if(autoPlay) { if(start==null) start=now; out=frame(now-start!!); return }; takeOver(0.0)
        }
        val still=mode==Mode.STILL; clock+=dt
        if(still) while(sched<7 && clock>=gifts[sched]) { val g=nextGroup(); if(g>=0) launch[g]=gifts[sched]; sched++ }
        var f=giftFrame(still); val lastGift=lastLaunch(); val since=clock-lastGift
        if(lastGift<NONE && since>=.5 && !fundSeen) { fundSeen=true; if(watching) { onFunded?.invoke(); watching=false } }
        for(g in 0..6) if(!still && user[g] && !burstSeen[g] && clock-launch[g]>=.45) { burstSeen[g]=true; onBurst?.invoke() }
        night=if(still) nightAt(min(clock,5.4)) else night+((f.prog-.18)/.82-night)*(1-exp(-dt/.3))
        val target=if(lastGift<NONE && since>=.5-.12+edge && back>=NONE) 1.0 else 0.0
        swap=if(target>swap) min(target,swap+dt/.24) else max(target,swap-dt/.24)
        f.night=night; f.swap=swap
        if(back<NONE) {
            val k=1-io(seg(clock-back,0.0,1.0)); f.prog=.18+(from.prog-.18)*k; night=from.night*k; f.night=night; f.fund=from.fund*k; f.hit=0.0
            f.on=DoubleArray(25) { if(it==5 || it==17) 1.0 else from.on[it]*k }; f.orbs=DoubleArray(7) { -1.0 }
            if(clock-back>=1) {
                resetGifts(); night=0.0; if(still) { clock=0.0; swap=0.0 }
                f.prog=.18; f.night=0.0; f.fund=0.0; f.on=giftFrame(still).on
                if(!still && autoPlay && touches==0 && idle>=2) { mode=Mode.AUTO; start=now; out=frame(0.0); return }
            }
        }
        out=f; if(still) return
        if(touches>0) { idle=0.0; return }; idle+=dt
        if(!autoPlay || idle<2 || back<NONE) return
        if(lastGift<NONE && since<1.9) return
        if(launch.all { it>=NONE }) { mode=Mode.AUTO; start=now; out=frame(0.0); return }
        back=clock; from=f
    }
    companion object {
        const val LOOP=8.0
        const val NONE=1e9; const val STEP=.82/7
        val edge=1.4*asin(.02)/PI
        val gifts=doubleArrayOf(.7,1.4,2.1,2.8,3.5,4.2,4.9)
        val groups=arrayOf(intArrayOf(11,12,13),intArrayOf(1,3),intArrayOf(21,22,19),intArrayOf(15,16,18),intArrayOf(8,9,10,0),intArrayOf(2,4,6,7),intArrayOf(14,20,23,24))
        val panes=arrayOf(doubleArrayOf(410.0,600.0,483.0,659.0),doubleArrayOf(410.0,668.0,483.0,775.0),doubleArrayOf(490.0,560.0,552.0,659.0),doubleArrayOf(490.0,668.0,552.0,775.0),doubleArrayOf(572.0,560.0,648.0,659.0),doubleArrayOf(572.0,668.0,648.0,775.0),doubleArrayOf(655.0,600.0,768.0,659.0),doubleArrayOf(655.0,668.0,768.0,775.0),doubleArrayOf(168.0,650.0,232.0,812.0),doubleArrayOf(240.0,650.0,303.0,812.0),doubleArrayOf(310.0,650.0,348.0,812.0),doubleArrayOf(168.0,830.0,232.0,1018.0),doubleArrayOf(240.0,830.0,303.0,1018.0),doubleArrayOf(310.0,830.0,348.0,1018.0),doubleArrayOf(410.0,836.0,770.0,862.0),doubleArrayOf(410.0,868.0,515.0,1055.0),doubleArrayOf(520.0,878.0,578.0,1058.0),doubleArrayOf(582.0,868.0,688.0,1052.0),doubleArrayOf(692.0,868.0,742.0,1055.0),doubleArrayOf(875.0,800.0,935.0,842.0),doubleArrayOf(945.0,800.0,1010.0,842.0),doubleArrayOf(875.0,850.0,935.0,1000.0),doubleArrayOf(945.0,850.0,1010.0,1000.0),doubleArrayOf(5.0,842.0,32.0,1020.0),doubleArrayOf(38.0,842.0,64.0,1020.0))
        fun seg(t: Double,a: Double,b: Double)=((t-a)/(b-a)).coerceIn(0.0,1.0)
        fun io(x: Double)=if(x<.5) 2*x*x else 1-(-2*x+2).pow(2)/2
        fun oc(x: Double)=1-(1-x).pow(3)
        fun smooth(x: Double)=x*x*(3-2*x)
        fun swapOut(x: Double)=if(x<.5) 1-smooth((2*x).coerceIn(0.0,1.0)) else 0.0
        fun swapIn(x: Double)=if(x>.5) smooth((2*x-1).coerceIn(0.0,1.0)) else 0.0
        fun swapAt(t: Double)=seg(t,5.4+edge-.12,5.4+edge+.12)*(1-seg(t,6.8-edge-.12,6.8-edge+.12))
        fun flick(a: Double)=if(a<0) 0.0 else if(a>1) 1.0 else (if(a<.33) 1.0 else if(a<.55) .3 else 1.0)*a
        fun hit(age: Double): Double { val a=age+.05; return if(a>0 && a<.6) exp(-a*5) else 0.0 }
        fun nightAt(t: Double)=if(t<.2) 0.0 else if(t<5.4) io(seg(t,.2,5.4)) else if(t<6.8) 1.0 else 1-io(seg(t,6.8,7.8))
        private fun people(t: Double,f: RebuildFundFrame) {
            val k=seg(t,0.0,7.4); val kk=1-(1-k).pow(1.35); val phase=t*PI/.55
            f.hs=.27-kk*.15; f.hx=560-kk*30+sin(phase)*5*f.hs; f.hy=1360-kk*270-abs(sin(phase))*10*f.hs; f.roll=sin(phase)*.018
            f.ha=if(t<.4) seg(t,0.0,.4) else if(t<6.6) 1.0 else 1-seg(t,6.6,7.3)
        }
        fun frame(time: Double): RebuildFundFrame {
            val t=time%8; val rev=if(t>=6.8) 1-io(seg(t,6.8,7.8)) else 1.0
            val f=RebuildFundFrame(); f.on[5]=1.0; f.on[17]=1.0; f.t=t; f.cloud=t
            for(g in 0..6) {
                val age=t-gifts[g]; f.prog+=STEP*oc(seg(age,0.0,.45)); f.hit=max(f.hit,hit(age)); f.orbs[g]=if(age>=0 && age<1) age else -1.0
                for((k,i) in groups[g].withIndex()) f.on[i]=flick((age-.45-k*.12)/.25)*rev
            }
            f.prog=if(t>=6.8) .18+.82*rev else min(1.0,f.prog); f.night=nightAt(t)
            f.fund=if(t>5.4 && t<6.8) sin(seg(t,5.4,6.8)*PI) else 0.0
            f.swap=swapAt(t)
            people(t,f); return f
        }
    }
}

/** Prefer a warmed, on-time scene. A slow renderer cannot hold the poster indefinitely. */
internal class RebuildFundGate {
    enum class Phase { POSTER, REVEALING, SHOWN }
    var phase=Phase.POSTER; private set
    var armed=false
    var onTime=0; private set
    var sceneIn=0.0; private set
    private var startedAt: Double? = null
    private var last: Double? = null
    private var revealStartedAt = 0.0
    var inputStarted = false; private set

    fun start(now: Double) {
        if (startedAt == null) startedAt = now
    }

    fun requestInput() { inputStarted = true }

    fun deadlinePassed(now: Double) = startedAt?.let { now - it >= timeout } ?: false

    fun step(now: Double): Boolean {
        start(now)
        val dt = last?.let { now - it } ?: -1.0
        last = now
        if (phase == Phase.POSTER) {
            onTime = if (armed && dt in 0.0..0.05) onTime + 1 else 0
            val timedOut = now - checkNotNull(startedAt) >= timeout
            if (armed && (onTime >= 3 || inputStarted || timedOut)) {
                phase = Phase.REVEALING
                revealStartedAt = now
            }
            return phase != Phase.POSTER
        }
        sceneIn=((now-revealStartedAt)/.2).coerceIn(0.0,1.0)
        if(phase==Phase.REVEALING && sceneIn>=1) phase=Phase.SHOWN
        return true
    }

    companion object { const val timeout = 1.8 }
}
