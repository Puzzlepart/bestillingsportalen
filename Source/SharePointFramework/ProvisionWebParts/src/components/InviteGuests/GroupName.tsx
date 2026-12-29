import * as React from 'react'
import { Tooltip } from '@fluentui/react-components'

import { useInviteGuestsContext } from './context'

/** The short name of a group. For a party, the tooltip says what type it is. */
export const GroupName: React.FC<{ title: string }> = ({ title }) => {
  const { getGroupLabel } = useInviteGuestsContext()
  const { label, partyType } = getGroupLabel(title)
  if (!partyType) return <span>{label}</span>
  return (
    <Tooltip content={partyType} relationship='description' withArrow>
      <span tabIndex={0}>{label}</span>
    </Tooltip>
  )
}
