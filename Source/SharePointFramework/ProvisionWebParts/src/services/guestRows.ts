// Pure logic behind «Gjester med tilgang». Only type imports and dependency-free
// modules, so it can be tested under jest, where @pnp/sp cannot be loaded.
import type { IGuestRemoval } from '../models/IGuestRemoval'
import type { IGuestRequest } from '../models/IGuestRequest'
import { normalizeSiteUrl } from '../utils/siteUrl'
import { getUpn, isGuestLogin, type IGuestSiteUser } from './GuestAccessService'

export interface IGuestRow {
  key: string
  guestUserId: string
  name: string
  email: string
  company?: string
  spGroups: string[]
  inM365Group: boolean
  hasSharedContent: boolean
  invited?: string
  invitedBy?: string
  latestRemoval?: IGuestRemoval
  /** The guest is only here for the result of `latestRemoval`. */
  noKnownAccess?: boolean
}

const lower = (value: string | undefined): string => (value || '').trim().toLowerCase()
const time = (value: string): number => Date.parse(value)
const newestFirst = <T extends { Created: string }>(items: T[]): T[] =>
  [...items].sort((a, b) => time(b.Created) - time(a.Created))

/** One guest, as the lists may know them: by e-mail address, object id or UPN. */
interface IPerson {
  email: string
  ids: string[]
}

// The UPN of a B2B guest is the invited address with '@' replaced by '_', then
// '#ext#'. It links a site user to an invitation when the site has no e-mail
// address for them, or another one, since the invitation only has the object id.
const isUpnOf = (upn: string, address: string): boolean =>
  address.indexOf('@') !== -1 && upn.indexOf(`${address.replace('@', '_')}#ext#`) === 0

/** The invited address, read back from the UPN. A domain cannot contain '_'. */
const addressFromUpn = (upn: string): string => {
  const name = upn.slice(0, upn.toLowerCase().indexOf('#ext#'))
  const at = name.lastIndexOf('_')
  return at === -1 ? '' : `${name.slice(0, at)}@${name.slice(at + 1)}`
}

const hasUpnOf = (person: IPerson, address: string): boolean =>
  person.ids.some((id) => isUpnOf(id, address))

const isRequestFor = (person: IPerson, request: IGuestRequest): boolean =>
  (!!person.email && lower(request.Title) === person.email) ||
  (!!request.GuestId && person.ids.indexOf(lower(request.GuestId)) !== -1) ||
  hasUpnOf(person, lower(request.Title))

// The title of a removal is the e-mail address, or the name when there is none.
// A removal saved from the user list has the UPN as GuestUserId, which also has
// to match a person only known from Guest Requests.
const isRemovalFor = (person: IPerson, removal: IGuestRemoval): boolean =>
  person.ids.indexOf(lower(removal.GuestUserId)) !== -1 ||
  (!!person.email && lower(removal.Title) === person.email) ||
  hasUpnOf(person, lower(removal.Title)) ||
  isUpnOf(lower(removal.GuestUserId), person.email)

const isRemovedFromSite = (removal: IGuestRemoval): boolean =>
  removal.Status === 'Removed' &&
  (removal.RemovalScope === 'Site' || removal.RemovalScope === 'Account')

/** When the guest last lost everything on the site. */
const lastSiteRemoval = (removals: IGuestRemoval[]): number =>
  Math.max(-Infinity, ...removals.filter(isRemovedFromSite).map((r) => time(r.Created)))

const addIds = (person: IPerson, requests: IGuestRequest[]): void => {
  for (const request of requests) {
    const id = lower(request.GuestId)
    if (id && person.ids.indexOf(id) === -1) person.ids.push(id)
  }
}

/** Whether a later removal of one group took away what the invitation gave. */
const isTakenBack = (
  request: IGuestRequest,
  removals: IGuestRemoval[],
  scope: 'SPGroup' | 'M365Group',
  spGroupName?: string
): boolean =>
  removals.some(
    (r) =>
      r.Status === 'Removed' &&
      r.RemovalScope === scope &&
      (scope !== 'SPGroup' || lower(r.SPGroupName) === lower(spGroupName)) &&
      time(r.Created) > time(request.Created)
  )

const claimsM365Group = (requests: IGuestRequest[], removals: IGuestRemoval[]): boolean =>
  requests.some(
    (r) => r.M365GroupRole === 'Member' && !isTakenBack(r, removals, 'M365Group', undefined)
  )

const invitedSpGroups = (requests: IGuestRequest[], removals: IGuestRemoval[]): string[] =>
  requests
    .filter(
      (r) =>
        !!r.SPGroupName &&
        !!r.SPGroupAction &&
        r.SPGroupAction !== 'None' &&
        !isTakenBack(r, removals, 'SPGroup', r.SPGroupName)
    )
    .map((r) => r.SPGroupName as string)

const isSystemGroup = (title: string): boolean =>
  title.indexOf('SharingLinks.') === 0 || title.indexOf('Limited Access System Group') === 0

const sortedGroups = (titles: string[]): string[] =>
  titles
    .filter((title, i) => titles.findIndex((t) => lower(t) === lower(title)) === i)
    .sort((a, b) => a.localeCompare(b))

const invitationFields = (
  requests: IGuestRequest[]
): Pick<IGuestRow, 'company' | 'invited' | 'invitedBy'> => ({
  company: requests[0]?.Company || undefined,
  invited: requests[0]?.Created,
  invitedBy: requests[0]?.RequestedBy?.Title
})

/** The newest removal after `since`, from removals sorted newest first. */
const removalAfter = (removals: IGuestRemoval[], since: number): IGuestRemoval | undefined =>
  removals.find((r) => time(r.Created) > since)

const DAY_MS = 24 * 60 * 60 * 1000
/** How long a result is shown for a guest the site no longer knows. */
const RESULT_SHOWN_MS = 30 * DAY_MS

/**
 * Rows for guests who are gone from the site, but whose newest removal is not
 * done: the owner must see that, for example, the account was not deleted.
 * `removals` are the ones no other row has, newest first.
 */
const buildRemovalRows = (
  removals: IGuestRemoval[],
  invitations: IGuestRequest[],
  now: number
): IGuestRow[] => {
  const rows: IGuestRow[] = []
  const seen = new Set<IGuestRemoval>()
  for (const newest of removals) {
    if (seen.has(newest)) continue
    const isAddress = newest.Title.indexOf('@') !== -1
    // Two guests can have the same name, so only an address identifies anyone.
    const person: IPerson = {
      email: isAddress ? lower(newest.Title) : '',
      ids: [lower(newest.GuestUserId)]
    }
    removals.filter((r) => isRemovalFor(person, r)).forEach((r) => seen.add(r))
    const at = time(newest.Created)
    if (
      newest.Status === 'Removed' ||
      now - at > RESULT_SHOWN_MS ||
      invitations.some((r) => isRequestFor(person, r) && time(r.Created) > at)
    ) {
      continue
    }
    rows.push({
      key: lower(newest.GuestUserId),
      guestUserId: newest.GuestUserId,
      name: newest.GuestName || newest.Title,
      email: isAddress ? newest.Title : addressFromUpn(newest.GuestUserId),
      spGroups: [],
      inM365Group: false,
      hasSharedContent: false,
      noKnownAccess: true,
      latestRemoval: newest
    })
  }
  return rows
}

/**
 * The guests with access to a site, and those with a removal that is not done. `requests` and `removals` must be for that
 * site only. The user list of the site is the truth for those in it; Guest
 * Requests adds those who only have access through the Microsoft 365 group and
 * have not opened the site. `now` is the current time in milliseconds.
 */
export const buildGuestRows = (
  users: IGuestSiteUser[],
  requests: IGuestRequest[],
  removals: IGuestRemoval[],
  now: number
): IGuestRow[] => {
  const invitations = newestFirst(requests.filter((r) => r.Status === 'Invited'))
  const allRemovals = newestFirst(removals)
  const claimed = new Set<IGuestRequest>()
  const claimedRemovals = new Set<IGuestRemoval>()

  const siteRows = users
    .filter((u) => isGuestLogin(u.loginName))
    .map((user): IGuestRow => {
      const upn = getUpn(user.loginName)
      const person: IPerson = { email: lower(user.email), ids: [lower(upn)] }
      addIds(
        person,
        invitations.filter((r) => isRequestFor(person, r))
      )
      const own = invitations.filter((r) => isRequestFor(person, r))
      own.forEach((r) => claimed.add(r))
      const ownRemovals = allRemovals.filter((r) => isRemovalFor(person, r))
      ownRemovals.forEach((r) => claimedRemovals.add(r))
      const removedAt = lastSiteRemoval(ownRemovals)
      const current = own.filter((r) => time(r.Created) > removedAt)
      return {
        key: lower(upn),
        guestUserId: upn,
        name: user.title || user.email || upn,
        // The invited address is what finds the guest in Guest Requests, also
        // on other sites. Without an invitation here, the UPN holds it.
        email:
          own[0]?.Title ||
          (isUpnOf(lower(upn), lower(user.email)) ? user.email : addressFromUpn(upn) || user.email),
        ...invitationFields(own),
        spGroups: sortedGroups(user.groups.filter((g) => !isSystemGroup(g))),
        inM365Group: claimsM365Group(current, ownRemovals),
        hasSharedContent: user.groups.some((g) => g.indexOf('SharingLinks.') === 0),
        // Being in the user list after a site removal means the guest got access
        // again some other way, so that removal and older ones say nothing now.
        latestRemoval: removalAfter(
          ownRemovals,
          Math.max(removedAt, own[0] ? time(own[0].Created) : -Infinity)
        )
      }
    })

  // The rest of the invitations, one group per person, newest first.
  const others: { person: IPerson; own: IGuestRequest[] }[] = []
  for (const request of invitations.filter((r) => !claimed.has(r))) {
    let other = others.find((o) => isRequestFor(o.person, request))
    if (!other) {
      other = { person: { email: lower(request.Title), ids: [] }, own: [] }
      others.push(other)
    }
    other.own.push(request)
    addIds(other.person, [request])
  }

  const requestRows: IGuestRow[] = []
  for (const { person, own } of others) {
    // Without an id the runbook cannot be told whom to remove.
    const guestId = own.find((r) => !!r.GuestId)?.GuestId
    const ownRemovals = allRemovals.filter((r) => isRemovalFor(person, r))
    const removedAt = lastSiteRemoval(ownRemovals)
    const invitedAt = time(own[0].Created)
    if (!guestId || removedAt > invitedAt) continue
    ownRemovals.forEach((r) => claimedRemovals.add(r))
    const current = own.filter((r) => time(r.Created) > removedAt)
    const fullName = [own[0].FirstName, own[0].LastName].filter(Boolean).join(' ')
    requestRows.push({
      key: lower(guestId),
      guestUserId: guestId,
      name: fullName || own[0].Title,
      email: own[0].Title,
      ...invitationFields(own),
      spGroups: sortedGroups(invitedSpGroups(current, ownRemovals)),
      inM365Group: claimsM365Group(current, ownRemovals),
      hasSharedContent: false,
      latestRemoval: removalAfter(ownRemovals, invitedAt)
    })
  }

  const removalRows = buildRemovalRows(
    allRemovals.filter((r) => !claimedRemovals.has(r)),
    invitations,
    now
  )

  return [...siteRows, ...requestRows, ...removalRows].sort((a, b) => a.name.localeCompare(b.name))
}

/**
 * Other sites Guest Requests knows the guest has access to. `requests` and
 * `removals` cover every site.
 */
export const findOtherSites = (
  row: IGuestRow,
  siteUrl: string,
  requests: IGuestRequest[],
  removals: IGuestRemoval[]
): { title: string; url: string }[] => {
  const person: IPerson = { email: lower(row.email), ids: [lower(row.guestUserId)] }
  addIds(
    person,
    requests.filter((r) => isRequestFor(person, r))
  )
  const ownRemovals = removals.filter((r) => isRemovalFor(person, r))
  const seen = new Set<string>([normalizeSiteUrl(siteUrl)])
  const sites: { title: string; url: string }[] = []
  const invitations = newestFirst(
    requests.filter((r) => r.Status === 'Invited' && isRequestFor(person, r))
  )
  // Newest first, so the first invitation of a site decides.
  for (const request of invitations) {
    const site = normalizeSiteUrl(request.SiteUrl)
    if (!site || seen.has(site)) continue
    seen.add(site)
    // A deleted account takes the guest off every site, not only the one the
    // removal was made from.
    const removedAt = lastSiteRemoval(
      ownRemovals.filter(
        (r) => r.RemovalScope === 'Account' || normalizeSiteUrl(r.SiteUrl) === site
      )
    )
    if (removedAt > time(request.Created)) continue
    const url = request.SiteUrl.trim().replace(/\/+$/, '')
    sites.push({ title: request.SiteTitle || url, url })
  }
  return sites.sort((a, b) => a.title.localeCompare(b.title))
}
