import { useMemo, useRef, type ReactNode } from 'react'
import {
  View,
  Text,
  Image,
  TapGestureRecognizer,
  type ViewProps,
  type ViewRef,
  type TextProps,
} from 'nitro-ui-renderer'
import { reduceMotion } from './motion'
import glyphs from './assets/icons.ttf'
import regularFace from './assets/display-450.ttf'
import boldFace from './assets/display-700.ttf'
import { icons } from './icons'
export const faces = { regular: regularFace, bold: boldFace }
export const ink = '#15111B',
  violet = '#7624CE',
  paper = '#F4EFF8',
  night = '#211D2B',
  muted = '#655B72'
export type Layout = NonNullable<ViewProps['layout']>
export const row: Layout = { flexDirection: 'row', alignItems: 'center' }
export const center: Layout = { alignItems: 'center', justifyContent: 'center' }
export const fill: Layout = {
  position: 'absolute',
  left: 0,
  right: 0,
  top: 0,
  bottom: 0,
}
export const gradient = (colors: string[], locations?: number[]) => ({
  type: 'linear-gradient' as const,
  colors,
  locations,
})
export const accent = {
  ...gradient(['#A74AE9', '#7D27CE', '#58169E'], [0, 0.48, 1]),
  start: { x: 0.15, y: 0 },
  end: { x: 0.85, y: 1 },
}
export const softShadow = [
  { offsetX: 0, offsetY: 3, blurRadius: 9, color: '#29133926' },
]
export function Label({
  children,
  size = 16,
  color = ink,
  bold = false,
  layout,
  align,
  lines,
}: {
  children: string
  size?: number
  color?: string
  bold?: boolean
  layout?: Layout
  align?: TextProps['textAlign']
  lines?: number
}) {
  return (
    <Text
      fontSize={size}
      font={bold ? boldFace : regularFace}
      color={color}
      layout={layout}
      textAlign={align}
      numberOfLines={lines}
    >
      {children}
    </Text>
  )
}
export type IconName = keyof typeof icons
export function Icon({
  name,
  size = 20,
  color = ink,
}: {
  name: IconName
  size?: number
  color?: string
}) {
  return (
    <Text font={glyphs} color={color} fontSize={size} textAlign="center">
      {icons[name]}
    </Text>
  )
}
export function Action({
  children,
  onPress,
  layout,
  style,
  disabled = false,
}: {
  children: ReactNode
  onPress: () => void
  layout?: Layout
  style?: ViewProps['style']
  disabled?: boolean
}) {
  const ref = useRef<ViewRef>(null)
  const fn = useRef(onPress)
  fn.current = onPress
  const gestures = useMemo(() => {
    const tap = new TapGestureRecognizer()
    tap.onTap = () => {
      const v = ref.current
      if (v && !reduceMotion()) {
        v.setScale(0.965, 0.965, 1)
        v.animateSpring(0.22, 0.84, () => v.setScale(1, 1, 1)).startAnimation()
      }
      fn.current()
    }
    return [tap]
  }, [])
  return (
    <View
      ref={ref}
      layout={layout}
      style={style}
      gestureRecognizers={disabled ? undefined : gestures}
    >
      {children}
    </View>
  )
}
export function IconAction({
  name,
  onPress,
  color = ink,
}: {
  name: IconName
  onPress: () => void
  color?: string
}) {
  return (
    <Action layout={{ width: 44, height: 44, ...center }} onPress={onPress}>
      <Icon name={name} color={color} />
    </Action>
  )
}
export function CTA({
  label,
  onPress,
  disabled = false,
  icon,
  secondary = false,
}: {
  label: string
  onPress: () => void
  disabled?: boolean
  icon?: IconName
  secondary?: boolean
}) {
  return (
    <Action
      layout={{ ...row, ...center, height: 50, gap: 10 }}
      style={{
        background: secondary ? '#EEE3FB' : disabled ? '#C2B2D0' : accent,
        cornerRadius: 17,
        boxShadow: secondary
          ? softShadow
          : [{ offsetX: 0, offsetY: 4, blurRadius: 9, color: '#7C27CA38' }],
      }}
      disabled={disabled}
      onPress={onPress}
    >
      {icon && (
        <Icon name={icon} size={17} color={secondary ? ink : '#FFFFFF'} />
      )}
      <Label size={17} bold color={secondary ? ink : '#FFFFFF'}>
        {label}
      </Label>
      {!secondary && !icon && (
        <View layout={{ position: 'absolute', right: 15 }}>
          <Icon name="chevron-right" size={17} color="#FFFFFF" />
        </View>
      )}
    </Action>
  )
}
export function Brand() {
  return (
    <View layout={{ ...row, gap: 6 }}>
      <Image
        image={brandMark}
        resizeMode="contain"
        layout={{ width: 27, height: 27 }}
      />
      <Label color="#FFFFFF" bold size={21}>
        TIXORA
      </Label>
    </View>
  )
}
import brandMark from './assets/brand.svg'
export function Meta({
  icon,
  children,
  color = ink,
  size = 14,
}: {
  icon: IconName
  children: string
  color?: string
  size?: number
}) {
  return (
    <View layout={{ ...row, gap: 8 }}>
      <Icon name={icon} color={color} size={size + 1} />
      <Label size={size} color={color}>
        {children}
      </Label>
    </View>
  )
}
