// The values of the choice fields in the Guest Removals list.
export type GuestRemovalScope = 'SPGroup' | 'M365Group' | 'Site' | 'Account'
export type GuestRemovalStatus = 'Pending' | 'Removed' | 'PartiallyRemoved' | 'Failed'

export interface IGuestRemoval {
  Id: number
  /**
   * E-mail address of the guest, or the UPN when there is none. The runbook
   * refuses the removal when it is not the guest in GuestUserId.
   */
  Title: string
  /** Object id in Entra ID or user principal name. */
  GuestUserId: string
  GuestName?: string
  SiteUrl: string
  SiteTitle?: string
  RemovalScope: GuestRemovalScope
  SPGroupName?: string
  Status: GuestRemovalStatus
  ResultMessage?: string
  Created: string
  Author?: { Id: number; Title: string }
  Editor?: { Id: number }
}
