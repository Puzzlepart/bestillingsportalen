import type { GetGroupLabel } from '../../services/parties/groupLabels'
import type { ServiceScope } from '@microsoft/sp-core-library'
import type {
  GraphService,
  GuestAccessService,
  GuestRemovalService,
  GuestRequestService,
  SiteService
} from '../../services'
import type {
  FeatureToggleMode,
  IGuestInput,
  IGuestRequest,
  M365GroupRole,
  SPGroupAction,
  SPPermissionLevel
} from '../../models/IGuestRequest'

export type InviteStatusDisplayMode = 'inline' | 'dialog'

export type InviteMode = 'Single' | 'Multi'

export interface IInviteGuestsProps {
  title: string
  description?: string
  displayMode: InviteStatusDisplayMode
  inviteMode: InviteMode
  perGuestProfileMode: FeatureToggleMode
  perGuestRoleMode: FeatureToggleMode
  defaultM365GroupRole: M365GroupRole
  defaultSpGroupAction: SPGroupAction
  defaultSpGroupName: string
  presetSpGroupName: string
  showSpActionNone: boolean
  showSpActionAddToExisting: boolean
  showSpActionCreateNew: boolean
  showSpActionPreset: boolean
  spGroupActionOrder: string
  defaultSpPermissionLevel: SPPermissionLevel
  autoSelectVisitorGroup: boolean
  lockM365GroupRole: boolean
  lockSpGroupAction: boolean
  showAccessPreview: boolean
  showStatusSummary: boolean
  showCopyRedeemUrl: boolean
  showRetryButton: boolean
  showColumnM365Role: boolean
  showColumnSPGroupAction: boolean
  showColumnSPGroupName: boolean
  showColumnSPPermissionLevel: boolean
  showColumnRequestedBy: boolean
  showColumnCreated: boolean
  showGuestColumnCompany: boolean
  showGuestColumnAccess: boolean
  showGuestColumnInvited: boolean
  showGuestColumnInvitedBy: boolean
  showM365GroupRoleSection: boolean
  showSPGroupSection: boolean
  hiddenSpGroups: string
  allowedSpGroups: string
  /** Fixed roles shown first in the group picker, e.g. «Ekstern prosjektleder». */
  fixedRoleGroups: string
  /** Shows «Gjester med tilgang», when the organisation has turned removal on. */
  showGuestAccess: boolean
  siteUrl: string
  siteTitle: string
  service: GuestRequestService
  siteService: SiteService
  graphService: GraphService
  guestAccessService: GuestAccessService
  guestRemovalService: GuestRemovalService
  themeProvider: ServiceScope
}

export interface IInviteGuestsContext {
  siteUrl: string
  siteTitle: string
  inviteMode: InviteMode
  perGuestProfileMode: FeatureToggleMode
  perGuestRoleMode: FeatureToggleMode
  defaultM365GroupRole: M365GroupRole
  defaultSpGroupAction: SPGroupAction
  defaultSpGroupName: string
  presetSpGroupName: string
  showSpActionNone: boolean
  showSpActionAddToExisting: boolean
  showSpActionCreateNew: boolean
  showSpActionPreset: boolean
  spGroupActionOrder: string
  defaultSpPermissionLevel: SPPermissionLevel
  autoSelectVisitorGroup: boolean
  lockM365GroupRole: boolean
  lockSpGroupAction: boolean
  showAccessPreview: boolean
  showStatusSummary: boolean
  showCopyRedeemUrl: boolean
  showRetryButton: boolean
  showColumnM365Role: boolean
  showColumnSPGroupAction: boolean
  showColumnSPGroupName: boolean
  showColumnSPPermissionLevel: boolean
  showColumnRequestedBy: boolean
  showColumnCreated: boolean
  showGuestColumnCompany: boolean
  showGuestColumnAccess: boolean
  showGuestColumnInvited: boolean
  showGuestColumnInvitedBy: boolean
  showM365GroupRoleSection: boolean
  showSPGroupSection: boolean
  hiddenSpGroups: string
  allowedSpGroups: string
  /** Fixed roles shown first in the group picker, e.g. «Ekstern prosjektleder». */
  fixedRoleGroups: string
  service: GuestRequestService
  siteService: SiteService
  graphService: GraphService
  guestAccessService: GuestAccessService
  guestRemovalService: GuestRemovalService
  requests: IGuestRequest[]
  getGroupLabel: GetGroupLabel
  loading: boolean
  error: string | undefined
  refresh: () => Promise<void>
  invite: (guests: IGuestInput[]) => Promise<void>
  retry: (itemId: number) => Promise<void>
}
