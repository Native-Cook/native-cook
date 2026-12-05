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
    val engine = remember { RpgEngine(calm) { haptic.performHapticFeedback(HapticFeedbackType.LongPress) } }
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
                    engine.slosh=velocity/800f;revision++
                }},
                onDragEnd={if(engine.modal){engine.touch();val projected=delta+(velocity*.14f).coerceIn(-160f,160f);if(abs(projected)>engine.layout.modalStride*.26f)engine.goTo((engine.index+if(projected<0)1 else -1).coerceIn(0,4));engine.drag=0f;engine.slosh=(velocity/600f).coerceIn(-4f,4f);engine.sloshAt=engine.now;revision++}},
                onDragCancel={engine.drag=0f;revision++},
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

private class RpgEngine(val calm:Boolean,val land:()->Unit) {
    lateinit var layout:RpgLayout
    var now=0f;var inventory=false;var sorted=false;var equipped:Int?=0
    var choice=2;var oldChoice=2;var choiceAt=-10f;var tab=2
    var modal=false;var closing=false;var index=0;var oldIndex=0;var carouselAt=-10f
    var pending:Int?=null;var openAt=0f;var closeAt=0f;var flight:Int?=null
    var flightFrom:RectF?=null;var flightTo:RectF?=null;var sortAt=-10f
    var oldOrder=listOf(0,1,2,3,4);var arrivalAt=-10f;var slosh=0f;var sloshAt=-10f;var drag=0f
    private var queuedClose:Boolean?=null;private var queueAt=0f
    private var lastTouch=-10f;private var demoOrigin=0f;private var lastBeat=-1;private var manual=false
    fun touch(){lastTouch=now;manual=true}
    fun order()=if(sorted)rpgPotions.indices.sortedWith(compareByDescending<Int>{rpgPotions[it].qty}.thenBy{rpgPotions[it].name})else rpgPotions.indices.toList()
    fun pick(i:Int){if(i!=choice){oldChoice=choice;choice=i;choiceAt=now;land()}}
    fun sort(){oldOrder=order();sorted=!sorted;sortAt=now;sloshAt=now;slosh=3f;land()}
    fun goTo(i:Int){if(i!=index){oldIndex=index;index=i;carouselAt=now;sloshAt=now;slosh=if(i>oldIndex)-2.6f else 2.6f;land()}}
    private fun origin(i:Int):RectF?=if(inventory)layout.inventoryBottle(order().indexOf(i))else if(equipped==i)layout.slotBottle else null
    fun open(i:Int?){modal=true;closing=false;index=i?:0;oldIndex=index;pending=equipped;openAt=now;flight=if(calm)null else i?.takeIf{origin(it)!=null};flightFrom=flight?.let(::origin);flightTo=layout.modalBottle;slosh=-2.6f;sloshAt=now}
    fun toggle(){pending=if(pending==index)null else index;slosh=if(pending==index)2.2f else -2.2f;sloshAt=now;land()}
    fun close(commit:Boolean){if(!modal||closing||queuedClose!=null)return
        val target=if(inventory)index else if(commit)pending else equipped
        if(target!=null&&target!=index&&!calm){goTo(target);queuedClose=commit;queueAt=now;return}
        if(commit){equipped=pending;land()}
        if(calm){modal=false;closing=false;flight=null;return}
        closing=true;closeAt=now;flight=target;flightFrom=layout.modalBottle;flightTo=target?.let{if(inventory)layout.inventoryBottle(order().indexOf(it))else layout.slotBottle};slosh=2.4f;sloshAt=now
    }
    private fun clearModal(){modal=false;closing=false;flight=null;queuedClose=null}
    fun reset(){inventory=false;sorted=false;equipped=0;choice=2;oldChoice=2;tab=2;modal=false;closing=false;flight=null;drag=0f;choiceAt=-10f;sortAt=-10f;arrivalAt=-10f;queuedClose=null}
    fun tick(t:Float,auto:Boolean):Boolean {
        now=t;var dirty=false
        queuedClose?.let{commit->if(now-queueAt>.38f){queuedClose=null;close(commit);dirty=true}}
        if(modal&&!closing&&flight!=null&&now-openAt>.76f){flight=null;arrivalAt=now;land();dirty=true}
        if(modal&&closing&&now-closeAt>(if(calm).12f else .74f)){modal=false;closing=false;flight=null;arrivalAt=now;sloshAt=now;slosh=2.8f;land();dirty=true}
        if(!auto||calm)return dirty
        if(manual){if(now-lastTouch<2f)return dirty;reset();demoOrigin=now;lastBeat=-1;manual=false;dirty=true}
        val tLoop=(now-demoOrigin)%LOOP
        val beat=when {tLoop<1.5f->0;tLoop<2.7f->1;tLoop<3.5f->2;tLoop<5.3f->3;tLoop<6.4f->4;tLoop<7.4f->5;tLoop<9f->6;tLoop<10.5f->7;tLoop<11.6f->8;tLoop<12.8f->9;tLoop<13.7f->10;tLoop<14.7f->11;else->12}
        if(beat!=lastBeat){
            lastBeat=beat;dirty=true
            // Each beat establishes its resting state too: a slow frame can skip a beat.
            // Keep the story on wall time instead of leaving a skipped modal open.
            if(beat in 2..11){choice=0;oldChoice=0}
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
            return listOf(label("Potions",rpgRect(14f,l.modalTop,l.w-28,28f)),label(p.name+". "+p.desc.replace('\n',' '),rpgRect(r.left+12,r.top+166,r.width()-24,58f)),label("Attack +${p.attack}, Defense +${p.defense}, Magic +${p.magic}",rpgRect(r.left+12,r.top+243,r.width()-24,76f)))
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
            for(i in 0..4){val x=l.modalCard.left+(i-index)*l.modalStride;if(x<l.w-14&&x+l.modalWidth>14){val r=rpgRect(max(16f,x),l.modalCard.top,min(l.w-16,x+l.modalWidth)-max(16f,x),372f);if(i!=index)add("Show ${rpgPotions[i].name}",r){goTo(i)}else add(if(pending==i)"UnEquip Item"else"Equip Item",rpgRect(x+12,l.modalCard.bottom-52,l.modalWidth-24,40f)){toggle()}}}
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
        p.backdrop(c,l,artTime(t),calm)
        if(inventory)drawInventory(c,p,l,t)else drawChapter(c,p,l,t)
    }
    fun drawOverlay(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        if(modal)drawModal(c,p,l,t)
        if(modal&&flight!=null){val r=flightRect();if(r!=null)p.potion(c,rpgPotions[flight!!],r,artTime(t),wobble(),.9f,calm)}
    }
    private fun drawChapter(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        p.bowl(c,l,false);p.iconButton(c,8f,l.top-6,"\ue04c");p.iconButton(c,l.w-52,l.top-6,"\ue465")
        p.glow(c,l.w/2,l.top+16,100f,"#5CB8FF",.09f);p.art(c,"bolt.png",rpgRect(l.w/2-70,l.top+1,30f,30f));p.text(c,"Level:",l.w/2-7,l.top+16,18f,heavy=true);p.text(c,"4",l.w/2+36,l.top+16,18f,"#2EA8FF",true)
        val xp=rpgRect(16f,l.top+73,l.w-32,24f);p.fill(c,xp,listOf("#081B2A","#081B2A"),12f,"#15354C")
        val ease=if(calm)1f else smooth((t-choiceAt)/.45f);val value=mix(rpgChoices[oldChoice].xp,rpgChoices[choice].xp,ease)
        p.glow(c,xp.left+xp.width()*value,xp.centerY(),26f,"#2EA8FF",.34f);p.fill(c,rpgRect(xp.left+2,xp.top+2,max(3f,(xp.width()-4)*value),20f),listOf("#0479D8","#2AA6EC"),10f)
        val chipW=(l.w-62)/4;val icons=listOf("orb-heart","orb-coin","orb-flame","orb-drop")
        for(i in 0..3){val x=16+i*(chipW+10);p.fill(c,rpgRect(x,l.top+122,chipW,32f),listOf("#12293B","#0B1B29"),16f,"#17354D");p.art(c,"${icons[i]}.png",rpgRect(x-1,l.top+121,34f,34f));p.text(c,rpgChoices[choice].stats[i],x+34+(chipW-42)/2,l.top+138,13f,heavy=true)}
        p.panel(c,l.chapterCard);p.aura(c,rpgRect(15f,l.chapterCard.top+24,l.w-30,174f),"haze",artTime(t),.3f,a="#1C6FC0",b="#4FB4FF");val seal=rpgRect(l.w/2-82,l.chapterCard.top+29,164f,164f)
        if(!p.aura(c,seal,"seal",artTime(t),.15f,if(calm||t-choiceAt>1.2f)0f else exp(-(t-choiceAt)*2.4f)))p.art(c,"seal.png",seal,.2f)
        p.text(c,"CHAPTER 3",l.w/2,l.chapterCard.top+15,13f,heavy=true)
        listOf("“The magical seal hums beneath","your hand. It could be broken —","but at a cost.”").forEachIndexed{i,s->p.text(c,s,l.w/2,l.chapterCard.top+88+i*22,16f,"#E3EEF6")}
        val selected=rectMix(l.choice(oldChoice),l.choice(choice),ease);p.glow(c,selected.centerX(),selected.centerY()+10,selected.width()*.5f,"#2EA8FF",.2f);p.fill(c,selected,listOf("#5CCBFF","#2EA8FF","#1A84E4"),12f,"#669EDCFF")
        if(!calm)p.burst(c,l.choice(choice).right-30,l.choice(choice).centerY(),t-choiceAt-.2f,"#8FD8FF",.24f)
        p.aura(c,selected,"sheen",artTime(t),if(calm)0f else 1f,a="#BFE9FF",b="#BFE9FF",radius=12f)
        rpgChoices.forEachIndexed{i,ch->val r=l.choice(i);if(i!=choice&&i!=oldChoice||ease>=.99f&&i!=choice)p.fill(c,r,listOf("#0D2132","#11283B"),12f,"#11293C");p.text(c,ch.text,r.centerX(),r.centerY(),15f,if(i==choice)"#FFFFFF"else"#E4EEF6",true)}
        for(i in 0..2){val r=l.slot(i);p.fill(c,r,listOf("#0F2437","#0B1C2A"),16f,"#10263A");if(i==0){p.glow(c,r.centerX(),r.centerY(),34f,"#FF5A2E",.3f);p.art(c,"shield.png",rpgRect(r.centerX()-26,r.centerY()-26,52f,52f))}else if(i==2){p.glow(c,r.centerX(),r.centerY(),34f,"#5E8BFF",.3f);p.art(c,"drop.png",rpgRect(r.centerX()-24,r.centerY()-24,48f,48f))}else if(equipped==null)p.glyph(c,"\ue141",r.centerX(),r.centerY(),24f)}
        equipped?.let{if(!(modal&&flight==it))p.potion(c,rpgPotions[it],l.slotBottle,artTime(t),wobble(),.45f,calm)}
        if(!calm)p.burst(c,l.slot(1).centerX(),l.slot(1).centerY(),t-arrivalAt,"#8FD8FF",.42f)
        drawTabs(c,p,l)
    }
    private fun drawTabs(c:AndroidCanvas,p:RpgPainter,l:RpgLayout) {
        val y=l.h-l.bottom-42;val column=(l.w-16)/5;val cx=8+column*(tab+.5f);val edge=tab==0||tab==4
        p.panel(c,rpgRect(0f,y,l.w,l.bottom+42),if(edge)1f else 92f,if(edge).1f else 15f,26f)
        p.fill(c,rpgRect(cx-35,y+if(edge)18 else 3,70f,if(edge)48f else 63f),listOf("#1E4A6C","#12324B","#000B1E2E"),18f)
        listOf("you","talents","history","voyage","diary").forEachIndexed{i,s->val x=8+column*(i+.5f);p.art(c,"tab-$s${if(i==tab)"-on"else""}.png",rpgRect(x-13,y+19,26f,26f));p.text(c,s.replaceFirstChar{it.uppercase()},x,y+52,11f,if(i==tab)"#EAF6FF"else"#8FAEC4",i==tab)}
    }
    private fun drawInventory(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        p.bowl(c,l,true);p.glow(c,l.w/2,l.top+25,100f,"#6CC4FF",.09f);p.text(c,"INVENTORY",l.w/2,l.top+30,15f,heavy=true);p.iconButton(c,8f,l.top+8,"\ue04c");p.iconButton(c,l.w-52,l.top+8,"\ue465")
        p.fill(c,rpgRect(12f,l.top+92,l.w-24,3*l.inventoryHeight+64),listOf("#0B1C2A","#091621"),18f,"#12293B")
        val newOrder=order();val u=if(calm)1f else smooth((t-sortAt)/.54f)
        rpgPotions.forEachIndexed{i,b->val slot=newOrder.indexOf(i);val r=rectMix(l.inventoryCard(oldOrder.indexOf(i)),l.inventoryCard(slot),u)
            p.fill(c,r,listOf("#0E2232","#0A1825"),14f,if(equipped==i)"#883FB6FF"else"#142D41")
            if(!(modal&&flight==i))p.potion(c,b,rpgBottleRect(r.left,r.top,r.width(),r.height()-44),artTime(t),wobble()*(if(i%2==0)1 else -1),.85f,calm)
            p.text(c,b.name,r.centerX()-12,r.bottom-40,if(b.name.length>15)12f else 13f,heavy=true);p.text(c,"x ${b.qty}",r.right-18,r.bottom-40,13f,"#F6C453",true);p.text(c,b.effect,r.centerX(),r.bottom-22,10f,"#8FAEC4")
            if(equipped==i){p.fill(c,rpgRect(r.right-30,r.top+8,22f,22f),listOf("#5CCBFF","#1A84E4"),11f);p.glyph(c,"\ue070",r.right-19,r.top+19,13f)}
        }
    }
    fun modalOpacity(t:Float)=if(calm)1f else if(closing)1-smooth((t-closeAt)/.46f)else smooth((t-openAt)/.46f)
    private fun drawModal(c:AndroidCanvas,p:RpgPainter,l:RpgLayout,t:Float) {
        val amount=modalOpacity(t)
        val shade=Paint();shade.color=android.graphics.Color.argb((.38f*amount*255).toInt(),2,10,18);c.drawRect(0f,0f,l.w,l.h,shade)
        val layer=c.saveLayerAlpha(0f,0f,l.w,l.h,(amount*255).toInt());c.scale(.94f+.06f*amount,.94f+.06f*amount,l.w/2,l.h/2);c.translate(0f,(1-amount)*36)
        p.glow(c,l.w/2,l.modalTop+4,170f,rpgPotions[index].tint,.18f);if(!calm && pending==index)p.burst(c,l.modalBottle.centerX(),l.modalBottle.top+l.modalBottle.height()*.55f,t-sloshAt,rpgPotions[index].tint,.55f);p.panel(c,l.modalPanel,if(calm)140f else 36+104*smooth((t-openAt-.22f)/.3f),28f,24f);p.text(c,"Potions",l.w/2,l.modalTop+16,15f,heavy=true)
        c.save();c.clipRect(16f,l.modalCard.top-6,l.w-16,l.modalCard.bottom+50)
        val trackIndex=mix(oldIndex.toFloat(),index.toFloat(),if(calm)1f else smooth((t-carouselAt)/.4f))
        rpgPotions.forEachIndexed{i,b->
            val signed=i-trackIndex-drag/l.modalStride;val d=min(abs(signed),2f);val e=min(d,1f).pow(1.6f);val s=1-.08f*e-.04f*max(0f,d-1);val alpha=(1-.42f*e-.45f*max(0f,d-1)).coerceIn(0f,1f)
            val r=rpgRect(l.modalCard.left+(i-trackIndex)*l.modalStride+drag,l.modalCard.top,l.modalWidth,372f);if(r.right<0||r.left>l.w)return@forEachIndexed
            val saved=c.saveLayerAlpha(r.left-25,r.top-20,r.right+25,r.bottom+35,(alpha*255).toInt());c.scale(s,s,r.centerX(),r.centerY());p.fill(c,r,listOf("#11283A","#0B1B29"),18f,if(pending==i)"#995CC4FF"else"#1A3A52")
            val well=rpgRect(r.left+6,r.top+6,r.width()-12,156f);p.fill(c,well,listOf("#0A1724","#0C1D2C"),13f)
            if(!(flight==i&&(closing||t-openAt<.76f))){c.save();c.clipRoundRectRpg(well,13f);p.potion(c,b,rpgBottleRect(r.left-signed.coerceIn(-1.4f,1.4f)*18,r.top+6+78-187*.56f,r.width(),187f),artTime(t),wobble(),if(i==index)1f else .5f,calm);c.restore()}
            p.text(c,b.name,r.centerX(),r.top+181,15f,heavy=true)
            b.desc.split('\n').forEachIndexed{j,sentence->if(sentence.length>36){p.text(c,sentence.substringBeforeLast(" "),r.centerX(),r.top+203,10.5f,"#8FAEC4");p.text(c,sentence.substringAfterLast(" "),r.centerX(),r.top+217,10.5f,"#8FAEC4")}else p.text(c,sentence,r.centerX(),r.top+203+j*14,11f,"#8FAEC4")}
            listOf(Triple("orb-attack","Attack",b.attack),Triple("orb-defense","Defense",b.defense),Triple("orb-magic","Magic",b.magic)).forEachIndexed{k,v->val x=r.centerX()-58;val y=r.top+243+k*27;p.art(c,"${v.first}.png",rpgRect(x,y,22f,22f));p.text(c,v.second,x+28,y+11,13f,align=Paint.Align.LEFT);p.text(c,"+ ${v.third}",x+102,y+11,13f,"#F6C453",true)}
            p.button(c,rpgRect(r.left+12,r.bottom-52,r.width()-24,40f),if(pending==i)"×  UnEquip Item"else"✓  Equip Item",if(pending==i)"ember"else"azure",14f);c.restoreToCount(saved)
        }
        c.restore();val by=l.modalCard.bottom+20;val available=l.w-60;val cancel=(available-12)/2.45f
        p.button(c,rpgRect(30f,by,cancel,52f),"Cancel","steel");p.button(c,rpgRect(42+cancel,by,available-cancel-12,52f),"Save Changes");c.restoreToCount(layer);p.iconButton(c,l.w-54,l.top+2,"\ue1b2",false)
    }
    companion object { const val LOOP=16f }
}
private fun AndroidCanvas.clipRoundRectRpg(r:RectF,radius:Float){val path=android.graphics.Path();path.addRoundRect(r,radius,radius,android.graphics.Path.Direction.CW);clipPath(path)}
