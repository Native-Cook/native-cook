import { describe, expect, test } from 'bun:test'
import { chooseBallOrder } from '../src/chooseBallOrder'
import { getBall } from '../src/ballCatalog'
import { ballFacts, groundFromBall } from '../src/ballEditorial'
import { cyclicDelta, GestureRace, panPosition, panTarget, pickerSourceBoundarySize, PressFeedback, Spring, TILT_HOME_SPRING, tiltPosition, wrapIndex } from '../src/motion'

describe('canonical picker motion', () => {
  test('26 slots form a continuous belt, starting on Dusk at slot 3', () => {
    const order = chooseBallOrder()
    expect(new Set(order).size).toBe(26)
    expect(order[3]).toBe('dusk')
    expect(wrapIndex(-1, 26)).toBe(25)
    expect(wrapIndex(104, 26)).toBe(0)
    expect(cyclicDelta(25, 0, 26)).toBe(-1)
    expect(cyclicDelta(0, 25, 26)).toBe(1)
    expect(cyclicDelta(13, 0, 26)).toBe(-13)
  })
  test('one swipe resists past one slot and projects at most one slot', () => {
    expect(panPosition(3, 3, -64)).toBe(3.5)
    expect(panPosition(3, 3, 128)).toBe(2)
    expect(panPosition(3, 3, -10000)).toBeLessThan(4 + 1 / 6)
    expect(panPosition(3, 3, 10000)).toBeGreaterThan(2 - 1 / 6)
    expect(panTarget(3.2, 3, -5000)).toBe(4)
    expect(panTarget(2.8, 3, 5000)).toBe(2)
    expect(panTarget(3.05, 3, -400)).toBe(4)
  })
  test('camera tilt is symmetric and resists beyond 190pt', () => {
    expect(tiltPosition(190)).toBe(1)
    expect(tiltPosition(-190)).toBe(-1)
    expect(tiltPosition(380)).toBeCloseTo(1 + 1 / 3.6, 10)
    expect(tiltPosition(100000)).toBeLessThan(1 + 1 / 2.6)
  })
  test('a dropped frame advances the same spring time as small frames', () => {
    const smooth = new Spring(3), stalled = new Spring(3)
    smooth.to(4); stalled.to(4)
    for (let i = 0; i < 60; i++) smooth.advance(1 / 120)
    stalled.advance(0.5)
    expect(stalled.value).toBeCloseTo(smooth.value, 10)
    expect(stalled.velocity).toBeCloseTo(smooth.velocity, 10)
    stalled.advance(5)
    expect(stalled.value).toBe(4)
    expect(stalled.active).toBe(false)
  })
  test('springs can be interrupted and restarted without a stale target', () => {
    const spring = new Spring(0, TILT_HOME_SPRING)
    spring.set(0.8); spring.to(0); spring.advance(0.1)
    spring.set(-0.5)
    expect(spring.advance(1)).toBe(-0.5)
    spring.to(0); spring.advance(3)
    expect(spring.value).toBe(0)
  })
  test('press feedback retargets continuously and returns after 160ms', () => {
    const press = new PressFeedback()
    press.set(true, 100)
    const half = press.at(150)
    expect(half).toBeCloseTo(0.875)
    press.set(false, 150)
    expect(press.at(150)).toBe(half)
    expect(press.at(310)).toBe(0)
  })
  test('layout and editorial values stay aligned with RN', () => {
    expect(pickerSourceBoundarySize(393, false)).toBeCloseTo(416.58)
    expect(pickerSourceBoundarySize(320, true)).toBeCloseTo(291.712)
    expect(pickerSourceBoundarySize(700, false)).toBe(460)
    const dusk = getBall('dusk')
    expect(ballFacts(dusk, 'Shines in dark caves and at night.')).toEqual(['×3 CATCH', 'SITUATIONAL', 'NIGHT'])
    expect(groundFromBall(dusk.fx.aura)).toBe('#122a17')
  })
})

 test('gesture gates retain failure and give pan first claim on a diagonal sample', () => {
   const race = new GestureRace()
   race.begin(true)
   expect(race.update(11, 20)).toBe('pan')
   expect(race.update(0, 100)).toBe('pan')
   race.begin(true)
   expect(race.update(0, 30)).toBe('tilt')
   race.begin(false)
   expect(race.update(0, 30)).toBe('failed')
   expect(race.update(20, 0)).toBe('failed')
   race.begin(true)
   expect(race.update(40, 40)).toBe('failed')
 })
