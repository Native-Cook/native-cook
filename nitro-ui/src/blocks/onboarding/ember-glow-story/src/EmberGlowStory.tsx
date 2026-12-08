import { useEffect, useMemo, useRef } from 'react'
import { Text, View, type ViewRef, type ViewSpec } from 'nitro-ui-renderer'
import {
  EmberGlowView,
  TextMetrics,
  TouchView,
  WordView,
  type NativeEmberGlowView,
  type NativeTouchView,
  type NativeWordView,
} from 'app-emberfx'
import icons from './assets/icons.ttf'
import { haptic } from './haptics'
import {
  AUTO_TAPS,
  FLOODED,
  FORWARD,
  LOOP,
  PRESS_FOR,
  type Press,
  RETURN,
  type Scene,
  USER_HOLD,
  WHOLE,
  amberAt,
  blockPose,
  glowPose,
  hotAt,
  pressAt,
  smooth,
  wordAtRest,
  wordPose,
} from './motion'

export type EmberGlyph = 'clock' | 'bolt' | 'figure' | 'calendar'

export type EmberWord = {
  /** A word, or a glyph drawn at the height of a capital letter. */
  text?: string
  glyph?: EmberGlyph
  /** A key word lights up; the number is its turn among the key words of its page. */
  key?: number
  /** It was lit on the page before, which this page continues. */
  was?: boolean
  italic?: boolean
  /** No space before it. */
  glue?: boolean
}

export type EmberPage = {
  /** The sentence, line by line: the lines are fixed, nothing wraps. */
  lines: EmberWord[][]
  /** Which of `glows` lights the page. */
  glow: number
  /** A streak of amber in the hot spot. */
  amber?: boolean
  /** How many words at the start are the page before, kept on screen. */
  keeps?: number
}

export type EmberGlow = {
  /** The tint from where it starts down to the bottom edge, and where each colour sits (0 top, 1 bottom). */
  tint: string[]
  stops: number[]
  /** The hot spot at the bottom edge: its middle, its rim, and its radii. */
  hot: [string, string]
  size: [number, number]
  /** Plain words under this light. */
  mute: string
}

type Props = {
  width: number
  height: number
  /** The distance from the bottom of the screen to the bottom of the button's safe area. */
  bottomInset: number
  /** Without motion nothing moves but the pages and the light under a finger. */
  still: boolean
  pages?: EmberPage[]
  glows?: EmberGlow[]
  nextLabel?: string
  doneLabel?: string
  /** Goes through the pages by itself every LOOP seconds. */
  autoPlay?: boolean
  onPageChange?: (page: number) => void
  /** Called when the last page's button is pressed. */
  onDone?: () => void
  /** Holds the loop that plays by itself still at this many seconds, for comparing frames. */
  pinAt?: number
}

const word = (text: string, key?: number): EmberWord => ({ text, key })
const glyph = (name: EmberGlyph, key?: number): EmberWord => ({ glyph: name, key })

const PAGES: EmberPage[] = [
  {
    glow: 0,
    lines: [[word('Industrial')], [word('revolution'), word('made')], [word('us'), word('plan'), word('around')], [word('the'), glyph('clock', 0), word('clock', 0)]],
  },
  {
    glow: 1,
    lines: [
      [word('But'), word('every'), word('person')],
      [word('has'), word('their'), word('own')],
      [word('unique'), glyph('bolt', 0), word('energy', 0)],
      [word('rhythm', 1)],
    ],
  },
  {
    glow: 1,
    amber: true,
    keeps: 10,
    lines: [
      [word('But'), word('every'), word('person')],
      [word('has'), word('their'), word('own')],
      [word('unique'), { glyph: 'bolt', was: true }, { text: 'energy', was: true }],
      [{ text: 'rhythm', was: true }, { text: ',', key: 0, glue: true }, word('and', 0), word('it’s', 0)],
      [{ text: 'not', key: 1, italic: true }, { text: 'random', key: 1, italic: true }, word('it’s', 2), word('a', 2)],
      [word('predictable')],
      [word('biology', 3)],
    ],
  },
  {
    glow: 2,
    lines: [
      [word('Unlock'), word('your'), word('full')],
      [word('potential'), word('by'), word('pairing')],
      [word('your'), glyph('figure', 0), word('biology', 0), word('and')],
      [glyph('calendar', 1), word('schedule', 1)],
    ],
  },
]

const BACKGROUND = '#010200'
const GLOWS: EmberGlow[] = [
  { tint: [BACKGROUND, '#0c0706', '#160b0a', '#24130f'], stops: [0.68, 0.8, 0.9, 1], hot: ['#e4ccc4', '#8a5a4c'], size: [150, 46], mute: '#8e8a84' },
  { tint: [BACKGROUND, '#101a06', '#1a3a13', '#264c01', '#3a6a08'], stops: [0.57, 0.65, 0.75, 0.82, 1], hot: ['#9bd12f', '#508131'], size: [210, 120], mute: '#8c936e' },
  { tint: [BACKGROUND, '#2b0d12', '#3c000d', '#510013'], stops: [0.62, 0.7, 0.81, 1], hot: ['#e8621a', '#a3180f'], size: [210, 105], mute: '#9c7f7c' },
]
const AMBER = '#e0a21a'
const AMBER_SIZE = [90, 46] as const
const AMBER_ASIDE = 40
const LIT = '#FFFFFFF2'

// The type is set for a screen 393 points wide and scaled down on a narrower one.
const DESIGN_WIDTH = 393
const MARGIN = 40
const FONT = 30
const LINE = 43
const SPACE = 7.5
const KERN = -0.3
const GLYPH = 26
const HALO = 12
const BUTTON_MARGIN = 28
const BUTTON_HEIGHT = 54
const TEXT_GAP = 38
// The hot spot's middle: this far across the screen, and this share of its height below the edge.
const HOT_ACROSS = 0.6
const HOT_BELOW = 0.15
// How its light falls off from the middle to the rim.
const FALLOFF = [0, 0.3, 0.6, 0.85, 1]
const FALLOFF_LIGHT = [1, 0.7, 0.35, 0.08, 0]
// A finger that moves further than this is not tapping; this far downwards, it is going back.
const SLOP = 12
const BACK_SWIPE = 40

// Material Icons code points, as @expo/vector-icons draws them in the React Native version.
const ICONS: Record<EmberGlyph | 'lock', string> = {
  clock: '',
  bolt: '',
  figure: '',
  calendar: '',
  lock: '',
}

/** A hex colour at an opacity, as `#RRGGBBAA`. */
function fade(hex: string, opacity: number) {
  const alpha = Math.round(Math.min(1, Math.max(0, opacity)) * 255)
  return `${hex}${alpha.toString(16).padStart(2, '0')}`
}

/** The colours of a hot spot from its middle to its rim. */
function falloff(middle: string, rim: string) {
  return FALLOFF_LIGHT.map((light, index) => fade(index < 2 ? middle : rim, light))
}

// --- Layout -------------------------------------------------------------------------------

type PlacedWord = {
  item: EmberWord
  page: number
  /** Its place among the words that are new on its page, or negative for a kept word. */
  order: number
  count: number
  key: number
  was: boolean
  x: number
  width: number
}

type PlacedPage = {
  index: number
  lines: PlacedWord[][]
  rise: number
  handsOver: boolean
  mute: string
  halo: string
  sentence: string
}

const metrics = new TextMetrics()

/** Lays every page's words out on their fixed lines, measuring them in the font they are set in. */
function layout(pages: EmberPage[], glows: EmberGlow[], fit: number): PlacedPage[] {
  return pages.map((page, index) => {
    const keeps = page.keeps ?? 0
    const count = page.lines.reduce((sum, line) => sum + line.length, 0) - keeps
    let seen = 0
    const lines = page.lines.map((line) => {
      let x = 0
      return line.map((item, column): PlacedWord => {
        const place = seen++
        const gap = column === 0 || item.glue ? 0 : SPACE * fit
        const width = item.glyph ? GLYPH * fit : metrics.width(item.text ?? '', FONT * fit, item.italic === true, KERN)
        const placed = { item, page: index, order: place - keeps, count, key: item.key ?? -1, was: item.was === true, x: x + gap, width }
        x += gap + width
        return placed
      })
    })
    const glow = glows[page.glow]
    return {
      index,
      lines,
      // A page that continues the one before starts lower by the lines it adds.
      rise: keeps > 0 && index > 0 ? (page.lines.length - pages[index - 1].lines.length) * LINE * fit : 0,
      handsOver: (pages[index + 1]?.keeps ?? 0) > 0,
      mute: glow.mute,
      halo: glow.hot[0],
      sentence: page.lines.map((line) => line.flatMap((item) => (item.text ? [item.text] : [])).join(' ')).join(' ').replace(/ ,/g, ','),
    }
  })
}

// --- The views each frame moves -----------------------------------------------------------

/** Only crosses into native code when a value changes. */
class Cache {
  private values = new Map<string, number>()
  changed(id: string, value: number) {
    if (this.values.get(id) === value) return false
    this.values.set(id, value)
    return true
  }
}

type WordRefs = { word: NativeWordView | null; wrap: ViewRef | null; lit: ViewSpec | null }

/**
 * A short argument told one sentence a page on black, under a glow that rises from the bottom
 * edge and changes colour with each page. Sentences are written word by word and their key words
 * light up. A tap goes on, a swipe down goes back, and the glow comes under a finger on the button.
 */
export function EmberGlowStory({
  width,
  height,
  bottomInset,
  still,
  pages = PAGES,
  glows = GLOWS,
  nextLabel = 'Next',
  doneLabel = 'Unlock',
  autoPlay = false,
  onPageChange,
  onDone,
  pinAt,
}: Props) {
  const fit = Math.min(1.1, width / DESIGN_WIDTH)
  const last = pages.length - 1
  const buttonBottom = Math.max(bottomInset + 3, 20)
  const buttonTop = height - buttonBottom - BUTTON_HEIGHT
  const placed = useMemo(() => layout(pages, glows, fit), [pages, glows, fit])

  const glowRef = useRef<NativeEmberGlowView | null>(null)
  const touchRef = useRef<NativeTouchView | null>(null)
  const pageRefs = useRef<(ViewRef | null)[]>([])
  const wordRefs = useRef<WordRefs[][]>([])
  const pressedRef = useRef<ViewRef | null>(null)
  const nextRef = useRef<ViewSpec | null>(null)
  const doneRef = useRef<ViewRef | null>(null)
  const lockRef = useRef<ViewRef | null>(null)

  // The story's state. Nothing here re-renders React: each frame reads it and moves the views.
  const state = useRef({
    born: -1,
    /** Seconds since the first frame. */
    now: 0,
    // The story opens as it is just after the last page's flood: the first page, whole.
    scene: { page: 0, from: last, at: -RETURN, how: FLOODED } as Scene,
    press: { down: false, at: -10, x: 0 } as Press,
    // Without motion nothing breathes, so the clock may stop.
    settled: still ? 1 : Infinity,
    start: { x: 0, y: 0 },
    moved: false,
    pinned: -1,
  })
  const callbacks = useRef({ onPageChange, onDone })
  callbacks.current = { onPageChange, onDone }

  // Describe the glow once.
  useEffect(() => {
    const view = glowRef.current
    if (!view) return
    glows.forEach((glow, index) => {
      view.setGlow(index, glow.tint, glow.stops, falloff(glow.hot[0], glow.hot[1]), FALLOFF, glow.size[0], glow.size[1])
    })
    view.setSpot(falloff(AMBER, AMBER), FALLOFF, AMBER_SIZE[0], AMBER_SIZE[1])
  }, [glows])

  const actions = useMemo(() => {
    const s = state.current
    /** Shows a page. Taps, the loop that plays by itself and the return to rest all come through here. */
    const goTo = (page: number, how: number, by: 'tap' | 'auto' | 'rest') => {
      const t = s.now
      s.scene = { page, from: s.scene.page, at: t, how }
      s.settled = still ? t + 3 : Infinity
      touchRef.current && (touchRef.current.accessibilityText = `${placed[page].sentence}. ${page === last ? doneLabel : nextLabel}`)
      if (by === 'tap') haptic.tick()
      callbacks.current.onPageChange?.(page)
      if (how === FLOODED) callbacks.current.onDone?.()
    }
    const advance = (by: 'tap' | 'auto') => {
      const page = s.scene.page
      if (page < last) goTo(page + 1, FORWARD, by)
      else goTo(0, FLOODED, by)
    }
    const back = () => {
      const page = s.scene.page
      if (page > 0) goTo(page - 1, WHOLE, 'tap')
    }
    const rest = () => {
      if (s.scene.page !== 0) goTo(0, WHOLE, 'rest')
    }
    /** Puts a finger on the button at x, or takes it off. */
    const hold = (down: boolean, x: number) => {
      const t = s.now
      if (s.press.down === down) return
      s.press = { down, at: t, x: down ? x : s.press.x }
      if (still) s.settled = Math.max(s.settled, t + 1)
    }
    return { advance, back, rest, hold }
  }, [still, last, placed, nextLabel, doneLabel])

  // The loop that plays by itself, paused for a while after every touch.
  const loop = useRef<{ timers: ReturnType<typeof setTimeout>[]; restart: () => void }>({ timers: [], restart: () => {} })
  useEffect(() => {
    if (!autoPlay) return
    const timers = loop.current.timers
    const clear = () => {
      timers.forEach(clearTimeout)
      timers.length = 0
    }
    const after = (ms: number, run: () => void) => timers.push(setTimeout(run, Math.max(0, ms)))
    const cycle = (origin: number) => {
      for (const at of AUTO_TAPS) {
        after(origin + (at - PRESS_FOR) * 1000 - Date.now(), () => actions.hold(true, width / 2))
        after(origin + at * 1000 - Date.now(), () => {
          actions.hold(false, 0)
          actions.advance('auto')
        })
      }
      after(origin + LOOP * 1000 - Date.now(), () => cycle(origin + LOOP * 1000))
    }
    loop.current.restart = () => {
      clear()
      after(USER_HOLD * 1000, () => {
        // The way back to the first page takes RETURN, and the loop starts from there.
        actions.rest()
        cycle(Date.now() + RETURN * 1000)
      })
    }
    if (pinAt !== undefined) {
      // Replays the loop's touches up to the pinned moment; the clock then stays there.
      const s = state.current
      const events = AUTO_TAPS.flatMap((at) => [
        { at: at - PRESS_FOR, run: () => actions.hold(true, width / 2) },
        { at, run: () => (actions.hold(false, 0), actions.advance('auto')) },
      ])
      for (const event of events) {
        if (event.at > pinAt) break
        s.now = event.at
        event.run()
      }
      s.now = pinAt
      s.pinned = pinAt
      return clear
    }
    cycle(Date.now())
    return clear
  }, [autoPlay, actions, width, pinAt])

  const onTouch = useMemo(
    () => (phase: number, x: number, y: number) => {
      const s = state.current
      if (phase === 4) {
        loop.current.restart()
        actions.advance('tap')
        return
      }
      if (phase === 0) {
        s.start = { x, y }
        s.moved = false
        loop.current.restart()
        const onButton = y >= buttonTop && y <= buttonTop + BUTTON_HEIGHT && x >= BUTTON_MARGIN && x <= width - BUTTON_MARGIN
        if (onButton) actions.hold(true, x)
        return
      }
      if (phase === 1) {
        if (s.moved || Math.hypot(x - s.start.x, y - s.start.y) <= SLOP) return
        s.moved = true
        actions.hold(false, 0)
        return
      }
      actions.hold(false, 0)
      if (phase === 3) return
      const dx = x - s.start.x
      const dy = y - s.start.y
      if (!s.moved) actions.advance('tap')
      else if (dy > BACK_SWIPE && dy > Math.abs(dx)) actions.back()
    },
    [actions, buttonTop, width],
  )

  // Every frame: the time since the first frame, then every pose from it.
  useEffect(() => {
    const s = state.current
    const cache = new Cache()
    const glowOf = pages.map((page) => page.glow)
    const amberOf = pages.map((page) => page.amber === true)
    const pose: number[] = new Array(glows.length * 5 + 3).fill(0)
    let frame = 0

    const set = (id: string, value: number, apply: () => void) => {
      if (cache.changed(id, value)) apply()
    }

    const tick = (timestamp: number) => {
      if (s.born < 0) s.born = timestamp
      s.now = s.pinned >= 0 ? s.pinned : (timestamp - s.born) / 1000
      const t = Math.min(s.now, s.settled)
      const here = s.scene

      // The glow.
      const hot = hotAt(width * HOT_ACROSS, s.press, t, still)
      for (let color = 0; color < glows.length; color++) {
        const g = glowPose(color, glowOf[here.page], glowOf[here.from], here, t, still)
        pose[color * 5] = g.opacity
        pose[color * 5 + 1] = g.lift
        pose[color * 5 + 2] = g.stretch
        pose[color * 5 + 3] = hot.light
        pose[color * 5 + 4] = hot.x
      }
      const s0 = glows.length * 5
      const lift = glowPose(glowOf[here.page], glowOf[here.page], glowOf[here.from], here, t, still).lift
      pose[s0] = amberAt(amberOf[here.page], amberOf[here.from], here, t) * hotAt(0, s.press, t, still).light
      pose[s0 + 1] = hot.x + AMBER_ASIDE
      pose[s0 + 2] = height + AMBER_SIZE[1] * HOT_BELOW - lift
      glowRef.current?.setPose(pose)

      // The pages and their words.
      for (const page of placed) {
        const p = blockPose(page.index, here.from === page.index - 1 ? page.rise : 0, page.handsOver && here.page === page.index + 1, here, t, still)
        const view = pageRefs.current[page.index]
        if (!view) continue
        set(`p${page.index}o`, p.opacity, () => (view.opacity = p.opacity))
        set(`p${page.index}y`, p.y, () => view.setTranslation(0, p.y, 0))
        if (p.opacity <= 0) continue
        page.lines.forEach((line, row) =>
          line.forEach((w, column) => {
            const refs = wordRefs.current[page.index]?.[row * 100 + column]
            if (!refs) return
            const wp = here.page === page.index ? wordPose(w.order, w.count, w.key, w.was, here, t, still) : wordAtRest(w.key)
            const id = `w${page.index}.${row}.${column}`
            const wrap = refs.wrap
            if (wrap) {
              set(`${id}o`, wp.opacity, () => (wrap.opacity = wp.opacity))
              set(`${id}y`, wp.y, () => wrap.setTranslation(0, wp.y, 0))
              if (w.item.glyph) set(`${id}s`, wp.pop, () => wrap.setScale(wp.pop, wp.pop, 1))
            }
            const word = refs.word
            if (word) {
              set(`${id}l`, wp.lit, () => (word.lit = wp.lit))
              set(`${id}f`, wp.flash, () => (word.flash = wp.flash))
            }
            const lit = refs.lit
            if (lit) set(`${id}l`, wp.lit, () => (lit.opacity = wp.lit))
          }),
        )
      }

      // The button.
      const pressed = pressAt(s.press, t)
      const e = t - here.at
      // The last page's label takes the place of the others'.
      const doneShown = here.page === last ? smooth(e, 0.2, 0.5) : here.from === last ? 1 - smooth(e, 0, 0.25) : 0
      const lockScale = still ? 1 : 0.6 + 0.4 * doneShown
      set('pressed', pressed, () => pressedRef.current && (pressedRef.current.opacity = pressed))
      set('next', doneShown, () => {
        if (nextRef.current) nextRef.current.opacity = 1 - doneShown
        if (doneRef.current) doneRef.current.opacity = doneShown
      })
      set('lock', lockScale, () => lockRef.current?.setScale(lockScale, lockScale, 1))

      frame = requestAnimationFrame(tick)
    }
    frame = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(frame)
  }, [placed, pages, glows, width, height, still, last])

  const fill = { position: 'absolute', left: 0, top: 0, right: 0, bottom: 0 } as const
  const textBottom = buttonBottom + BUTTON_HEIGHT + TEXT_GAP

  return (
    <View layout={{ flex: 1, overflow: 'hidden' }} style={{ background: BACKGROUND }}>
      <EmberGlowView ref={glowRef} layout={fill} isUserInteractionEnabled={false} />

      {placed.map((page) => {
        wordRefs.current[page.index] ??= []
        const refs = wordRefs.current[page.index]
        return (
          <View
            key={page.index}
            ref={(view: ViewRef | null) => {
              pageRefs.current[page.index] = view
            }}
            layout={{ position: 'absolute', left: MARGIN * fit, bottom: textBottom }}
            style={{ opacity: page.index === 0 ? 1 : 0 }}
            isUserInteractionEnabled={false}
          >
            {page.lines.map((line, row) => (
              <View key={row} layout={{ flexDirection: 'row', alignItems: 'center', height: LINE * fit }}>
                {line.map((w, column) => {
                  const slot = row * 100 + column
                  refs[slot] ??= { word: null, wrap: null, lit: null }
                  const r = refs[slot]
                  const gap = column === 0 || w.item.glue ? 0 : SPACE * fit
                  const lights = w.key >= 0 || w.was
                  if (w.item.glyph) {
                    const size = GLYPH * fit
                    const glyphText = { position: 'absolute', left: 0, top: 0, width: size, height: size } as const
                    return (
                      <View key={column} ref={(v: ViewRef | null) => void (r.wrap = v)} layout={{ marginLeft: gap, width: size, height: size }}>
                        <Text layout={glyphText} font={icons} fontSize={size} lineHeight={size} textAlign="center" color={page.mute} numberOfLines={1}>
                          {ICONS[w.item.glyph]}
                        </Text>
                        {lights ? (
                          <Text
                            ref={(v: ViewSpec | null) => void (r.lit = v)}
                            layout={glyphText}
                            style={{ opacity: 0 }}
                            font={icons}
                            fontSize={size}
                            lineHeight={size}
                            textAlign="center"
                            color={LIT}
                            numberOfLines={1}
                          >
                            {ICONS[w.item.glyph]}
                          </Text>
                        ) : null}
                      </View>
                    )
                  }
                  return (
                    <View key={column} ref={(v: ViewRef | null) => void (r.wrap = v)} layout={{ marginLeft: gap, width: w.width, height: LINE * fit }}>
                      <WordView
                        ref={(v: NativeWordView | null) => void (r.word = v)}
                        layout={{ width: w.width, height: LINE * fit }}
                        text={w.item.text ?? ''}
                        fontSize={FONT * fit}
                        italic={w.item.italic === true}
                        kern={KERN}
                        color={page.mute}
                        litColor={LIT}
                        haloColor={w.key >= 0 ? page.halo : '#00000000'}
                        haloRadius={w.key >= 0 ? HALO : 0}
                      />
                    </View>
                  )
                })}
              </View>
            ))}
          </View>
        )
      })}

      <View
        layout={{
          position: 'absolute',
          left: BUTTON_MARGIN,
          right: BUTTON_MARGIN,
          bottom: buttonBottom,
          height: BUTTON_HEIGHT,
          alignItems: 'center',
          justifyContent: 'center',
          overflow: 'hidden',
        }}
        style={{ cornerRadius: BUTTON_HEIGHT / 2, background: '#FFFFFF0F' }}
        isUserInteractionEnabled={false}
      >
        <View ref={pressedRef} layout={fill} style={{ background: '#FFFFFF16', opacity: 0 }} />
        <Text ref={(v: ViewSpec | null) => void (nextRef.current = v)} color="#FFFFFF" fontSize={16} lineHeight={20} fontWeight="semibold" numberOfLines={1}>
          {nextLabel}
        </Text>
        <View ref={doneRef} layout={{ position: 'absolute', flexDirection: 'row', alignItems: 'center', gap: 6 }} style={{ opacity: 0 }}>
          <View ref={lockRef} layout={{ width: 18, height: 18 }}>
            <Text layout={{ width: 18, height: 18 }} font={icons} fontSize={18} lineHeight={18} textAlign="center" color="#FFFFFF" numberOfLines={1}>
              {ICONS.lock}
            </Text>
          </View>
          <Text color="#FFFFFF" fontSize={16} lineHeight={20} fontWeight="semibold" numberOfLines={1}>
            {doneLabel}
          </Text>
        </View>
      </View>

      <TouchView ref={touchRef} layout={fill} onTouch={onTouch} accessibilityText={`${placed[0].sentence}. ${nextLabel}`} />
    </View>
  )
}
