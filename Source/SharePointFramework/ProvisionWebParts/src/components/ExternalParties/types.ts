import type { IAccessSnapshot, IParty, IPrincipalAccess } from '../../models/IExternalParties'
import type {
  AccessReaderService,
  IActivityLogger,
  IPartiesConfig,
  IPartiesSiteInfo,
  IPartiesWriter,
  PartiesService
} from '../../services/parties'

export interface IWriteServices {
  writer: IPartiesWriter
  logger: IActivityLogger
}

export interface IExternalPartiesProps {
  title: string
  description?: string
  config: IPartiesConfig
  partiesService: PartiesService
  accessReader: AccessReaderService
  /** Creates the services that change SharePoint, once the site is known. */
  createWriteServices: (site: IPartiesSiteInfo) => IWriteServices
}

/** Status shown for a party in the overview. Based on facts only, never a blueprint. */
export type PartyStatus = 'OK' | 'NoMembers' | 'NoAccess'

export interface IPartyRow {
  party: IParty
  access: IPrincipalAccess[]
  /** The party's own library, when one matches the party type's library title. */
  ownLibrary?: IPrincipalAccess
  status: PartyStatus
}

export interface IExternalPartiesData {
  site: IPartiesSiteInfo
  parties: IParty[]
  snapshot: IAccessSnapshot
  rows: IPartyRow[]
  /** The fixed role group (e.g. Ekstern prosjektleder), when it is configured and exists. */
  externalProjectManager?: IParty
  /** Server-relative URL of the guest invitation page, when it is configured and exists. */
  guestInvitationUrl?: string
}

export type DrawerState =
  | { kind: 'none' }
  | { kind: 'party'; partyId: number }
  | { kind: 'icon'; partyId: number }
  | { kind: 'end'; partyId: number }
  | { kind: 'epl' }
  | { kind: 'grant'; partyId?: number }
  | { kind: 'new' }
