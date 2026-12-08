import { useEffect, useMemo, useRef, useState } from 'react'
import { View, type ViewRef } from 'nitro-ui-renderer'
import {
  BallActionView, BallCanvasView, BallStageView, BallTextMetrics, BallTextView, TouchView,
  type NativeBallActionView, type NativeBallCanvasView, type NativeBallStageView, type NativeTouchView,
} from 'app-ballfx'
import { MotionPreferences } from 'app-motionpreferences'
import { BALL_BLURB, getBall } from './ballCatalog'
import { ballFacts, groundFromBall, wordmark } from './ballEditorial'
import { chooseBallOrder } from './chooseBallOrder'
import {
  cyclicDelta, GestureRace, panPosition, panTarget, pickerSourceBoundarySize, PICKER_BALL_CENTER_FRACTION,
  PressFeedback, Spring, TILT_HOME_SPRING, tiltPosition, wrapIndex,
} from './motion'

const metrics = new BallTextMetrics()
const preferences = new MotionPreferences()
const order = chooseBallOrder()
const total = order.length
const grounds = order.map(id => groundFromBall(getBall(id).fx.aura))
const canvasBalls = order.map(id => JSON.stringify({ ...getBall(id), hero: wordmark(getBall(id).label)[0] }))
const labels = order.map(id => getBall(id).label)
const fill = { position: 'absolute', left: 0, top: 0, width: '100%', height: '100%' } as const

type Props = { width: number; height: number; topInset: number; bottomInset: number; initialSlot: number }
type GestureMode = 'pending' | 'pan' | 'tilt' | 'button' | 'failed'

export function ChooseYourBall({ width, height, topInset, bottomInset, initialSlot }: Props) {
  const start = wrapIndex(initialSlot, total)
  const [preview, setPreview] = useState(start)
  const [typeScale, setTypeScale] = useState(() => metrics.fontScale())
  const ball = getBall(order[preview]!)
  const facts = ballFacts(ball, BALL_BLURB[ball.id])
  const sourceBoundary = pickerSourceBoundarySize(width, height < 740)
  const stripTop = height - Math.max(bottomInset, 14) - 42
  const buttonHeight = Math.max(56, Math.ceil(typeScale * 19.1 + 24))
  const buttonTop = stripTop - 14 - buttonHeight
  const chipHeight = 10 + Math.ceil(typeScale * 10.75)
  const chipTop = buttonTop - 14 - chipHeight
  const canvas = useRef<NativeBallCanvasView | null>(null)
  const stage = useRef<NativeBallStageView | null>(null)
  const action = useRef<NativeBallActionView | null>(null)
  const touch = useRef<NativeTouchView | null>(null)
  const button = useRef<ViewRef | null>(null)
  const underlay = useRef<ViewRef | null>(null)
  const carousel = useMemo(() => new Spring(start), [start])
  const tilt = useMemo(() => new Spring(0, TILT_HOME_SPRING), [])
  const press = useMemo(() => new PressFeedback(), [])
  const runtime = useRef({
    preview: start, reducedMotion: preferences.isReducedMotionEnabled(),
    down: false, mode: 'pending' as GestureMode, x: 0, y: 0, lastX: 0,
    lastTime: 0, velocityX: 0, began: 0, home: start, resume: start, panStart: start, originX: 0, originY: 0, race: new GestureRace(),
  })
  const layout = useRef({ stripTop, buttonTop, buttonHeight, typeScale })
  layout.current = { stripTop, buttonTop, buttonHeight, typeScale }

  const select = (slot: number) => {
    const here = Math.round(carousel.value)
    const target = here + cyclicDelta(slot, here, total)
    if (runtime.current.reducedMotion) carousel.set(target)
    else carousel.to(target)
  }

  function onTouch(phase: number, x: number, y: number) {
    const s = runtime.current
    const now = performance.now()
    const geometry = layout.current
    if (phase === 5) { select(x); return }
    if (phase === 6 || phase === 7) { select(wrapIndex(s.preview + (phase === 6 ? 1 : -1), total)); return }
    // The standalone RN Equip action has no navigation handler.
    if (phase === 4) return
    if (phase === 0) {
      s.down = true
      s.x = s.lastX = x
      s.y = y
      s.lastTime = s.began = now
      s.velocityX = 0
      s.race.begin(!s.reducedMotion)
      s.panStart = carousel.value
      s.home = Math.round(carousel.value)
      s.resume = carousel.active ? carousel.target : Math.round(carousel.value)
      carousel.set(carousel.value)
      s.mode = x >= 18 && x <= width - 18 && y >= geometry.buttonTop && y <= geometry.buttonTop + geometry.buttonHeight ? 'button' : 'pending'
      if (s.mode === 'button') press.set(true, now)
      return
    }
    if (!s.down) return
    const dx = x - s.x, dy = y - s.y
    const elapsed = now - s.lastTime
    if (phase === 1 && elapsed > 0) {
      s.velocityX = (x - s.lastX) * 1000 / elapsed
      s.lastX = x
      s.lastTime = now
    }
    if (phase === 1 && (s.mode === 'pending' || s.mode === 'button')) {
      const next = s.race.update(dx, dy)
      if (next !== 'pending') {
        if (s.mode === 'button') press.set(false, now)
        s.mode = next
        s.originX = x
        s.originY = y
      } else if (s.mode === 'button' && (x < 18 || x > width - 18 || y < geometry.buttonTop || y > geometry.buttonTop + geometry.buttonHeight)) {
        press.set(false, now)
        s.mode = 'pending'
      }
    }
    if (phase === 1) {
      if (s.mode === 'pan') carousel.set(panPosition(s.panStart, s.home, x - s.originX))
      if (s.mode === 'tilt') tilt.set(tiltPosition(y - s.originY))
    }
    if (phase === 2 || phase === 3) {
      s.down = false
      press.set(false, now)
      if (s.mode === 'pan') {
        const velocity = now - s.lastTime < 80 ? s.velocityX : 0
        const target = phase === 3 ? Math.round(carousel.value) : panTarget(carousel.value, s.home, velocity)
        if (s.reducedMotion) carousel.set(target)
        else carousel.to(target)
      } else if (s.mode === 'tilt') {
        tilt.to(0)
      } else if (phase === 2 && s.mode === 'pending' && Math.abs(dx) < 10 && Math.abs(dy) < 10 && s.y >= geometry.stripTop - 10 && s.y <= geometry.stripTop + 36 + 10) {
        const relative = (x - width / 2) / 40
        const nearest = Math.round(carousel.value + relative)
        if (Math.abs(relative) < 3 && Math.abs(cyclicDelta(nearest, carousel.value, total)) < 3) select(wrapIndex(nearest, total))
      }
      // A touch stops the carousel's spring. When no pan took over and nothing set a new target,
      // carry on to where it was going (the React Native version leaves the ball between slots).
      if (s.mode !== 'pan' && !carousel.active && Math.abs(carousel.value - s.resume) > 1e-3) {
        if (s.reducedMotion) carousel.set(s.resume)
        else carousel.to(s.resume)
      }
    }
  }

  useEffect(() => {
    const c = canvas.current
    c?.setPalette(grounds)
    c?.setBalls(canvasBalls)
    let last = performance.now()
    let preferenceAt = -Infinity
    let shown = -1
    let handle = 0
    function frame(now: number) {
      const s = runtime.current
      const dt = Math.max(0, (now - last) / 1000)
      last = now
      if (now - preferenceAt > 500) {
        preferenceAt = now
        const reduced = preferences.isReducedMotionEnabled()
        if (reduced !== s.reducedMotion) {
          s.reducedMotion = reduced
          if (reduced) tilt.set(0)
          shown = -1
        }
        const nextScale = metrics.fontScale()
        if (nextScale !== layout.current.typeScale) setTypeScale(nextScale)
      }
      const offset = carousel.advance(dt)
      const tiltValue = s.reducedMotion ? 0 : tilt.advance(dt)
      const index = wrapIndex(Math.round(offset), total)
      s.preview = index
      const current = getBall(order[index]!)
      if (shown !== index) {
        shown = index
        setPreview(index)
        const [hero, tail] = wordmark(current.label)
        c?.setWordmark(hero, tail)
        action.current?.setLabel(`EQUIP ${current.label.toUpperCase()}`, index, s.reducedMotion)
      }
      const l = layout.current
      c?.setScene([offset, 0, sourceBoundary, l.stripTop, 36, s.reducedMotion ? 1 : 0, 1])
      stage.current?.setPose(offset, tiltValue, current.id, s.reducedMotion)
      touch.current?.setControls(labels, offset, l.stripTop, l.buttonTop, l.buttonHeight, current.label)
      const p = press.at(now)
      const scale = 1 - p * 0.03
      button.current?.setScale(scale, scale, 1)
      if (underlay.current) underlay.current.opacity = p * 0.1
      handle = requestAnimationFrame(frame)
    }
    handle = requestAnimationFrame(frame)
    return () => cancelAnimationFrame(handle)
  }, [carousel, tilt, press, sourceBoundary])

  return (
    <View layout={{ width, height }}>
      <BallCanvasView ref={canvas} layout={fill} isUserInteractionEnabled={false} />
      <BallStageView ref={stage} isUserInteractionEnabled={false} layout={{ position: 'absolute', left: (width - sourceBoundary) / 2,
        top: height * PICKER_BALL_CENTER_FRACTION - sourceBoundary / 2, width: sourceBoundary, height: sourceBoundary }} />
      <View isUserInteractionEnabled={false} layout={{ position: 'absolute', top: Math.max(topInset, 12) + 4, left: 18, right: 18, height: 18 * typeScale,
        flexDirection: 'row', alignItems: 'baseline', justifyContent: 'space-between' }}>
        <BallTextView text="YOUR BELT" fontSize={9} kern={1.9} color="#F0C548" layout={{ width: metrics.width('YOUR BELT', 9, 1.9, 900, false), height: 12 * typeScale }} />
        <BallTextView text={`${String(preview + 1).padStart(2, '0')} / ${total}`} fontSize={10} weight={800} kern={1.2} tabular color="#FFFFFF73"
          layout={{ width: metrics.width('26 / 26', 10, 1.2, 800, true), height: 13 * typeScale }} />
      </View>
      <View isUserInteractionEnabled={false} layout={{ position: 'absolute', top: chipTop, left: 0, right: 0, height: chipHeight,
        flexDirection: 'row', justifyContent: 'center', gap: 7 }}>
        {facts.map(fact => (
          <View key={fact} style={{ background: '#FFFFFF17', borderColor: '#FFFFFF29', cornerRadius: 999 }}
            layout={{ height: chipHeight, borderWidth: 0.5, paddingHorizontal: 11, justifyContent: 'center' }}>
            <BallTextView text={fact} fontSize={9} weight={800} kern={0.9} color="#FFFFFFE6"
              layout={{ width: metrics.width(fact, 9, 0.9, 800, false), height: chipHeight - 10 }} />
          </View>
        ))}
      </View>
      <View ref={button} isUserInteractionEnabled={false} layout={{ position: 'absolute', left: 18, right: 18, top: buttonTop, height: buttonHeight }}
        style={{ background: '#F4F7FA', cornerRadius: 17 }}>
        <BallActionView ref={action} layout={fill} isUserInteractionEnabled={false} />
        <View layout={{ position: 'absolute', left: 14, right: 14, top: 0, height: 0.5 }} style={{ background: '#FFFFFFF2' }} />
        <View ref={underlay} layout={fill} style={{ background: '#071015', cornerRadius: 17, opacity: 0 }} />
      </View>
      <TouchView ref={touch} onTouch={onTouch} layout={fill} />
    </View>
  )
}
