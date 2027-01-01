import * as React from 'react'
import { Badge } from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import { useInviteGuestsContext } from '../context'
import { format } from '../../../utils/format'

/** The invitations that wait or have failed. The heading has the total. */
export const StatusSummary: React.FC = () => {
  const { requests } = useInviteGuestsContext()
  const pending = requests.filter((r) => r.Status === 'Pending').length
  const failed = requests.filter((r) => r.Status === 'Failed').length
  return (
    <>
      {pending > 0 && (
        <Badge appearance='tint' color='warning'>
          {format(strings.StatusSummaryPending, pending)}
        </Badge>
      )}
      {failed > 0 && (
        <Badge appearance='tint' color='danger'>
          {format(strings.StatusSummaryFailed, failed)}
        </Badge>
      )}
    </>
  )
}
