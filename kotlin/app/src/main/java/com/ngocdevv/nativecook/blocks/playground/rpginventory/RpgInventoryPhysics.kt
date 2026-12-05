package com.ngocdevv.nativecook.blocks.playground.rpginventory

import kotlin.math.*

/** Literal StageFX Float models. One owner advances them on the Compose frame thread. */
internal class RpgMt19937(seed:Long=5489L) {
    private val words=IntArray(624)
    private var index=624
    init { reset(seed) }
    fun reset(seed:Long) {
        words[0]=seed.toInt();index=624
        for(i in 1 until 624) {
            val p=words[i-1]
            words[i]=((1812433253L*((p xor (p ushr 30)).toLong() and 0xffffffffL)+i) and 0xffffffffL).toInt()
        }
    }
    fun nextWord():Long {
        if(index>=624) {
            for(i in 0 until 624) {
                val y=(words[i] and 0x80000000.toInt()) or (words[(i+1)%624] and 0x7fffffff)
                words[i]=words[(i+397)%624] xor (y ushr 1) xor (if(y and 1 != 0) 0x9908b0df.toInt() else 0)
            }
            index=0
        }
        var y=words[index++]
        y=y xor (y ushr 11);y=y xor ((y shl 7) and 0x9d2c5680.toInt());y=y xor ((y shl 15) and 0xefc60000.toInt());y=y xor (y ushr 18)
        return y.toLong() and 0xffffffffL
    }
    fun unit():Float=min(0.9999999403953552f,nextWord().toFloat()/4294967296f)
}

internal data class RpgBubble(var x:Float,var y:Float,var speed:Float,var radius:Float,var phase:Float,var age:Float)
internal data class RpgGlint(var x:Float,var y:Float,var t:Float)
internal data class RpgPop(var x:Float,var y:Float,var t:Float,var r:Float)
internal data class RpgBead(val x:Float,val y:Float,val radius:Float)

/** PotionCanvasView: damped pendulum,36 coupled springs and draw-time bead collisions. */
internal class RpgLiquidState(
    seed:Long=5489L,
    var level:Float=.6f,
    var glow:Float=.6f,
    var aura:Float=0f,
    var glintClock:Float=.4f,
) {
    val random=RpgMt19937(seed)
    var time=0f
    var tilt=0f
    var tiltSpeed=0f
    var lastVelocity=0f
    var bubbleClock=0f
    val heights=FloatArray(36)
    val speeds=FloatArray(36)
    private val next=FloatArray(36)
    val bubbles=mutableListOf<RpgBubble>()
    val glints=mutableListOf<RpgGlint>()
    val pops=mutableListOf<RpgPop>()
    fun slosh(force:Float) {
        tiltSpeed+=force
        val phase=(random.unit()*2f-1f)*PI.toFloat()
        for(i in 0 until 36) {
            val u=i/35f
            speeds[i]+=force*46f*(sin(u*PI.toFloat()*2f+phase)*.7f+sin(u*PI.toFloat()*3f-phase)*.3f)
        }
    }
    fun step(dt:Float,animating:Boolean,velocity:Float=0f,levelTarget:Float=level,glowTarget:Float=glow,auraTarget:Float=aura) {
        time+=dt
        level=levelTarget+(level-levelTarget)*exp(-3.2f*dt)
        glow=glowTarget+(glow-glowTarget)*exp(-5f*dt)
        aura=auraTarget+(aura-auraTarget)*exp(-4f*dt)
        val acceleration=((velocity-lastVelocity)/dt).coerceIn(-40000f,40000f);lastVelocity=velocity
        val omega=2f*PI.toFloat()*1.45f
        tiltSpeed+=(-omega*omega*tilt-2f*.11f*omega*tiltSpeed+acceleration*.0021f)*dt
        tilt=(tilt+tiltSpeed*dt).coerceIn(-.62f,.62f)
        val edgeKick=tiltSpeed*18f*dt
        speeds[0]-=edgeKick*30f;speeds[35]+=edgeKick*30f
        val substeps=max(1,ceil(dt/(1f/240f)).toInt())
        val h=dt/substeps
        repeat(substeps) {
            for(i in 0 until 36) {
                val left=heights[max(i-1,0)];val right=heights[min(i+1,35)]
                val force=900f*(left+right-2f*heights[i])-26f*heights[i]-3.2f*speeds[i]
                speeds[i]+=force*h;next[i]=(heights[i]+speeds[i]*h).coerceIn(-60f,60f)
            }
            next.copyInto(heights)
        }
        if(animating) {
            bubbleClock-=dt
            if(bubbleClock<=0f&&bubbles.size<14) {
                bubbleClock=.22f+random.unit()*.5f
                bubbles.add(RpgBubble(random.unit()*2f-1f,0f,50f+random.unit()*70f,4f+random.unit()*9f,random.unit()*6.28f,0f))
            }
            glintClock-=dt
            if(glintClock<=0f) {
                glintClock=2.2f+random.unit()*3f
                glints.add(RpgGlint(.22f+random.unit()*.3f,.2f+random.unit()*.4f,0f))
            }
        }
        for(b in bubbles) { b.y+=b.speed*dt;b.speed+=30f*dt;b.age+=dt }
        for(p in pops) p.t+=dt/.28f
        pops.removeAll { it.t>=1f }
        for(g in glints) g.t+=dt
        glints.removeAll { it.t>.9f }
    }
    fun collide(left:Float,right:Float,full:Float,empty:Float):List<RpgBead> {
        val l=left*640f;val r=right*640f;val span=r-l;val center=(l+r)/2f
        val floor=empty*768f;val base=(empty+(full-empty)*level)*768f;val depth=max(floor-base,40f)
        val x0=max(l-span*.25f,1f);val width=min(r+span*.25f,639f)-x0
        val beads=ArrayList<RpgBead>(bubbles.size)
        for(b in bubbles) {
            val rise=(b.y/depth).coerceIn(0f,1f)
            val radius=b.radius*min(1f,b.age/.2f)*(.8f+.35f*rise)
            val x=center+b.x*span*.3f+sin(time*2.6f+b.phase)*(2f+7f*rise);val y=floor-b.y
            val surface=base+(x-center)*tan(tilt)
            if(y<surface+radius) {
                b.speed=-1f;pops.add(RpgPop(x,surface+2f,0f,max(radius,3f)))
                val column=((x-x0)/width*35f).roundToInt()
                if(column in 0 until 36) speeds[column]-=10f+radius*2.2f
            } else if(radius>=.5f) beads.add(RpgBead(x,y,radius))
        }
        bubbles.removeAll { it.speed<0f }
        return beads
    }
    fun settle(levelTarget:Float=level,glowTarget:Float=glow,auraTarget:Float=aura) {
        tilt=0f;tiltSpeed=0f;lastVelocity=0f;heights.fill(0f);speeds.fill(0f)
        bubbles.clear();glints.clear();pops.clear();level=levelTarget;glow=glowTarget;aura=auraTarget
    }
}

internal data class RpgSpark(var x:Float,var y:Float,var vx:Float,var vy:Float,var life:Float,var age:Float,var size:Float,var spin:Float,var kind:Int)
internal data class RpgRing(var x:Float,var y:Float,var age:Float,var life:Float,var radius:Float)
internal data class RpgMagicBurst(val x:Float,val y:Float,val power:Float)
internal data class RpgMagicOptions(
    val width:Float,
    val height:Float,
    val originX:Float=.5f,
    val originY:Float=.3f,
    val reach:Float=180f,
    val intensity:Float=0f,
    val dust:Float=0f,
    val sparkle:Float=1f,
    val color:FloatArray,
    val calm:Boolean=false,
)

/** MagicCanvasView: original spawn clocks,distribution,drag,gravity and lifetime. */
internal class RpgMagicState(seed:Long,color:FloatArray) {
    val random=RpgMt19937(seed)
    var time=0f
    var intensity=0f
    var color=color.copyOf()
    var sparkClock=0f
    var moteClock=0f
    var dustClock=0f
    private var seeded=false
    val sparks=mutableListOf<RpgSpark>()
    val rings=mutableListOf<RpgRing>()
    fun burst(x:Float,y:Float,power:Float,calm:Boolean=false) {
        if(calm)return
        repeat(max(0,(46f*power).toInt())) {
            val a=random.unit()*6.2832f;val v=(90f+random.unit()*260f)*(.6f+.4f*power)
            sparks.add(RpgSpark(x,y,cos(a)*v,sin(a)*v,.7f+random.unit()*.6f,0f,2.5f+random.unit()*5f,random.unit()*3f,if(random.unit()<.55f)1 else 0))
        }
        rings.add(RpgRing(x,y,0f,.62f,70f*(.5f+.5f*power)))
        rings.add(RpgRing(x,y,-.09f,.7f,110f*(.5f+.5f*power)))
    }
    fun step(dt:Float,options:RpgMagicOptions,bursts:List<RpgMagicBurst> = emptyList()) {
        val h=dt.coerceIn(1f/240f,1f/24f);val o=options
        time+=h
        val k=1f-exp(-5f*h)
        for(i in 0..2) color[i]+=(o.color[i]-color[i])*k
        intensity=o.intensity+(intensity-o.intensity)*exp(-(if(o.intensity>intensity)3.6f else 5f)*h)
        val ox=o.width*o.originX;val oy=o.height*o.originY
        if(!o.calm)for(b in bursts)burst(b.x,b.y,b.power)
        if(!o.calm&&intensity>.02f&&o.sparkle>.01f) {
            sparkClock-=h*intensity*o.sparkle
            while(sparkClock<=0f) {
                sparkClock+=.07f
                val a=random.unit()*6.2832f;val d=(.7f+.3f*sqrt(random.unit()))*o.reach*.85f
                sparks.add(RpgSpark(ox+cos(a)*d,oy+sin(a)*d*.7f,0f,-6f,.6f+random.unit()*.9f,0f,2f+random.unit()*4.5f,random.unit()*3f,1))
            }
            moteClock-=h*intensity*o.sparkle
            while(moteClock<=0f) {
                moteClock+=.12f
                sparks.add(RpgSpark(ox+(random.unit()*2f-1f)*o.reach,oy+o.reach*(.2f+random.unit()*.6f),(random.unit()*2f-1f)*6f,-(18f+random.unit()*26f),1.8f+random.unit()*1.4f,0f,1f+random.unit()*1.6f,0f,0))
            }
        }
        if(!o.calm&&o.dust>.01f&&o.width>1f&&o.height>1f) {
            if(!seeded) {
                seeded=true
                repeat((o.width*o.height/9000f*o.dust).toInt()) {
                    sparks.add(RpgSpark(random.unit()*o.width,random.unit()*o.height,(random.unit()*2f-1f)*5f,-(3f+random.unit()*9f),4f+random.unit()*5f,random.unit()*3f,.4f+random.unit()*.85f,random.unit()*6.28f,2))
                }
            }
            dustClock-=h*o.dust*o.width*o.height/400000f
            while(dustClock<=0f) {
                dustClock+=.1f
                sparks.add(RpgSpark(random.unit()*o.width,random.unit()*o.height,(random.unit()*2f-1f)*5f,-(3f+random.unit()*9f),4f+random.unit()*5f,0f,.4f+random.unit()*.85f,random.unit()*6.28f,2))
            }
        }
        for(p in sparks) {
            p.age+=h;p.x+=p.vx*h;p.y+=p.vy*h
            if(p.kind==1&&(abs(p.vx)>20f||abs(p.vy)>20f)) {
                val drag=exp(-3.2f*h);p.vx*=drag;p.vy=p.vy*drag+40f*h
            }
        }
        sparks.removeAll { it.age>=it.life }
        for(r in rings)r.age+=h
        rings.removeAll { it.age>=it.life }
    }
}

/** Source potion views render at60Hz,independent of a120Hz Compose presentation. */
internal class Rpg60HzClock {
    val stepSeconds=1f/60f
    private var accumulator=0.0
    fun consume(elapsedSeconds:Double):Int {
        accumulator+=elapsedSeconds.coerceIn(0.0,1.0/24.0)
        var count=0
        while(accumulator+0.0000001>=1.0/60.0) { accumulator-=1.0/60.0;count++ }
        return count
    }
    fun reset(){accumulator=0.0}
}
