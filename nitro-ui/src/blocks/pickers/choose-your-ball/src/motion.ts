export const ITEM_STRIDE = 128
export const PAN_REACH = 1
export const PAN_RESIST = 6
export const FLING_PROJECTION_S = 0.18
export const SNAP_SPRING = { damping: 18, mass: 1, stiffness: 130 }
export const TILT_HOME_SPRING = { damping: 17, mass: 0.9, stiffness: 150 }
export const TURN_PER_SLOT = Math.PI * 2
export const PICKER_BALL_CENTER_FRACTION = 0.47

export function wrapIndex(slot: number, total: number) {
  return total > 0 ? ((slot % total) + total) % total : 0
}

export function cyclicDelta(index: number, offset: number, total: number) {
  const delta = wrapIndex(index - offset, total)
  return delta >= total / 2 ? delta - total : delta
}

export function pickerSourceBoundarySize(width: number, compact: boolean) {
  return Math.min(460, width * 1.06) * (compact ? 0.86 : 1)
}

export function panPosition(start: number, home: number, translation: number) {
  const drift = start - translation / ITEM_STRIDE - home
  const over = Math.abs(drift) - PAN_REACH
  return home + (over <= 0 ? drift : Math.sign(drift) * (PAN_REACH + over / (1 + over * PAN_RESIST)))
}

export function panTarget(offset: number, home: number, velocity: number) {
  const projected = offset - velocity / ITEM_STRIDE * FLING_PROJECTION_S
  return Math.round(Math.max(home - PAN_REACH, Math.min(home + PAN_REACH, projected)))
}

export function tiltPosition(translation: number) {
  const reach = translation / 190
  const over = Math.abs(reach) - 1
  return over <= 0 ? reach : Math.sign(reach) * (1 + over / (1 + over * 2.6))
}

// Closed-form damped spring: a long frame advances the full elapsed time.
export class Spring {
  value: number
  velocity = 0
  target: number
  active = false

  constructor(value: number, readonly config = SNAP_SPRING) {
    this.value = this.target = value
  }

  set(value: number) {
    this.value = value
    this.active = false
    this.velocity = 0
  }

  to(target: number) {
    this.target = target
    this.velocity = 0
    this.active = true
  }

  advance(dt: number) {
    if (!this.active || dt <= 0) return this.value
    const { damping, mass, stiffness } = this.config
    const decay = damping / (2 * mass)
    const frequency = Math.sqrt(stiffness / mass - decay * decay)
    const x = this.value - this.target
    const b = (this.velocity + decay * x) / frequency
    const angle = frequency * dt
    const envelope = Math.exp(-decay * dt)
    this.value = this.target + envelope * (x * Math.cos(angle) + b * Math.sin(angle))
    this.velocity = envelope * ((b * frequency - decay * x) * Math.cos(angle) - (x * frequency + decay * b) * Math.sin(angle))
    if (Math.abs(this.value - this.target) < 0.001 && Math.abs(this.velocity) < 0.001) {
      this.value = this.target
      this.velocity = 0
      this.active = false
    }
    return this.value
  }
}

export class PressFeedback {
  value = 0
  private from = 0
  private to = 0
  private began = 0
  private duration = 100

  set(pressed: boolean, now: number) {
    this.from = this.at(now)
    this.to = pressed ? 1 : 0
    this.began = now
    this.duration = pressed ? 100 : 160
  }

  at(now: number) {
    const t = Math.max(0, Math.min(1, (now - this.began) / this.duration))
    return this.value = this.from + (this.to - this.from) * (1 - (1 - t) ** 3)
  }
}

export class GestureRace {
  private pan: 'possible' | 'failed' = 'possible'
  private tilt: 'possible' | 'failed' = 'possible'
  mode: 'pending' | 'pan' | 'tilt' | 'failed' = 'pending'

  begin(tiltEnabled: boolean) {
    this.pan = 'possible'
    this.tilt = tiltEnabled ? 'possible' : 'failed'
    this.mode = 'pending'
  }

  update(dx: number, dy: number) {
    if (this.mode !== 'pending') return this.mode
    if (this.pan === 'possible') {
      if (Math.abs(dy) > 28) this.pan = 'failed'
      else if (Math.abs(dx) > 10) return this.mode = 'pan'
    }
    if (this.tilt === 'possible') {
      if (Math.abs(dx) > 28) this.tilt = 'failed'
      else if (Math.abs(dy) > 10) return this.mode = 'tilt'
    }
    if (this.pan === 'failed' && this.tilt === 'failed') this.mode = 'failed'
    return this.mode
  }
}
