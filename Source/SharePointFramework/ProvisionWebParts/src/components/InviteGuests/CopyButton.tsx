import * as React from 'react'
import { Button, Tooltip } from '@fluentui/react-components'
import { Checkmark16Regular, Copy16Regular } from '@fluentui/react-icons'

import * as strings from 'ProvisionWebPartsStrings'

interface ICopyButtonProps {
  text: string
  label: string
}

/** Copies `text`, and says so for two seconds. */
export const CopyButton: React.FC<ICopyButtonProps> = ({ text, label }) => {
  const [copied, setCopied] = React.useState(false)
  const timer = React.useRef<number | undefined>(undefined)
  const mounted = React.useRef(true)
  React.useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
      window.clearTimeout(timer.current)
    }
  }, [])

  const copy = async (): Promise<void> => {
    try {
      await navigator.clipboard.writeText(text)
    } catch {
      return // The clipboard is not available here, so say nothing.
    }
    if (!mounted.current) return
    setCopied(true)
    window.clearTimeout(timer.current)
    timer.current = window.setTimeout(() => setCopied(false), 2000)
  }

  return (
    <Tooltip content={copied ? strings.CopiedLabel : label} relationship='label'>
      <Button
        appearance='subtle'
        size='small'
        icon={copied ? <Checkmark16Regular /> : <Copy16Regular />}
        onClick={(e) => {
          // The row behind selects itself on a click, also from inside a card.
          e.stopPropagation()
          void copy()
        }}
      />
    </Tooltip>
  )
}
