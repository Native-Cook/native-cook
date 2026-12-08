import { useEffect, useMemo, useRef } from 'react'
import { View } from 'nitro-ui-renderer'
import { PickleWipeView, TouchView, type NativePickleWipeView, type NativeTouchView } from 'app-picklefx'
import { haptic } from './haptics'
import { loadImages } from './images'
import {
  LOOP,
  beginTouch,
  dragTouch,
  endTouch,
  fadeScene,
  fadeSwipe,
  fading,
  initialTouch,
  mod,
  restsAfter,
  takeHaptic,
  touchScene,
  type Touch,
} from './wipeMotion'

/*
 Pickle Flavour Wipe: a pantry shop's flavour browser for an invented pickle brand, jarful. Each
 flavour is a page in its own colour with a jar and its ingredients floating around it; a diagonal
 slash wipes the next flavour in (Mango → Lime → Garlic), the jar springs up from below, the
 ingredients pop out from behind it and the big title slides in with a smear. The last page lines
 the three jars up.

 Loop (LOOP = 10 s): rest on Mango → wipes at 1.0, 3.25, 5.5 s → the Trio line-up → Mango wipes back
 in at 7.75 s and settles → rest. Swipe left or right to wipe to the next or previous flavour: the
 edge follows the finger, release completes the wipe or springs it back. Reduced motion: the Mango
 page, still; swipes cross-fade.

 The pages are drawn with tgfx (PickleWipeView); this file owns the clock and the touches, as the
 React Native version's frame callback and gesture do, and sends the scene once a frame.
 */

const DESIGN_WIDTH = 393
const CTA_X = [179, 369]

type Props = {
  width: number
  height: number
  topInset: number
  bottomInset: number
  /** Reduce Motion: the Mango page, still; swipes cross-fade. */
  still: boolean
  /** Plays the flavour wipes on a loop of LOOP s. */
  autoPlay?: boolean
  /** Holds the clock at this many seconds (for comparing frames with the other versions). */
  pinAt?: number
}

export function PickleFlavourWipe({ width, height, topInset, bottomInset, still, autoPlay = false, pinAt }: Props) {
  const k = width / DESIGN_WIDTH
  const ctaTop = height / k - bottomInset / k - 16 - 56
  const wipeRef = useRef<NativePickleWipeView | null>(null)
  const touchRef = useRef<NativeTouchView | null>(null)

  // Everything the frame loop and the touches share. None of it renders.
  const state = useRef({
    clock: 0,
    last: -1, // timestamp of the previous frame (negative: none yet)
    touch: initialTouch() as Touch,
    asleep: false,
    owned: false,
    dragging: false,
    pressX: 0,
    lastX: 0,
    lastT: 0,
    speedX: 0,
  })

  useEffect(() => {
    let alive = true
    loadImages().then(({ jars, foods }) => {
      if (alive) wipeRef.current?.setImages(jars, foods)
    })
    return () => {
      alive = false
    }
  }, [])

  useEffect(() => {
    wipeRef.current?.setInsets(topInset, bottomInset)
  }, [topInset, bottomInset])

  const wake = () => {
    state.current.asleep = false
  }

  const onTouch = useMemo(
    () => (phase: number, x: number, y: number) => {
      const s = state.current
      const c = s.clock
      if (phase === 5 || phase === 6) {
        // VoiceOver: up is the next flavour, as a swipe to the left.
        const dx = phase === 5 ? -1 : 1
        s.touch = still ? fadeSwipe(s.touch, c, dx * 100) : endTouch(dragTouch(beginTouch(s.touch, c, autoPlay), c, dx * 120), c, dx * 1000)
        wake()
        return
      }
      if (phase === 0) {
        if (s.owned) return
        const y0 = y / k
        if (y0 > ctaTop - 8) {
          // The Add to basket pill.
          const x0 = x / k
          if (x0 >= CTA_X[0] && x0 <= CTA_X[1] && y0 < ctaTop + 56) haptic.light()
          return
        }
        s.owned = true
        s.dragging = false
        s.pressX = x
        s.lastX = x
        s.lastT = c
        s.speedX = 0
        return
      }
      if (!s.owned) return
      if (phase === 1) {
        const dx = (x - s.pressX) / k
        const dt = c - s.lastT
        if (dt > 0.004) {
          const v = (x - s.lastX) / k / dt
          s.speedX = s.speedX * 0.3 + v * 0.7
          s.lastX = x
          s.lastT = c
        }
        if (still) return
        if (!s.dragging && Math.abs(dx) > 6) {
          s.dragging = true
          s.touch = beginTouch(s.touch, c, autoPlay)
          wake()
        }
        if (s.dragging) s.touch = dragTouch(s.touch, c, dx)
        return
      }
      s.owned = false
      if (phase === 3) {
        if (!s.dragging) return
        s.dragging = false
        s.touch = endTouch(s.touch, c, 0)
        return
      }
      const dx = (x - s.pressX) / k
      if (still) {
        s.touch = fadeSwipe(s.touch, c, dx)
        wake()
        return
      }
      if (!s.dragging) return
      s.dragging = false
      s.touch = endTouch(s.touch, c, s.speedX)
    },
    [k, ctaTop, still, autoPlay],
  )

  // Every frame: advance the clock while awake, then send the scene.
  useEffect(() => {
    const s = state.current
    const values: number[] = new Array(8).fill(0)
    let frame = 0
    const tick = (timestamp: number) => {
      const dt = s.last < 0 ? 0 : (timestamp - s.last) / 1000
      s.last = timestamp
      if (pinAt !== undefined) s.clock = pinAt
      else if (!s.asleep) s.clock += dt
      const c = s.clock
      const result = takeHaptic(s.touch, c)
      if (result.fire) {
        s.touch = result.next
        haptic.light()
      }
      if (!s.asleep) {
        const scene = still ? fadeScene(s.touch, c) : touchScene(s.touch, c, autoPlay)
        values[0] = scene.from
        values[1] = scene.fromAge
        values[2] = scene.to
        values[3] = scene.toAge
        values[4] = scene.reveal
        values[5] = scene.dir
        values[6] = scene.fade
        values[7] = still ? 0 : mod(c, LOOP)
        wipeRef.current?.setScene(values)
        const t = s.touch
        // Without the loop, stop once the page rests, like the React Native frame callback.
        if ((!autoPlay || still || pinAt !== undefined) && !t.touching && c > restsAfter(t) + 0.1 && !fading(t, c)) s.asleep = true
      }
      frame = requestAnimationFrame(tick)
    }
    frame = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(frame)
  }, [still, autoPlay, pinAt])

  const fill = { position: 'absolute', left: 0, top: 0, right: 0, bottom: 0 } as const
  return (
    <View layout={{ flex: 1 }} style={{ background: '#6E22A8' }}>
      <PickleWipeView ref={(v: NativePickleWipeView | null) => void (wipeRef.current = v)} layout={fill} />
      <TouchView
        ref={(v: NativeTouchView | null) => void (touchRef.current = v)}
        layout={fill}
        onTouch={onTouch}
        accessibilityText="jarful pickles. Mango Mixed Pickle, Lime Chilli Pickle, Garlic Whole Clove Pickle and the Trio tasting box."
        accessibilityHintText="Swipe to wipe to the next flavour"
      />
    </View>
  )
}
