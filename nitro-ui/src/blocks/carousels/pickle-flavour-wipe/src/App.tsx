import { useEffect, useState } from 'react'
import { Appearance, View, useRootContext, useSafeAreaInsets } from 'nitro-ui-renderer'
import { MotionPreferences } from 'app-motionpreferences'
import { LaunchArguments } from 'app-picklefx'
import { PickleFlavourWipe } from './PickleFlavourWipe'

const still = new MotionPreferences().isReducedMotionEnabled()
// `-pickleAt <seconds>` holds the clock at that moment, for comparing frames with other builds.
const pin = Number.parseFloat(new LaunchArguments().value('pickleAt'))

/** The screen's size, kept up to date. */
function useScreenFrame() {
  const controller = useRootContext()
  const [frame, setFrame] = useState(() => controller.view.getFrame())
  useEffect(() => {
    const sub = controller.addOnSizeChangedListener(() => setFrame(controller.view.getFrame()))
    setFrame(controller.view.getFrame())
    return () => sub.remove()
  }, [controller])
  return { width: frame.width || 402, height: frame.height || 874 }
}

/** The block fills the screen under a light status bar, as in the React Native gallery. */
export function App() {
  useEffect(() => Appearance.setColorScheme('dark'), [])
  const { width, height } = useScreenFrame()
  const insets = useSafeAreaInsets()
  return (
    <View layout={{ flex: 1 }} style={{ background: '#6E22A8' }}>
      <PickleFlavourWipe
        key={`${width}x${height}`}
        width={width}
        height={height}
        topInset={insets.top}
        bottomInset={insets.bottom}
        still={still}
        autoPlay
        pinAt={Number.isFinite(pin) ? pin : undefined}
      />
    </View>
  )
}
