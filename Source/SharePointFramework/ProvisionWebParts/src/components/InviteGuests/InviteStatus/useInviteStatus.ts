import * as React from 'react'
import { useInviteGuestsContext } from '../context'
import { getInvitedName } from './invitedName'
import { newestFirst } from './newestFirst'
import type { InviteStatusRow } from './types'

interface IUseInviteStatusResult {
  rows: InviteStatusRow[]
  search: string
  setSearch: (value: string) => void
  onRefresh: () => Promise<void>
  onRetry: (id: number) => void
  /** The invitation that is being sent again. Only one at a time. */
  retryingId: number | undefined
  retryFailed: boolean
  loading: boolean
}

export function useInviteStatus(onFocusLost: () => void): IUseInviteStatusResult {
  const { requests, refresh, retry, loading } = useInviteGuestsContext()
  const [search, setSearch] = React.useState('')
  const [retryingId, setRetryingId] = React.useState<number | undefined>(undefined)
  const [retryFailed, setRetryFailed] = React.useState(false)
  // State is too late to stop the second click of a double click, and that would
  // send the invitation twice.
  const isRetrying = React.useRef(false)
  const isMounted = React.useRef(true)
  React.useEffect(() => {
    isMounted.current = true
    return () => {
      isMounted.current = false
    }
  }, [])

  const rows = React.useMemo(() => {
    const q = search.trim().toLowerCase()
    const sorted = newestFirst(requests)
    if (!q) return sorted
    return sorted.filter((r) => `${getInvitedName(r)} ${r.Title}`.toLowerCase().includes(q))
  }, [requests, search])

  const onRetry = (id: number): void => {
    if (isRetrying.current) return
    isRetrying.current = true
    setRetryingId(id)
    setRetryFailed(false)
    retry(id)
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.error('(useInviteStatus) Could not send the invitation again:', error)
        if (isMounted.current) setRetryFailed(true)
      })
      .then(() => {
        isRetrying.current = false
        if (!isMounted.current) return
        setRetryingId(undefined)
        // The row is replaced by a new one, and its button is gone with it.
        if (document.activeElement === document.body) onFocusLost()
      })
      .catch(() => undefined)
  }

  return {
    rows,
    search,
    setSearch,
    onRefresh: refresh,
    onRetry,
    retryingId,
    retryFailed,
    loading
  }
}
