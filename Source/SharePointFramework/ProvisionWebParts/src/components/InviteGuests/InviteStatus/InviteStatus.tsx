import * as React from 'react'

import * as strings from 'ProvisionWebPartsStrings'
import { useInviteGuestsContext } from '../context'
import { Section } from '../Section'
import { StatusGrid } from './StatusGrid'
import { StatusSummary } from './StatusSummary'
import type { IInviteStatusProps } from './types'

/** «Invitasjoner»: what is sent from this site, and how it went. */
export const InviteStatus: React.FC<IInviteStatusProps> = ({ mode }) => {
  const { requests, loading, error, showStatusSummary } = useInviteGuestsContext()
  const toggle = React.useRef<HTMLButtonElement>(null)
  const isRead = !error && (!loading || requests.length > 0)
  return (
    <Section
      title={strings.StatusHeader}
      info={strings.StatusDialogDescription}
      count={isRead ? requests.length : undefined}
      badges={showStatusSummary && <StatusSummary />}
      defaultOpen={mode === 'inline'}
      toggleRef={toggle}>
      <StatusGrid onFocusLost={() => toggle.current?.focus()} />
    </Section>
  )
}
