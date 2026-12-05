import { useCallback, useEffect, useRef, useState } from 'react'
import { Appearance, View, useSafeAreaInsets } from 'nitro-ui-renderer'
import { FpsView, MagicView, PotionView, type NativeFpsView, type NativeMagicView } from 'app-stagefx'
import { haptic } from './haptics'
import { Chapter } from './Chapter'
import { Inventory, sortPotions } from './Inventory'
import { PotionsModal } from './PotionsModal'
import { chapterLayout, inventoryLayout } from './layout'
import { useAnimateLayout } from './motion'
import { potionById, potions, preparePotions } from './potions'
import { rpg, useScreenFrame, type Rect } from './rpg'

// RPG UI. Bottles and game icons are our own
// Blender renders; liquid, light, notches and the XP bar are drawn live with tgfx.
export function App() {
  const [ready, setReady] = useState(false)
  useEffect(() => {
    Appearance.setColorScheme('dark')
    preparePotions().then(
      () => setReady(true),
      () => setReady(true),
    )
  }, [])
  return ready ? <Game /> : <View layout={{ flex: 1 }} style={{ background: rpg.sky }} />
}

type Modal = { startId: string | null; mode: 'slot' | 'cards' }

function Game() {
  const { width: W, height: H } = useScreenFrame()
  const insets = useSafeAreaInsets()
  const top = insets.top || 59,
    bottom = insets.bottom || 34
  const animate = useAnimateLayout()

  const [pushed, setPushed] = useState(false)
  const [inventoryMounted, setInventoryMounted] = useState(false)
  const [sorted, setSorted] = useState(false)
  const [equipped, setEquipped] = useState<string | null>('life')
  const [lifted, setLifted] = useState<string | null>(null)
  const [modal, setModal] = useState<Modal | null>(null)
  const [slotArrival, setSlotArrival] = useState(0)
  const [cardArrival, setCardArrival] = useState<{ id: string; n: number } | null>(null)
  const fx = useRef<NativeMagicView | null>(null)

  const openInventory = useCallback(() => {
    setInventoryMounted(true)
    requestAnimationFrame(() => animate(() => setPushed(true), 'smooth'))
  }, [animate])
  const closeInventory = useCallback(() => {
    animate(() => setPushed(false), 'smooth')
    setTimeout(() => setInventoryMounted(false), 560)
  }, [animate])

  const openModal = (startId: string | null, mode: Modal['mode']) => {
    if (modal) return
    setLifted(startId)
    setModal({ startId, mode })
  }

  // Where a potion's bottle sits on the screen under the modal, in screen points.
  const rectFor = (id: string): Rect | null => {
    if (modal?.mode === 'cards') {
      const I = inventoryLayout(W, top)
      const i = sortPotions(sorted).findIndex((p) => p.id === id)
      if (i < 0) return null
      const c = I.card(i),
        b = I.bottleIn(c)
      return { left: c.left + b.left, top: c.top + b.top, width: b.width, height: b.height }
    }
    return chapterLayout(W, H, top, bottom).bottle
  }

  return (
    <View layout={{ position: 'absolute', left: 0, top: 0, width: W, height: H }} style={{ background: rpg.abyss }}>
      <View
        layout={{ position: 'absolute', left: pushed ? -W * 0.28 : 0, top: 0, width: W, height: H }}
        style={{ opacity: pushed ? 0.4 : 1 }}
        isUserInteractionEnabled={!modal && !pushed}
      >
        <Chapter
          W={W}
          H={H}
          top={top}
          bottom={bottom}
          active={!pushed && !modal}
          equipped={equipped}
          lifted={lifted}
          arrival={slotArrival}
          onOpenPotions={() => openModal(equipped, 'slot')}
          onOpenInventory={openInventory}
        />
      </View>
      {inventoryMounted && (
        <View
          layout={{ position: 'absolute', left: pushed ? 0 : W, top: 0, width: W, height: H }}
          style={{ boxShadow: [{ offsetX: -12, offsetY: 0, blurRadius: 30, color: '#00000088' }] }}
          isUserInteractionEnabled={!modal}
        >
          <Inventory
            W={W}
            H={H}
            top={top}
            active={pushed && !modal}
            sorted={sorted}
            equipped={equipped}
            lifted={lifted}
            arrival={cardArrival}
            onSort={setSorted}
            onBack={closeInventory}
            onOpen={(id) => openModal(id, 'cards')}
          />
        </View>
      )}
      {modal && (
        <PotionsModal
          W={W}
          H={H}
          top={top}
          startId={modal.startId}
          equipped={equipped}
          mode={modal.mode}
          rectFor={rectFor}
          onLift={setLifted}
          onCommit={setEquipped}
          onClosed={(landed) => {
            // The bottle touches down: a shockwave in its own colour where it lands.
            const dest = landed ? rectFor(landed) : null
            if (landed && dest && fx.current) {
              fx.current.tint = potionById(landed).tint
              fx.current.burstAt(dest.left + dest.width / 2, dest.top + dest.height * 0.6, modal.mode === 'slot' ? 0.6 : 0.5)
              haptic.land()
            }
            setModal(null)
            setLifted(null)
            if (!landed) return
            if (modal.mode === 'slot') setSlotArrival((n) => n + 1)
            else setCardArrival((a) => ({ id: landed, n: (a?.n ?? 0) + 1 }))
          }}
        />
      )}
      <MagicView ref={(r: NativeMagicView | null) => { fx.current = r }} layout={{ position: 'absolute', left: 0, top: 0, width: W, height: H }} intensity={0} />
      <Prewarm />
      {SHOW_FPS && <PerfHud rect={hudRect(W, H, top, bottom)} />}
    </View>
  )
}

// Uploads every bottle's mipmapped textures to the GPU once the entrance has settled, one
// kind per frame-ish, so the first trip to the inventory does not stall on them.
function Prewarm() {
  const [count, setCount] = useState(0)
  useEffect(() => {
    const timers = potions.map((_, i) => setTimeout(() => setCount(i + 1), 1600 + i * 180))
    const done = setTimeout(() => setCount(-1), 1600 + potions.length * 180 + 400)
    return () => {
      timers.forEach(clearTimeout)
      clearTimeout(done)
    }
  }, [])
  if (count <= 0) return null
  return (
    <>
      {potions.slice(0, count).map((p) => (
        <PotionView
          key={p.id}
          layout={{ position: 'absolute', left: -120, top: 0, width: 60, height: 72 }}
          kind={p.bottle}
          tint={p.tint}
          level={0.5}
          glow={0}
          animating={false}
        />
      ))}
    </>
  )
}

// The frame-rate HUD is off for the showcase; flip this to measure.
const SHOW_FPS = false

// Bottom right, in the gap between the equip slots and the tab bar.
const hudRect = (W: number, H: number, top: number, bottom: number): Rect => {
  const L = chapterLayout(W, H, top, bottom)
  const slots = L.slotRect(2)
  return { left: W - 128 - 12, top: slots.top + slots.height + 10, width: 128, height: 24 }
}

// Frame-rate HUD. The UI rate is measured natively on its own display link; the JS rate
// is counted here with requestAnimationFrame and handed over twice a second through the
// ref, so the readout never re-renders React.
function PerfHud({ rect }: { rect: Rect }) {
  const hud = useRef<NativeFpsView | null>(null)
  useEffect(() => {
    let frame = 0,
      frames = 0,
      start = performance.now()
    const tick = () => {
      frames++
      const now = performance.now()
      if (now - start >= 500) {
        if (hud.current) hud.current.jsFps = (frames * 1000) / (now - start)
        frames = 0
        start = now
      }
      frame = requestAnimationFrame(tick)
    }
    frame = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(frame)
  }, [])
  return (
    <FpsView
      ref={(r: NativeFpsView | null) => {
        hud.current = r
      }}
      layout={{ position: 'absolute', ...rect }}
    />
  )
}
