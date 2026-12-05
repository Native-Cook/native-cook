package com.ngocdevv.nativecook.blocks.playground.rpginventory

import android.graphics.Canvas as AndroidCanvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.SystemClock
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import kotlinx.coroutines.isActive
import kotlin.math.*

/** Chapter choices, a live liquid carousel, and the five-item inventory. */
@Composable
fun RpgInventory(modifier: Modifier = Modifier, autoPlay: Boolean = false) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val painter = remember { RpgPainter(context) }
    val calm = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    val engine = remember { RpgEngine(calm,painter.effects) { haptic.performHapticFeedback(HapticFeedbackType.LongPress) } }
    var revision by remember { mutableIntStateOf(0) }
    val clock = remember { mutableFloatStateOf(0f) }
    LaunchedEffect(autoPlay, calm) {
        if(calm)return@LaunchedEffect
        val start = SystemClock.uptimeMillis()
        while (isActive) withFrameNanos {
            val now=(SystemClock.uptimeMillis()-start)/1000f
            if(engine.tick(now,autoPlay)) revision++
            clock.floatValue=now
        }
    }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val density = LocalDensity.current
        val scale = with(density) { maxWidth.toPx() }/402f
        val logicalHeight = with(density) { maxHeight.toPx() }/scale
        val l=RpgLayout(402f,logicalHeight,WindowInsets.statusBars.getTop(density)/scale,maxOf(34f,WindowInsets.navigationBars.getBottom(density)/scale))
        engine.layout=l
        Canvas(Modifier.fillMaxSize().graphicsLayer {
            val time=clock.floatValue
            renderEffect=if(engine.modal && android.os.Build.VERSION.SDK_INT>=31 && !calm) {
                val amount=engine.modalOpacity(time)
                BlurEffect(max(.01f,8f*scale*amount),max(.01f,8f*scale*amount),TileMode.Clamp)
            } else null
        }) {
            val now=clock.floatValue
            drawContext.canvas.nativeCanvas.apply {save();scale(scale,scale);engine.drawRoom(this,painter,l,now);restore()}
        }
        Canvas(Modifier.fillMaxSize()) {
            val now=clock.floatValue
            drawContext.canvas.nativeCanvas.apply {save();scale(scale,scale);engine.drawOverlay(this,painter,l,now);restore()}
        }
        val targets=remember(revision,l){engine.targets(l)}
        val readouts=remember(revision,l){engine.readouts(l)}
        BackHandler(enabled=engine.modal){engine.touch();engine.close(false);revision++}
        Box(Modifier.fillMaxSize().pointerInput(engine,scale) {
            var delta=0f;var lastX=0f;var lastAt=0L;var velocity=0f
            detectHorizontalDragGestures(
                onDragStart={if(engine.modal){engine.touch();delta=0f;lastX=it.x;lastAt=SystemClock.uptimeMillis()}},
                onHorizontalDrag={change,amount->if(engine.modal && !engine.closing){
                    change.consume();delta+=amount/scale
                    val at=SystemClock.uptimeMillis();velocity=(change.position.x-lastX)/scale*1000/max(1L,at-lastAt);lastX=change.position.x;lastAt=at
                    engine.drag=if((engine.index==0&&delta>0)||(engine.index==4&&delta<0))delta*.3f else delta
                    engine.slosh=velocity/800f;engine.setPotionVelocity(velocity);revision++
                }},
                onDragEnd={if(engine.modal){engine.touch();val projected=delta+(velocity*.14f).coerceIn(-160f,160f);if(abs(projected)>engine.layout.modalStride*.26f)engine.goTo((engine.index+if(projected<0)1 else -1).coerceIn(0,4));engine.drag=0f;engine.setPotionVelocity(0f);engine.slosh=(velocity/600f).coerceIn(-4f,4f);engine.sloshAt=engine.now;revision++}},
                onDragCancel={engine.drag=0f;engine.setPotionVelocity(0f);revision++},
            )
        }) {
            readouts.forEach { item -> val r=item.rect
                Box(Modifier.offset(with(density){(r.left*scale).toDp()},with(density){(r.top*scale).toDp()})
                    .size(with(density){(r.width()*scale).toDp()},with(density){(r.height()*scale).toDp()})
                    .semantics { contentDescription=item.label })
            }
            targets.forEach { target -> val r=target.rect
                Box(Modifier.offset(with(density){(r.left*scale).toDp()},with(density){(r.top*scale).toDp()})
                    .size(with(density){(r.width()*scale).toDp()},with(density){(r.height()*scale).toDp()})
                    .semantics { contentDescription=target.label }
                    .clickable(role=Role.Button,onClick={engine.touch();target.action();revision++}))
            }
        }
    }
}

private data class RpgTarget(val label:String,val rect:RectF,val action:()->Unit)
private fun smooth(t:Float):Float {val v=t.coerceIn(0f,1f);return v*v*(3-2*v)}
private fun mix(a:Float,b:Float,t:Float)=a+(b-a)*t
private fun rectMix(a:RectF,b:RectF,t:Float)=RectF(mix(a.left,b.left,t),mix(a.top,b.top,t),mix(a.right,b.right,t),mix(a.bottom,b.bottom,t))

private class RpgEngine(val calm:Boolean,val effects:RpgInventoryNativeEffects,val land:()->Unit) {
    lateinit var layout:RpgLayout
    var now=0f;var inventory=false;var sorted=false;var equipped:Int?=0
    var choice=2;var oldChoice=2;var choiceAt=-10f;var tab=2
    var modal=false;var closing=false;var index=0;var oldIndex=0;var carouselAt=-10f
    var pending:Int?=null;var openAt=0f;var closeAt=0f;var flight:Int?=null
    var flightFrom:RectF?=null;var flightTo:RectF?=null;var sortAt=-10f
    var oldOrder=listOf(0,1,2,3,4);var arrivalAt=-10f;var slosh=0f;var sloshAt=-10f;var drag=0f
    private var queuedClose:Boolean?=null;private var queueAt=0f
    private var lastTouch=-10f;private var demoOrigin=0f;private var lastBeat=-1;private var manual=false
    private var meter=RpgMeterTransition(-10f,.62f,.62f,0f)
    private var meterGain:RpgMeterTransition?=null
    private val meterValue get()=if(calm)meter.to else meter.value(now).coerceIn(0f,1f)
    private val meterSpeed get()=if(calm)0f else meter.speed(now)
    private val meterGainAge get()=meterGain?.let{now-it.at}?:Float.POSITIVE_INFINITY
    private val meterFlash get()=if(calm)0f else exp(-2.2f*meterGainAge)
    private val meterGlint get():Float{if(calm)return -1f;val elapsed=meterGain?.let{now-it.at}?:((now-demoOrigin)%LOOP-1.2f);if(elapsed<0)return -1f;val p=elapsed%4.65f;return if(p<=1.25f)p/1.25f else -1f}
    private fun meterGainValue(age:Float)=meterGain?.let{it.value(it.at+age).coerceIn(0f,1f)}?:meterValue
    private fun retargetMeter(target:Float,instant:Boolean=false){val oldTarget=meter.to;val v=meterValue;val speed=meterSpeed;meter=RpgMeterTransition(now,if(instant||calm)target else v,target,if(instant||calm)0f else speed);if(!instant&&!calm&&target>oldTarget)meterGain=meter}
    fun touch(){lastTouch=now;manual=true}
    fun order()=if(sorted)rpgPotions.indices.sortedWith(compareByDescending<Int>{rpgPotions[it].qty}.thenBy{rpgPotions[it].name})else rpgPotions.indices.toList()
    fun pick(i:Int){if(i!=choice){val hit=layout.choice(i);effects.burst("strike",hit.right-30,hit.centerY(),.24f,"#8FD8FF",.2f);retargetMeter(rpgChoices[i].xp);oldChoice=choice;choice=i;choiceAt=now;land()}}
    fun sort(){oldOrder=order();sorted=!sorted;val after=order();for(i in 0..4){val a=layout.inventoryCard(oldOrder.indexOf(i));val b=layout.inventoryCard(after.indexOf(i));val delta=b.left-a.left+(b.top-a.top)*.3f;if(abs(delta)>1)effects.slosh("inventory$i",(delta/45).coerceIn(-4f,4f))};sortAt=now;sloshAt=now;slosh=3f;land()}
    fun goTo(i:Int){if(i!=index){oldIndex=index;index=i;carouselAt=now;sloshAt=now;slosh=if(i>oldIndex)-2.6f else 2.6f;land()}}
    private fun origin(i:Int):RectF?=if(inventory)layout.inventoryBottle(order().indexOf(i))else if(equipped==i)layout.slotBottle else null
    fun open(i:Int?){effects.slosh("flyer",-2.6f);effects.slosh("modal${i?:0}",1.8f,.76f);modal=true;closing=false;index=i?:0;oldIndex=index;pending=equipped;openAt=now;flight=if(calm)null else i?.takeIf{origin(it)!=null};flightFrom=flight?.let(::origin);flightTo=layout.modalBottle;slosh=-2.6f;sloshAt=now}
    fun setPotionVelocity(value:Float){for(i in 0..4)effects.velocity("modal$i",value)}
    fun toggle(){pending=if(pending==index)null else index;effects.slosh("modal$index",if(pending==index)2.2f else -2.2f);if(pending==index)effects.burst("flash",layout.modalBottle.centerX(),layout.modalBottle.top+layout.modalBottle.height()*.55f,.55f,rpgPotions[index].tint);slosh=if(pending==index)2.2f else -2.2f;sloshAt=now;land()}
    fun close(commit:Boolean){if(!modal||closing||queuedClose!=null)return
        val target=if(inventory)index else if(commit)pending else equipped
        if(target!=null&&target!=index&&!calm){goTo(target);queuedClose=commit;queueAt=now;return}
        if(commit){equipped=pending;land()}
        if(calm){modal=false;closing=false;flight=null;return}
        effects.slosh("flyer",2.4f);closing=true;closeAt=now;flight=target;flightFrom=layout.modalBottle;flightTo=target?.let{if(inventory)layout.inventoryBottle(order().indexOf(it))else layout.slotBottle};slosh=2.4f;sloshAt=now
    }
    private fun clearModal(){modal=false;closing=false;flight=null;queuedClose=null}
    fun reset(){inventory=false;sorted=false;equipped=0;choice=2;oldChoice=2;tab=2;modal=false;closing=false;flight=null;drag=0f;choiceAt=-10f;sortAt=-10f;arrivalAt=-10f;queuedClose=null;meter=RpgMeterTransition(-10f,.62f,.62f,0f);meterGain=null}
    fun tick(t:Float,auto:Boolean):Boolean {
        now=t;var dirty=false
        queuedClose?.let{commit->if(now-queueAt>.38f){queuedClose=null;close(commit);dirty=true}}
        if(modal&&!closing&&flight!=null&&now-openAt>.76f){effects.slosh("modal$index",1.8f);flight=null;arrivalAt=now;land();dirty=true}
        if(modal&&closing&&now-closeAt>(if(calm).12f else .74f)){flight?.let{id->val dest=if(inventory)layout.inventoryBottle(order().indexOf(id))else layout.slotBottle;effects.burst("arrival",dest.centerX(),dest.top+dest.height()*.6f,if(inventory).5f else .6f,rpgPotions[id].tint);effects.slosh(if(inventory)"inventory$id"else"slot",2.8f)};modal=false;closing=false;flight=null;arrivalAt=now;sloshAt=now;slosh=2.8f;land();dirty=true}
        if(!auto||calm)return dirty
        if(manual){if(now-lastTouch<2f)return dirty;reset();demoOrigin=now;lastBeat=-1;manual=false;dirty=true}
        val tLoop=(now-demoOrigin)%LOOP
        val beat=when {tLoop<1.5f->0;tLoop<2.7f->1;tLoop<3.5f->2;tLoop<5.3f->3;tLoop<6.4f->4;tLoop<7.4f->5;tLoop<9f->6;tLoop<10.5f->7;tLoop<11.6f->8;tLoop<12.8f->9;tLoop<13.7f->10;tLoop<14.7f->11;else->12}
        if(beat!=lastBeat){
            lastBeat=beat;dirty=true
            // Each beat establishes its resting state too: a slow frame can skip a beat.
            // Keep the story on wall time instead of leaving a skipped modal open.
            if(beat in 2..11){if(choice!=0)retargetMeter(.9f,true);choice=0;oldChoice=0}
            when(beat){
                0->reset()
                1->{inventory=false;modal=false;equipped=0;sorted=false;pick(0)}
                2->{inventory=false;equipped=0;open(0)}
                3->{inventory=false;equipped=0;if(!modal)open(0);goTo(2)}
                4->{inventory=false;equipped=0;if(!modal)open(2);goTo(2);pending=2;slosh=2.2f;sloshAt=now;land()}
                5->{inventory=false;if(!modal)open(2);index=2;oldIndex=2;pending=2;close(true)}
                6->{clearModal();inventory=true;sorted=false;equipped=2;tab=0}
                7->{clearModal();inventory=true;equipped=2;sorted=false;sort()}
                8->{inventory=true;equipped=2;sorted=true;open(2)}
                9->{inventory=true;equipped=2;sorted=true;if(!modal)open(2);goTo(3);pending=2}
                10->{inventory=true;equipped=2;sorted=true;if(!modal)open(3);index=3;oldIndex=3;pending=2;close(false)}
                11->{clearModal();inventory=false;tab=2;equipped=2}
                12->{clearModal();inventory=false;tab=2;equipped=0;sorted=false;pick(2);slosh=0f}
            }
        }
        return dirty
    }
    fun readouts(l:RpgLayout):List<RpgTarget> {
        fun label(text:String,r:RectF)=RpgTarget(text,r,{})
        if(modal){val p=rpgPotions[index];val r=l.modalCard
            return listOf(label("Potions",rpgRect(14f,l.modalTop,l.w-28,28f)),label(p.name+". "+p.desc.replace('\n',' '),rpgRect(r.left+12,r.top+166,r.width()-24,58f)),label("Attack +${p.attack}, Defense +${p.defense}, Magic +${p.magic}",rpgRect(r.left+12,r.top+233,r.width()-26,76f)))
        }
        if(inventory)return listOf(label("INVENTORY",rpgRect(70f,l.top+8,l.w-140,44f)))
        val stats=rpgChoices[choice].stats
        return listOf(label("Level 4",rpgRect(70f,l.top-6,l.w-140,44f)),label("Experience ${(rpgChoices[choice].xp*100).toInt()} percent",rpgRect(16f,l.top+73,l.w-32,24f)),label("Health ${stats[0]}, Coins ${stats[1]}, Rage ${stats[2]}, Mana ${stats[3]}",rpgRect(16f,l.top+122,l.w-32,32f)),label("CHAPTER 3. The magical seal hums beneath your hand. It could be broken — but at a cost.",l.chapterCard))
    }
    fun targets(l:RpgLayout):List<RpgTarget> {
        val t=mutableListOf<RpgTarget>();fun add(label:String,r:RectF,action:()->Unit){t.add(RpgTarget(label,r,action))}
        if(modal){
            if(closing||queuedClose!=null)return t
            add("Dismiss potions",rpgRect(0f,0f,l.w,l.modalTop)){close(false)}
            add("Close potions",rpgRect(l.w-54,l.top+2,44f,44f)){close(false)}
            add("Dismiss potions",rpgRect(0f,l.modalPanel.bottom,l.w,max(0f,l.h-l.modalPanel.bottom))){close(false)}
            for(i in 0..4){val x=l.modalCard.left+(i-index)*l.modalStride;if(x<l.w-14&&x+l.modalWidth>14){val r=rpgRect(max(16f,x),l.modalCard.top,min(l.w-16,x+l.modalWidth)-max(16f,x),372f);if(i!=index)add("Show ${rpgPotions[i].name}",r){goTo(i)}else add(if(pending==i)"UnEquip Item"else"Equip Item",rpgRect(x+13,l.modalCard.bottom-53,l.modalWidth-26,40f)){toggle()}}}
            val by=l.modalCard.bottom+20;val available=l.w-60;val cancel=(available-12)/2.45f
            add("Cancel",rpgRect(30f,by,cancel,52f)){close(false)};add("Save Changes",rpgRect(42+cancel,by,available-cancel-12,52f)){close(true)}
        }else if(inventory){
            add("Back to chapter",rpgRect(8f,l.top+8,44f,44f)){inventory=false;tab=2}
            add(if(sorted)"Restore original order"else"Sort potions by quantity",rpgRect(l.w-52,l.top+8,44f,44f)){sort()}
            order().forEachIndexed{slot,p->add("${rpgPotions[p].name}, ${rpgPotions[p].qty} owned",l.inventoryCard(slot)){open(p)}}
        }else {
            add("Open inventory",rpgRect(l.w-52,l.top-6,44f,44f)){inventory=true;tab=0}
            rpgChoices.forEachIndexed{i,p->add(p.text,l.choice(i)){pick(i)}}
            add("Choose equipped potion",l.slot(1)){open(equipped)}
            listOf("You","Talents","History","Voyage","Diary").forEachIndexed{i,s->add(s,rpgRect(8+i*(l.w-16)/5,l.h-l.bottom-42,(l.w-16)/5,l.bottom+42)){tab=i;if(i==0)inventory=true;land()}}
        };return t
    }
    private fun artTime(t:Float)=if(calm)0f else (t-demoOrigin)%LOOP
    private fun wobble():Float=if(calm)0f else slosh*exp(-(now-sloshAt)*3)*cos((now-sloshAt)*11)
    private fun flightRect():RectF? {val a=flightFrom?:return null;val b=flightTo?:return null;val elapsed=now-if(closing)closeAt else openAt;val u=if(calm)1f else (elapsed/.74f).coerceIn(0f,1f);val r=rectMix(a,b,1-(1-u).pow(3));r.offset(0f,-sin(u*PI).toFloat()*64);return r}
    fun drawRoom(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        p.rpgScreenHeight=l.h;effects.beginFrame(t,inventory,modal,closing,index,calm,order())
        p.backdrop(c,l,artTime(t),calm)
        p.magic(c,if(inventory)"inventoryAir"else"chapterAir",rpgRect(0f,0f,l.w,l.h),0f,if(modal||calm)0f else if(inventory).3f else .32f,if(inventory)"#8FD0FF"else"#7FC8FF")
        if(inventory)drawInventory(c,p,l,t)else drawChapter(c,p,l,t)
    }
    fun drawOverlay(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        if(modal)drawModal(c,p,l,t)
        if(modal&&flight!=null){val r=flightRect();if(r!=null)p.potion(c,rpgPotions[flight!!],r,artTime(t),wobble(),0f,calm,"flyer",.9f)}
        p.magic(c,"arrival",rpgRect(0f,0f,l.w,l.h),0f,0f,"#49C4FF")
    }
    private fun drawChapter(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        p.bowl(c,l,false,if(calm||modal)null else artTime(t));p.iconButton(c,8f,l.top-6,"\ue04c");p.iconButton(c,l.w-52,l.top-6,"\ue465")
        p.magic(c,"chapterHeader",rpgRect(0f,0f,l.w,l.top+71),if(modal)0f else .3f,0f,"#5CB8FF",oy=(l.top+16)/(l.top+71),reach=110f,sparkle=.5f,rays=0f);val levelWidth=p.textWidth("Level:",18f,true);val levelLeft=l.w/2-(30+8+levelWidth+8+11)/2
        p.art(c,"bolt.png",rpgRect(levelLeft,l.top+1,30f,30f));p.text(c,"Level:",levelLeft+38,l.top+16,18f,heavy=true,align=Paint.Align.LEFT);p.odometer(c,"4",levelLeft+38+levelWidth+8+5.5f,l.top+16,18f,"#2EA8FF")
        val xp=rpgRect(16f,l.top+73,l.w-32,24f)
        val ease=if(calm)1f else smooth((t-choiceAt)/.45f)
        p.meter(c,xp,meterValue,(meterSpeed*2.5f).coerceIn(0f,1f),artTime(t),meterFlash,meterGlint,meterGainAge,calm,::meterGainValue)
        val chipW=(l.w-62)/4;val icons=listOf("orb-heart","orb-coin","orb-flame","orb-drop")
        for(i in 0..3){val x=16+i*(chipW+10);p.fill(c,rpgRect(x,l.top+122,chipW,32f),listOf("#12293B","#0B1B29"),16f,"#17354D");p.art(c,"${icons[i]}.png",rpgRect(x-1,l.top+121,34f,34f));p.odometer(c,rpgChoices[choice].stats[i],x+(chipW+24)/2,l.top+138,13f)}
        p.panel(c,l.chapterCard,shimmerTime=if(calm||modal)null else artTime(t));p.aura(c,rpgRect(15f,l.chapterCard.top+24,l.w-30,174f),"haze",artTime(t),.3f,a="#1C6FC0",b="#4FB4FF");val seal=rpgRect(l.w/2-82,l.chapterCard.top+29,164f,164f)
        if(!p.aura(c,seal,"seal",artTime(t),.15f,if(calm||t-choiceAt>1.2f)0f else exp(-(t-choiceAt)*2.4f)))p.art(c,"seal.png",seal,.2f)
        p.text(c,"CHAPTER 3",l.w/2,l.chapterCard.top+15.5f,13f,heavy=true)
        p.quote(c,RectF(l.chapterCard.left+52,l.chapterCard.top+35,l.chapterCard.right-52,l.chapterCard.bottom-14))
        val selected=rectMix(l.choice(oldChoice),l.choice(choice),ease);p.glow(c,selected.centerX(),selected.centerY()+10,selected.width()*.5f,"#2EA8FF",.2f);p.fill(c,selected,listOf("#5CCBFF","#2EA8FF","#1A84E4"),12f,"#669EDCFF",diagonal=true)
        p.magic(c,"strike",rpgRect(0f,0f,l.w,l.h),0f,0f,"#8FD8FF")
        p.aura(c,selected,"sheen",artTime(t),if(calm)0f else 1f,a="#BFE9FF",b="#BFE9FF",radius=12f)
        rpgChoices.forEachIndexed{i,ch->val r=l.choice(i);if(i!=choice&&i!=oldChoice||ease>=.99f&&i!=choice)p.fill(c,r,listOf("#0D2132","#11283B"),12f,"#11293C");p.text(c,ch.text,r.centerX(),r.centerY(),15f,if(i==choice)"#FFFFFF"else"#E4EEF6",true)}
        for(i in 0..2){val r=l.slot(i);p.fill(c,r,listOf("#0F2437","#0B1C2A"),16f,"#10263A");if(i==0){p.glow(c,r.centerX(),r.centerY(),34f,"#FF5A2E",.3f);p.art(c,"shield.png",rpgRect(r.centerX()-26,r.centerY()-26,52f,52f))}else if(i==2){p.glow(c,r.centerX(),r.centerY(),34f,"#5E8BFF",.3f);p.art(c,"drop.png",rpgRect(r.centerX()-24,r.centerY()-24,48f,48f))}else if(equipped==null)p.glyph(c,"\ue141",r.centerX(),r.centerY(),24f)}
        equipped?.let{if(!(modal&&flight==it))p.potion(c,rpgPotions[it],l.slotBottle,artTime(t),wobble(),0f,calm,"slot",.45f)}
        drawTabs(c,p,l)
    }
    private fun drawTabs(c:AndroidCanvas,p:RpgPainter,l:RpgLayout) {
        val y=l.h-l.bottom-42;val column=(l.w-16)/5;val cx=8+column*(tab+.5f);val edge=tab==0||tab==4
        p.panel(c,rpgRect(0f,y,l.w,l.bottom+42),92f,15f,26f,depth=if(edge)0f else 15f,center=cx,glow=.1f,top="#0C1E2D",bottom="#07111A",stroke="#122C40")
        p.fill(c,rpgRect(cx-35,y+if(edge)18 else 3,70f,if(edge)48f else 63f),listOf("#1E4A6C","#12324B","#000B1E2E"),18f,positions=floatArrayOf(0f,.55f,1f))
        listOf("you","talents","history","voyage","diary").forEachIndexed{i,s->val x=8+column*(i+.5f);p.art(c,"tab-$s${if(i==tab)"-on"else""}.png",rpgRect(x-13,y+19,26f,26f));p.text(c,s.replaceFirstChar{it.uppercase()},x,y+52,11f,if(i==tab)"#EAF6FF"else"#8FAEC4",i==tab)}
    }
    private fun drawInventory(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        p.bowl(c,l,true,if(calm||modal)null else artTime(t));p.magic(c,"inventoryHeader",rpgRect(0f,0f,l.w,l.top+90),if(modal)0f else .3f,0f,"#6CC4FF",oy=(l.top+26)/(l.top+90),reach=96f,sparkle=.5f,rays=0f);p.text(c,"INVENTORY",l.w/2,l.top+30,15f,heavy=true);p.iconButton(c,8f,l.top+8,"\ue04c");p.iconButton(c,l.w-52,l.top+8,"\ue465")
        p.fill(c,rpgRect(12f,l.top+92,l.w-24,3*l.inventoryHeight+64),listOf("#0B1C2A","#091621"),18f,"#12293B")
        val newOrder=order();val u=if(calm)1f else smooth((t-sortAt)/.54f)
        rpgPotions.forEachIndexed{i,b->val slot=newOrder.indexOf(i);val r=rectMix(l.inventoryCard(oldOrder.indexOf(i)),l.inventoryCard(slot),u)
            p.fill(c,r,listOf("#0E2232","#0A1825"),14f,if(equipped==i)"#883FB6FF"else"#142D41")
            if(!(modal&&flight==i))p.potion(c,b,rpgRect(r.left+2,r.top+1,l.inventoryWidth-2,r.height()-44),artTime(t),wobble()*(if(i%2==0)1 else -1),.85f,calm,"inventory$i",.7f)
            val quantity="x ${b.qty}";val nameWidth=p.textWidth(b.name,13f,true);val quantityWidth=p.textWidth(quantity,13f,true);val nameLeft=r.centerX()-(nameWidth+4+quantityWidth)/2
            p.text(c,b.name,nameLeft,r.bottom-39,13f,heavy=true,align=Paint.Align.LEFT);p.text(c,quantity,nameLeft+nameWidth+4,r.bottom-39,13f,"#F6C453",true,Paint.Align.LEFT);p.paragraph(c,b.effect,rpgRect(r.left+6,r.bottom-27,r.width()-12,20f),10f,"#8FAEC4",maxLines=1)
            if(equipped==i){p.fill(c,rpgRect(r.right-31,r.top+9,22f,22f),listOf("#5CCBFF","#2EA8FF","#1A84E4"),11f,diagonal=true);p.glyph(c,"\ue070",r.right-20,r.top+20,13f)}
        }
    }
    fun modalOpacity(t:Float)=if(calm)1f else if(closing)1-smooth((t-closeAt)/.46f)else smooth((t-openAt)/.46f)
    private fun drawModal(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        val amount=modalOpacity(t)
        val shade=Paint();shade.color=android.graphics.Color.argb((.38f*amount*255).toInt(),2,10,18);c.drawRect(0f,0f,l.w,l.h,shade)
        val layer=c.saveLayerAlpha(0f,0f,l.w,l.h,(amount*255).toInt());c.scale(.94f+.06f*amount,.94f+.06f*amount,l.w/2,l.h/2);c.translate(0f,(1-amount)*36)
        p.magic(c,"modal",rpgRect(0f,0f,l.w,l.h),if(closing)0f else 1f,if(closing||calm)0f else .45f,rpgPotions[index].tint,oy=(l.modalTop+4)/l.h,reach=170f);p.panel(c,l.modalPanel,if(calm)140f else 36+104*smooth((t-openAt-.22f)/.3f),28f,24f,glow=.5f,top="#0F2435",bottom="#0A1824",stroke="#1B3E57",shimmerTime=if(calm||closing)null else artTime(t));p.text(c,"Potions",l.w/2,l.modalTop+16,15f,heavy=true)
        c.save();c.clipRect(16f,l.modalCard.top-6,l.w-16,l.modalCard.bottom+50)
        val trackIndex=mix(oldIndex.toFloat(),index.toFloat(),if(calm)1f else smooth((t-carouselAt)/.4f))
        rpgPotions.forEachIndexed{i,b->
            val signed=i-trackIndex-drag/l.modalStride;val d=min(abs(signed),2f);val e=min(d,1f).pow(1.6f);val s=1-.08f*e-.04f*max(0f,d-1);val alpha=(1-.42f*e-.45f*max(0f,d-1)).coerceIn(0f,1f)
            val r=rpgRect(l.modalCard.left+(i-trackIndex)*l.modalStride+drag,l.modalCard.top,l.modalWidth,372f);if(r.right<0||r.left>l.w)return@forEachIndexed
            val saved=c.saveLayerAlpha(r.left-25,r.top-20,r.right+25,r.bottom+35,(alpha*255).toInt());c.scale(s,s,r.centerX(),r.centerY());p.fill(c,r,listOf("#11283A","#0B1B29"),18f,if(pending==i)"#995CC4FF"else"#1A3A52")
            val well=rpgRect(r.left+7,r.top+7,r.width()-12,156f);p.fill(c,well,listOf("#0A1724","#0C1D2C"),13f)
            if(!(flight==i&&(closing||t-openAt<.76f))){c.save();c.clipRoundRectRpg(well,13f);p.potion(c,b,rpgRect(well.left-signed.coerceIn(-1.4f,1.4f)*18,r.top-20,well.width(),187f),artTime(t),wobble(),if(i==index)1f else .5f,calm,"modal$i",if(i==index)1f else .5f);c.restore()}
            p.paragraph(c,b.name,rpgRect(r.left+13,r.top+172,r.width()-26,20f),15f,heavy=true,maxLines=1)
            p.paragraph(c,b.desc,rpgRect(r.left+15,r.top+194,r.width()-30,30f),11f,"#8FAEC4")
            listOf(Triple("orb-attack","Attack",b.attack),Triple("orb-defense","Defense",b.defense),Triple("orb-magic","Magic",b.magic)).forEachIndexed{k,v->val x=r.centerX()-58;val y=r.top+233+k*27;p.art(c,"${v.first}.png",rpgRect(x,y,22f,22f));p.text(c,v.second,x+28,y+11,13f,align=Paint.Align.LEFT);p.text(c,"+ ${v.third}",x+28+p.textWidth(v.second,13f)+6,y+11,13f,"#F6C453",true,Paint.Align.LEFT)}
            p.button(c,rpgRect(r.left+13,r.bottom-53,r.width()-26,40f),if(pending==i)"UnEquip Item"else"Equip Item",if(pending==i)"ember"else"azure",14f,icon=if(pending==i)"\ue1b2"else"\ue070");c.restoreToCount(saved)
        }
        c.restore();val by=l.modalCard.bottom+20;val available=l.w-60;val cancel=(available-12)/2.45f
        p.button(c,rpgRect(30f,by,cancel,52f),"Cancel","steel");p.button(c,rpgRect(42+cancel,by,available-cancel-12,52f),"Save Changes");p.magic(c,"flash",rpgRect(0f,0f,l.w,l.h),0f,0f,rpgPotions[index].tint);c.restoreToCount(layer);p.iconButton(c,l.w-54,l.top+2,"\ue1b2",false)
    }
    companion object { const val LOOP=16f }
}
private fun AndroidCanvas.clipRoundRectRpg(r:RectF,radius:Float){val path=android.graphics.Path();path.addRoundRect(r,radius,radius,android.graphics.Path.Direction.CW);clipPath(path)}
