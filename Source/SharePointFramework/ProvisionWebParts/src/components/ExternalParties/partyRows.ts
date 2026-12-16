import type { IAccessSnapshot, IParty, IPartyType } from '../../models/IExternalParties'
import { accessForPrincipal, webRoleForPrincipal } from '../../services/parties/accessModel'
import { RoleKind } from '../../models/IExternalParties'
import type { IPartyRow, PartyStatus } from './types'

/** Title the party's own library gets from its type, e.g. "Leverandør A (Leverandør)". */
export const ownLibraryTitle = (party: IParty, partTypes: IPartyType[]): string | undefined => {
  const type = partTypes.find((t) => t.label.toLowerCase() === party.type.toLowerCase())
  return type ? type.libraryTitle.replace(/\{name\}/gi, party.name) : undefined
}

/**
 * Titles the party's own library can have: the one from its type, and the
 * earlier default "<type> – <name>", so libraries created before the title was
 * turned around are still found.
 */
export const ownLibraryTitles = (party: IParty, partTypes: IPartyType[]): string[] => {
  const title = ownLibraryTitle(party, partTypes)
  return title ? [title, `${party.type} – ${party.name}`].map((t) => t.toLowerCase()) : []
}

export const partyStatus = (memberCount: number, hasAccess: boolean): PartyStatus => {
  if (memberCount === 0) return 'NoMembers'
  if (!hasAccess) return 'NoAccess'
  return 'OK'
}

/**
 * Builds the overview rows: one per party, with the libraries and first-level
 * folders the party has direct access to. The external project manager also
 * counts access on the site itself.
 */
export const buildPartyRows = (
  parties: IParty[],
  snapshot: IAccessSnapshot,
  partTypes: IPartyType[]
): IPartyRow[] =>
  parties.map((party) => {
    const access = accessForPrincipal(snapshot, party.id)
    const titles = ownLibraryTitles(party, partTypes)
    const ownLibrary = access.find(
      (a) => a.target.kind === 'library' && titles.includes(a.target.title.toLowerCase())
    )
    const hasWebAccess = webRoleForPrincipal(snapshot, party.id).kind !== RoleKind.None
    return {
      party,
      access,
      ownLibrary,
      status: partyStatus(party.memberCount, access.length > 0 || hasWebAccess)
    }
  })
