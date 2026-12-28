import * as React from 'react'
import type { IGuestRemoval } from '../../../models/IGuestRemoval'
import {
  buildGuestRows,
  findGuestIds,
  findOtherSites,
  getGuestAddress,
  getLoggedRemovals,
  type IGuestRemovalSettings,
  type IGuestRow,
  type IGuestSiteUser
} from '../../../services'
import { useInviteGuestsContext } from '../context'
import { isAwaitingResult, type IRemoveChoice } from './removeChoices'

const POLL_INTERVAL_MS = 30000

export interface IOtherSite {
  title: string
  url: string
}

interface IGuestData {
  users: IGuestSiteUser[]
  removals: IGuestRemoval[]
  deletedAccounts: IGuestRemoval[]
  currentUserId: number
  readAt: number
}

interface IUseGuestAccessResult {
  /** Undefined until removal is known to be on and its list can be read. */
  settings: IGuestRemovalSettings | undefined
  /** Also true when it could not be read: the texts for it claim less. */
  isGroupConnected: boolean
  /** Undefined until the guests are read. */
  rows: IGuestRow[] | undefined
  /** Newest first. */
  removals: IGuestRemoval[]
  /** When `removals` were read, which decides if a pending one still has time. */
  readAt: number
  /** Guest Requests could not be read, so guests can be missing from `rows`. */
  requestsFailed: boolean
  /** The last read failed. `rows` are then from the read before it, if any. */
  loadFailed: boolean
  /** The guest a removal was just sent for. */
  sentFor: string | undefined
  /** Removals that got their result in the last read that finished any. */
  finished: IGuestRemoval[]
  remove: (row: IGuestRow, choice: IRemoveChoice) => Promise<void>
  getOtherSites: (row: IGuestRow) => Promise<IOtherSite[]>
}

export function useGuestAccess(): IUseGuestAccessResult {
  const {
    siteUrl,
    siteTitle,
    service,
    siteService,
    guestAccessService,
    guestRemovalService,
    requests,
    loading: requestsLoading,
    error: requestsError
  } = useInviteGuestsContext()

  const [settings, setSettings] = React.useState<IGuestRemovalSettings | undefined>(undefined)
  const [isGroupConnected, setIsGroupConnected] = React.useState(false)
  const [data, setData] = React.useState<IGuestData | undefined>(undefined)
  const [loadFailed, setLoadFailed] = React.useState(false)
  const [sentFor, setSentFor] = React.useState<string | undefined>(undefined)
  const [finished, setFinished] = React.useState<IGuestRemoval[]>([])
  // Counts finished reads, so the next poll is planned after each of them.
  const [reads, setReads] = React.useState(0)

  const mounted = React.useRef(true)
  const reading = React.useRef(false)
  const readAgain = React.useRef(false)
  const pendingIds = React.useRef<Set<number>>(new Set())

  React.useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
    }
  }, [])

  const read = React.useCallback(async (): Promise<void> => {
    // Decides which items can be trusted, so without it there is nothing to show.
    const currentUserId = await guestRemovalService.getCurrentUserId()
    let removals: IGuestRemoval[]
    let users: IGuestSiteUser[]
    let deletedAccounts: IGuestRemoval[]
    do {
      readAgain.current = false
      // Removals first: with a finished removal, the users are then read after
      // it, and the guest is not shown as still having access.
      removals = await guestRemovalService.getForSite(siteUrl)
      users = await guestAccessService.getGuestUsers()
      // Only used to leave out guests whose account was deleted from another site.
      deletedAccounts = await guestRemovalService.getDeletedAccounts().catch((error) => {
        // eslint-disable-next-line no-console
        console.warn('(useGuestAccess) Could not read the deleted accounts:', error)
        return []
      })
    } while (readAgain.current && mounted.current)
    if (!mounted.current) return
    const readAt = Date.now()
    const awaiting = removals.filter((r) => isAwaitingResult(r, readAt)).map((r) => r.Id)
    const done = removals.filter(
      (r) => pendingIds.current.has(r.Id) && awaiting.indexOf(r.Id) === -1
    )
    pendingIds.current = new Set(awaiting)
    setData({ users, removals, deletedAccounts, currentUserId, readAt })
    setLoadFailed(false)
    if (done.length > 0) {
      setSentFor(undefined)
      setFinished(done)
    }
  }, [guestAccessService, guestRemovalService, siteUrl])

  // Never two reads at once. A call during a read makes that read start over, so
  // a list read before a removal was sent cannot replace one with the removal.
  const load = React.useCallback((): void => {
    if (reading.current) {
      readAgain.current = true
      return
    }
    reading.current = true
    read()
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.warn('(useGuestAccess) Could not read the guests:', error)
        if (mounted.current) setLoadFailed(true)
      })
      .then(() => {
        reading.current = false
        if (mounted.current) setReads((n) => n + 1)
      })
      .catch(() => undefined)
  }, [read])

  // The settings and the list decide whether anything is shown at all. An
  // installation that is not upgraded has neither, and must look as before.
  React.useEffect(() => {
    let cancelled = false
    void (async () => {
      const current = await guestRemovalService.getSettings()
      if (cancelled || !current.enabled) return
      try {
        await guestRemovalService.getForSite(siteUrl)
      } catch (error) {
        // eslint-disable-next-line no-console
        console.warn('(useGuestAccess) Guest removal is off, its list cannot be read:', error)
        return
      }
      const connected = await siteService
        .getSiteContext()
        .then((c) => c.isGroupConnected)
        .catch((error) => {
          // eslint-disable-next-line no-console
          console.warn('(useGuestAccess) Could not read if the site has a group:', error)
          return true
        })
      if (cancelled) return
      setIsGroupConnected(connected)
      setSettings(current)
      load()
    })()
    return () => {
      cancelled = true
    }
  }, [guestRemovalService, siteService, siteUrl, load])

  const hasPending = !!data && data.removals.some((r) => isAwaitingResult(r, data.readAt))
  React.useEffect(() => {
    if (!hasPending) return undefined
    const timer = window.setTimeout(() => {
      // A read that is running plans the next poll itself.
      if (!reading.current) load()
    }, POLL_INTERVAL_MS)
    return () => window.clearTimeout(timer)
  }, [hasPending, reads, load])

  const remove = React.useCallback(
    async (row: IGuestRow, choice: IRemoveChoice): Promise<void> => {
      const currentUserId = await guestRemovalService.getCurrentUserId()
      await guestRemovalService.create(row, choice.scope, siteUrl, siteTitle, choice.spGroupName)
      if (!mounted.current) return
      // Shown at once, so the guest cannot be removed twice while the list is read.
      const sent: IGuestRemoval = {
        Id: -Date.now(),
        Title: getGuestAddress(row),
        GuestUserId: row.guestUserId,
        GuestName: row.name,
        SiteUrl: siteUrl,
        SiteTitle: siteTitle,
        RemovalScope: choice.scope,
        SPGroupName: choice.spGroupName,
        Status: 'Pending',
        Created: new Date().toISOString(),
        Author: { Id: currentUserId, Title: '' }
      }
      setData((d) => d && { ...d, removals: [sent, ...d.removals] })
      setFinished([])
      setSentFor(row.name)
      load()
    },
    [guestRemovalService, siteUrl, siteTitle, load]
  )

  const getOtherSites = React.useCallback(
    async (row: IGuestRow): Promise<IOtherSite[]> => {
      // Guest Requests is searched by address. Without one, an empty answer would
      // look as if the guest had no other sites.
      if (!row.email) throw new Error('The guest has no e-mail address to search for.')
      const [guestRequests, guestRemovals, currentUserId] = await Promise.all([
        service.getForGuest(row.email),
        guestRemovalService.getForGuest(row.guestUserId, row.email),
        guestRemovalService.getCurrentUserId()
      ])
      // The guest can have been invited to other sites with another address.
      const ids = findGuestIds(row, [...requests, ...guestRequests], currentUserId)
      const byId = await Promise.all(ids.map((id) => service.getForGuestId(id)))
      const all = [...requests, ...guestRequests].concat(...byId)
      return findOtherSites(row, siteUrl, all, guestRemovals, currentUserId)
    },
    [service, guestRemovalService, requests, siteUrl]
  )

  // Wait for the first read of the requests only: a later refresh of the
  // invitations must not take the table away.
  const [requestsRead, setRequestsRead] = React.useState(false)
  const [requestsFailed, setRequestsFailed] = React.useState(false)
  React.useEffect(() => {
    // The error is cleared while the requests are read again: keep the last one.
    if (requestsLoading) return
    setRequestsFailed(!!requestsError)
    setRequestsRead(true)
  }, [requestsLoading, requestsError])

  // An invitation that is done can have put a guest in another group, and the
  // groups come from the user list. The first requests are read alongside it.
  const lastRequests = React.useRef<typeof requests | undefined>(undefined)
  React.useEffect(() => {
    if (requestsLoading || lastRequests.current === requests) return
    const isFirst = lastRequests.current === undefined
    lastRequests.current = requests
    if (!isFirst && settings) load()
  }, [requests, requestsLoading, settings, load])

  const rows = React.useMemo(
    () =>
      data && requestsRead
        ? buildGuestRows(
            data.users,
            requests,
            data.removals,
            data.readAt,
            data.currentUserId,
            data.deletedAccounts
          ).map((row) =>
            // Without a group on the site, the role Member gives the members group in SharePoint.
            isGroupConnected ? row : { ...row, inM365Group: false }
          )
        : undefined,
    [data, requests, requestsRead, isGroupConnected]
  )

  return {
    settings,
    isGroupConnected,
    rows,
    removals: data ? getLoggedRemovals(data.removals, data.currentUserId) : [],
    readAt: data ? data.readAt : 0,
    requestsFailed,
    loadFailed,
    sentFor,
    finished,
    remove,
    getOtherSites
  }
}
