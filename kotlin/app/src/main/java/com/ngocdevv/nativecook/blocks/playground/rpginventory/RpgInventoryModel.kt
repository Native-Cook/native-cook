package com.ngocdevv.nativecook.blocks.playground.rpginventory

import android.graphics.RectF

internal data class RpgPotion(val id: String, val name: String, val kind: String, val tint: String, val base: String, val qty: Int, val effect: String, val desc: String, val attack: Int, val defense: Int, val magic: Int) {
    val fill get() = .22f + .78f * qty / 6f
}
internal val rpgPotions = listOf(
    RpgPotion("life", "Life Potion", "round", "#FF4062", "#B3102E", 3, "Restores 50 HP", "Sweet and quick.\nCloses fresh wounds.", 1, 3, 5),
    RpgPotion("mana", "Mana Elixir", "hex", "#6BFF8E", "#0EA845", 4, "Restores 40 MP", "Moss and moonwater.\nClears the mind.", 1, 1, 6),
    RpgPotion("clarity", "Elixir of Clarity", "cone", "#5CC0FF", "#6B3DFF", 4, "Boosts magic by +5 for 1 round", "Sharpens focus until the next turn.", 2, 1, 5),
    RpgPotion("phoenix", "Phoenix Draught", "drop", "#FFD45C", "#FF5A1F", 3, "Revives with 30 HP", "Ember-bright and fierce.\nRise once more.", 4, 2, 2),
    RpgPotion("heart", "Heartbloom Tonic", "onion", "#FF6FE0", "#A21EFF", 3, "Restores 80 HP over time", "Petals steeped at dusk.\nMends deeply.", 1, 4, 3),
)
internal data class RpgChoice(val text: String, val stats: List<String>, val xp: Float)
internal val rpgChoices = listOf(
    RpgChoice("Break the seal using a spell", listOf("58/100", "320", "-3", "-1"), .9f),
    RpgChoice("Read the runes carefully first", listOf("72/100", "300", "-1", "+4"), .76f),
    RpgChoice("Leave and return with help", listOf("72/100", "320", "-1", "+2"), .62f),
)
internal data class RpgBottleMeta(val left: Float, val right: Float, val top: Float, val full: Float, val empty: Float = .9087f)
internal val rpgBottleMeta = mapOf(
    "round" to RpgBottleMeta(.1629f,.8371f,.4315f,.5409f),
    "hex" to RpgBottleMeta(.1988f,.8012f,.4106f,.5409f),
    "cone" to RpgBottleMeta(.1765f,.8235f,.3802f,.5584f),
    "drop" to RpgBottleMeta(.3055f,.6945f,.3698f,.4650f),
    "onion" to RpgBottleMeta(.2471f,.7529f,.3851f,.5292f),
)
internal fun rpgRect(x: Float, y: Float, w: Float, h: Float) = RectF(x,y,x+w,y+h)
internal fun rpgBottleRect(x: Float, y: Float, width: Float, h: Float): RectF = rpgRect(x+(width-kotlin.math.round(h*640f/768f))/2,y,kotlin.math.round(h*640f/768f),h)
internal class RpgLayout(val w: Float, val h: Float, val top: Float, val bottom: Float) {
    val chapterCard = rpgRect(14f, top+184f,w-28f,199f)
    val choicesTop = chapterCard.bottom+31f
    fun choice(i:Int) = rpgRect(28f,choicesTop+i*71f,w-56f,56f)
    fun slot(i:Int) = rpgRect(w/2-118.5f+i*83f,choicesTop+222f,71f,71f)
    val slotBottle get() = rpgBottleRect(slot(1).left,slot(1).top+35.5f-80*.61f,71f,80f)
    val inventoryWidth = (w-24f-28f-13f)/2f
    val inventoryHeight = kotlin.math.round(inventoryWidth*1.16f)
    fun inventoryCard(slot: Int) = rpgRect(26f+(slot%2)*(inventoryWidth+13f),top+106f+(slot/2)*(inventoryHeight+18f),inventoryWidth,inventoryHeight)
    fun inventoryBottle(slot: Int): RectF { val c=inventoryCard(slot);return rpgBottleRect(c.left,c.top,c.width(),c.height()-44) }
    val modalWidth = minOf(228f,w-128f)
    val modalTop = maxOf(top+96f,(h-510f)/2+22f)
    val modalPanel = rpgRect(14f,modalTop,w-28f,510f)
    val modalCard = rpgRect(34f,modalTop+46f,modalWidth,372f)
    val modalBottle get() = rpgBottleRect(34f,modalCard.top+kotlin.math.round(6+156/2f-187*.56f),modalWidth,187f)
    val modalStride = modalWidth+16f
}

/** The source meter spring, mass1/stiffness70/damping15.5. */
internal data class RpgMeterTransition(val at:Float,val from:Float,val to:Float,val velocity:Float) {
    fun value(now:Float):Float {val t=kotlin.math.max(0f,now-at);val x=from-to;val d=7.75f;val f=kotlin.math.sqrt(70f-d*d);val b=(velocity+d*x)/f;return to+kotlin.math.exp(-d*t)*(x*kotlin.math.cos(f*t)+b*kotlin.math.sin(f*t))}
    fun speed(now:Float):Float {val t=kotlin.math.max(0f,now-at);val x=from-to;val d=7.75f;val f=kotlin.math.sqrt(70f-d*d);val b=(velocity+d*x)/f;return kotlin.math.exp(-d*t)*((-d*x+b*f)*kotlin.math.cos(f*t)+(-d*b-x*f)*kotlin.math.sin(f*t))}
}
