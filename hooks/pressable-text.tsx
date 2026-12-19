import type { ClientModule } from 'claude-code'

type PressableTextProps = { text: string; color: string; size: 'caption' | 'body' }

const PressableText: ClientModule<PressableTextProps> = (props, surface) => {
  surface.onPointer(event => {
    if (event.type === 'up' && event.button === 'left') {
      surface.post('press')
    }
  })
  const { Text } = surface.elements

  return <Text color={props.color} size={props.size} wrap="truncate-end">{props.text}</Text>
}

export default PressableText
