package com.ngocdevv.nativecook.blocks.playground.rpginventory

import android.graphics.Color
import kotlin.math.*

/** Persistent native-view state; one owner on the Compose frame/touch thread. */
internal class RpgInventoryNativeEffects {
    private class LiquidView(val key:String,val scope:String,var item:Int,val state:RpgLiquidState,val clock:Rpg60HzClock=Rpg60HzClock()) {
        var velocity=0f;var live=true;var glow=.6f;var aura=0f;var beads:List<RpgBead> = emptyList()
    }
    private class Field(val scope:String,val state:RpgMagicState,var options:RpgMagicOptions,var rays:Float) {
        var propColor=options.color.copyOf();var overrideColor:FloatArray?=null
        val bursts=mutableListOf<RpgMagicBurst>()
    }
    private data class LiquidEvent(val key:String,val at:Float,val force:Float?,val velocity:Float?)
    private data class MagicEvent(val key:String,val at:Float,val x:Float,val y:Float,val power:Float,val color:FloatArray)
    private val liquids=mutableMapOf<String,LiquidView>()
    private val fields=mutableMapOf<String,Field>()
    private val liquidEvents=mutableListOf<LiquidEvent>()
    private val magicEvents=mutableListOf<MagicEvent>()
    private var now=0f;private var last=0f;private var previousInventory=false;private var previousModal=false;private var previousClosing=false
    private var inventory=false;private var modal=false;private var closing=false;private var selected=0;private var calm=false
    private fun seed(key:String):Long {var h=5489L;for(c in key)h=((h*31) xor c.code.toLong()) and 0xffffffffL;return h}
    private fun rgb(tint:String):FloatArray {val c=Color.parseColor(tint);return floatArrayOf(Color.red(c)/255f,Color.green(c)/255f,Color.blue(c)/255f)}
    fun beginFrame(time:Float,inventory:Boolean,modal:Boolean,closing:Boolean,selected:Int,calm:Boolean,order:List<Int>){
        now=time;this.inventory=inventory;this.modal=modal;this.closing=closing;this.selected=selected;this.calm=calm
        if(inventory&&!previousInventory){liquids.keys.removeAll{it.startsWith("inventory")};fields.keys.removeAll{it.startsWith("inventory")};order.forEachIndexed{slot,id->slosh("inventory$id",if(slot%2==0)1.8f else -1.8f,.42f+slot*.055f)}}
        if(modal&&!previousModal){liquids.keys.removeAll{it.startsWith("modal")||it=="flyer"};fields.remove("modal");fields.remove("flash");for(i in 0..4){val glow=if(i==selected)1f else .5f;liquid("modal$i",i,glow,glow)}}
        if(modal&&closing&&!previousClosing)liquids.remove("flyer")
        if(!modal&&previousModal){liquids.keys.removeAll{it.startsWith("modal")||it=="flyer"};fields.remove("modal");fields.remove("flash")}
        val dt=(time-last).coerceIn(0f,1f/24);last=time
        liquidEvents.filter{it.at<=time}.forEach{event->liquids[event.key]?.let{view->event.force?.let(view.state::slosh);event.velocity?.let{view.velocity=it}}}
        liquidEvents.removeAll{it.at<=time&&liquids.containsKey(it.key)}
        for(view in liquids.values){
            val p=rpgPotions[view.item];val m=rpgBottleMeta.getValue(p.kind)
            view.live=!calm&&when(view.scope){"slot"->!inventory&&!modal;"inventory"->inventory&&!modal;"modal"->modal&&abs(view.item-selected)<=1;else->modal}
            if(view.scope=="modal"){view.glow=if(view.item==selected)1f else .5f;view.aura=view.glow}
            if(calm){view.state.settle(p.fill,view.glow,view.aura);view.beads=emptyList();continue}
            val s=view.state;val energy=abs(s.tilt)+abs(s.tiltSpeed)*.2f+s.heights.indices.sumOf{(abs(s.heights[it])*.05f+abs(s.speeds[it])*.01f).toDouble()}
            if(!view.live&&energy<.02&&s.bubbles.isEmpty()&&s.glints.isEmpty()&&s.pops.isEmpty()&&abs(s.level-p.fill)<.001f&&abs(s.glow-view.glow)<.002f&&abs(s.aura-view.aura)<.002f&&view.velocity==s.lastVelocity){view.clock.reset();continue}
            repeat(view.clock.consume(dt.toDouble())){s.step(view.clock.stepSeconds,view.live,view.velocity,p.fill,view.glow,view.aura);view.beads=s.collide(m.left,m.right,m.full,m.empty)}
        }
        magicEvents.filter{it.at<=time}.forEach{event->fields[event.key]?.let{field->field.overrideColor=event.color;field.bursts.add(RpgMagicBurst(event.x,event.y,event.power))}}
        magicEvents.removeAll{it.at<=time&&fields.containsKey(it.key)}
        for(field in fields.values){
            val o=field.options;val live=when(field.scope){"chapter"->!inventory&&!modal;"inventory"->inventory&&!modal;"modal"->modal&&!closing;else->true}
            val color=field.overrideColor?:o.color
            val options=RpgMagicOptions(width=o.width,height=o.height,originX=o.originX,originY=o.originY,reach=o.reach,intensity=if(live)o.intensity else 0f,dust=if(live)o.dust else 0f,sparkle=o.sparkle,color=color,calm=calm)
            if(calm){field.state.sparks.clear();field.state.rings.clear();field.state.intensity=options.intensity;field.bursts.clear();continue}
            val s=field.state;val fading=(0..2).sumOf{abs(s.color[it]-color[it]).toDouble()}>.004
            if(dt>0&&(options.intensity>0||options.dust>.01f||s.intensity>.005f||s.sparks.isNotEmpty()||s.rings.isNotEmpty()||field.bursts.isNotEmpty()||fading)){s.step(dt,options,field.bursts.toList());field.bursts.clear()}
        }
        previousInventory=inventory;previousModal=modal;previousClosing=closing
    }
    fun liquid(key:String,item:Int,glow:Float,aura:Float):RpgLiquidState {
        val scope=when{key=="slot"->"slot";key.startsWith("inventory")->"inventory";key.startsWith("modal")->"modal";else->"flyer"}
        val view=liquids.getOrPut(key){val p=rpgPotions[item];LiquidView(key,scope,item,RpgLiquidState(seed(key),p.fill,glow,aura))}
        view.item=item;view.glow=glow;view.aura=aura
        liquidEvents.filter{it.key==key&&it.at<=now}.forEach{event->event.force?.let(view.state::slosh);event.velocity?.let{view.velocity=it}}
        liquidEvents.removeAll{it.key==key&&it.at<=now}
        return view.state
    }
    fun beads(key:String):List<RpgBead> = liquids[key]?.beads?:emptyList()
    fun live(key:String)=liquids[key]?.live?:!calm
    fun slosh(key:String,force:Float,delay:Float=0f){if(calm)return;liquidEvents.add(LiquidEvent(key,now+delay,force,null))}
    fun velocity(key:String,value:Float){if(calm)return;liquidEvents.add(LiquidEvent(key,now,null,value))}
    fun burst(key:String,x:Float,y:Float,power:Float,tint:String,delay:Float=0f){if(calm)return;magicEvents.add(MagicEvent(key,now+delay,x,y,power,rgb(tint)))}
    fun magic(key:String,width:Float,height:Float,intensity:Float,dust:Float,tint:String,ox:Float=.5f,oy:Float=.3f,reach:Float=180f,sparkle:Float=1f,rays:Float=1f):RpgMagicState {
        val color=rgb(tint);val scope=when{key.startsWith("chapter")->"chapter";key.startsWith("inventory")->"inventory";key=="modal"->"modal";else->"burst"}
        val options=RpgMagicOptions(width=width,height=height,originX=ox,originY=oy,reach=reach,intensity=intensity,dust=dust,sparkle=sparkle,color=color,calm=calm)
        val field=fields.getOrPut(key){Field(scope,RpgMagicState(seed(key),color),options,rays)}
        if(!field.propColor.contentEquals(color)){field.propColor=color;field.overrideColor=null}
        field.options=options;field.rays=rays
        return field.state
    }
    fun magicOptions(key:String)=fields.getValue(key).options
    fun rays(key:String)=fields.getValue(key).rays
}
