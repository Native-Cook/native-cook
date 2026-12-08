import { useEffect, useState } from 'react'
import { Appearance, View, useRootContext, useSafeAreaInsets } from 'nitro-ui-renderer'
import { LaunchArguments } from 'app-ballfx'
import { ChooseYourBall } from './ChooseYourBall'

const launchSlot = Number.parseInt(new LaunchArguments().value('ballSlot'), 10)

function useScreenFrame() {
  const controller = useRootContext()
  const [frame, setFrame] = useState(() => controller.view.getFrame())
  useEffect(() => {
    const sub = controller.addOnSizeChangedListener(() => setFrame(controller.view.getFrame()))
    setFrame(controller.view.getFrame())
    return () => sub.remove()
  }, [controller])
  return { width: frame.width || 393, height: frame.height || 852 }
}

export function App() {
  useEffect(() => Appearance.setColorScheme('dark'), [])
  const { width, height } = useScreenFrame()
  const insets = useSafeAreaInsets()
  return (
    <View layout={{ flex: 1 }} style={{ background: '#06080C' }}>
      <ChooseYourBall key={`${width}x${height}`} width={width} height={height}
        topInset={insets.top} bottomInset={insets.bottom}
        initialSlot={Number.isFinite(launchSlot) ? launchSlot : 3} />
    </View>
  )
}
