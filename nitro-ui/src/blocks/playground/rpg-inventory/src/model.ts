import { MMKV } from 'nitro-mmkv'
export const venue = 'Riverside Arena',
  title = 'The Violet Tour',
  date = 'Sat, May 17, 2025',
  time = '8:00 PM'
export const sections = ['D', 'B', 'A', 'C', 'E'] as const
export type Section = (typeof sections)[number]
export type Seat = { section: Section; row: number; n: number }
export type Pass = Seat & { id: string; name: string }
export const keyOf = (s: Seat) => s.section + '-' + s.row + '-' + s.n
export const price = (s: Seat) => (s.section === 'A' ? 89 : 69)
export const money = (n: number) => '$' + n.toFixed(2)
export const samplePair: Seat[] = [12, 13].map((n) => ({
  section: 'A',
  row: 4,
  n,
}))
export function sold(s: Seat) {
  return (
    (s.n * 5 + s.row * 3 + s.section.charCodeAt(0)) % 11 === 0 &&
    !samplePair.some((p) => keyOf(p) === keyOf(s))
  )
}
const store = new MMKV({ id: 'tixora-demo' })
export const getPasses = (): Pass[] =>
  JSON.parse(store.getString('passes') ?? '[]')
export const savePasses = (passes: Pass[]) =>
  store.set('passes', JSON.stringify(passes))
export const getFavorite = () => store.getBoolean('favorite') ?? false
export const saveFavorite = (v: boolean) => store.set('favorite', v)
export function seatSummary(seats: Seat[]) {
  if (!seats.length) return 'Choose your seats'
  const first = seats[0]
  if (seats.every((s) => s.section === first.section && s.row === first.row)) {
    const nums = seats.map((s) => s.n).sort((a, b) => a - b)
    const range =
      nums.length > 1 && nums.every((v, i) => v === nums[0] + i)
        ? nums[0] + '–' + nums[nums.length - 1]
        : nums.join(', ')
    return (
      'Section ' +
      first.section +
      '   ·   Row ' +
      first.row +
      '   ·   ' +
      (nums.length === 1 ? 'Seat ' : 'Seats ') +
      range
    )
  }
  return seats.map((s) => keyOf(s)).join('   ·   ')
}
