import * as React from 'react'
import { Tooltip } from '@fluentui/react-components'

export const formatDateTime = (iso: string): string =>
  new Date(iso).toLocaleString(undefined, {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit'
  })

/** The day, with the time in a tooltip. */
export const DateText: React.FC<{ iso: string }> = ({ iso }) => (
  <Tooltip content={formatDateTime(iso)} relationship='description' withArrow>
    <span tabIndex={0}>
      {new Date(iso).toLocaleDateString(undefined, {
        day: '2-digit',
        month: '2-digit',
        year: 'numeric'
      })}
    </span>
  </Tooltip>
)
