import type { UserAccessLevel } from '../../services/SiteService'

/** The result of the access check: a level, 'error' when it failed, undefined while it runs. */
export type InviteAccess = UserAccessLevel | 'error' | undefined

/**
 * What the Gjesteinvitasjon web part shows. Only owners of the site can invite guests,
 * because the AddGuestToSite runbook refuses requests from anyone else. Other users of
 * the site get a message that says so instead of an empty page. When the check fails,
 * for example for a guest who cannot read the site groups, the web part shows nothing.
 */
export type InviteGuestsView = 'checking' | 'invite' | 'notOwner' | 'hidden'

export function getInviteGuestsView(access: InviteAccess): InviteGuestsView {
  if (access === undefined) return 'checking'
  if (access === 'error') return 'hidden'
  return access === 'Owner' ? 'invite' : 'notOwner'
}
