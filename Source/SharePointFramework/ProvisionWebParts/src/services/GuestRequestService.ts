import type { SPFI } from '@pnp/sp'
import type {
  IGuestInput,
  IGuestRequest,
  INewGuestRequest,
  M365GroupRoleStored,
  M365GroupRoleWritable,
  SPPermissionLevel,
  SPPermissionLevelStored
} from '../models/IGuestRequest'

const SELECT = [
  'Id',
  'Title',
  'SiteUrl',
  'SiteTitle',
  'Status',
  'GuestId',
  'InviteRedeemUrl',
  'ErrorMessage',
  'FirstName',
  'LastName',
  'Company',
  'M365GroupRole',
  'SPGroupAction',
  'SPGroupName',
  'SPPermissionLevel',
  'Created',
  'Modified',
  'RequestedBy/Id',
  'RequestedBy/Title',
  'RequestedBy/EMail',
  'Author/Id',
  'Editor/Id'
]
const EXPAND = ['RequestedBy', 'Author', 'Editor']

/**
 * Clamps a stored role down to what may be re-submitted. 'Owner' (pre-lock
 * items only) collapses to 'Member' — the guest role — since the runbook now
 * rejects it; legacy 'Visitor' passes through so a retry keeps its original
 * read-only intent.
 */
const clampRole = (role: M365GroupRoleStored | undefined): M365GroupRoleWritable =>
  role === 'Owner' ? 'Member' : (role ?? 'None')

/**
 * Same for the permission level: 'Full Control' (items from before the lock)
 * becomes 'Edit', the highest level a guest can get, since the runbook rejects it.
 */
const clampPermissionLevel = (
  level: SPPermissionLevelStored | undefined
): SPPermissionLevel | undefined => (level === 'Full Control' ? 'Edit' : level)

export class GuestRequestService {
  constructor(
    private readonly sp: SPFI,
    private readonly listTitle: string
  ) {}

  public getForSite(siteUrl: string): Promise<IGuestRequest[]> {
    return this.getItems(`SiteUrl eq '${siteUrl.replace(/'/g, "''")}'`)
  }

  /** Requests for one address on every site. */
  public getForGuest(email: string): Promise<IGuestRequest[]> {
    // Without an e-mail address there is nothing to search for.
    if (!email) return Promise.resolve([])
    return this.getItems(`Title eq '${email.replace(/'/g, "''")}'`)
  }

  /** Requests for one account on every site, whatever address it was invited with. */
  public getForGuestId(guestId: string): Promise<IGuestRequest[]> {
    return this.getItems(`GuestId eq '${guestId.replace(/'/g, "''")}'`)
  }

  // Every page: a guest known only from an old invitation must not be missing.
  private async getItems(filter: string): Promise<IGuestRequest[]> {
    const pages = this.sp.web.lists
      .getByTitle(this.listTitle)
      .items.select(...SELECT)
      .expand(...EXPAND)
      .filter(filter)
      .orderBy('Created', false)
      .top(2000)
    const requests: IGuestRequest[] = []
    for await (const page of pages) {
      requests.push(...(page as IGuestRequest[]))
    }
    return requests
  }

  public async createMany(
    guests: IGuestInput[],
    siteUrl: string,
    siteTitle: string
  ): Promise<IGuestRequest[]> {
    const list = this.sp.web.lists.getByTitle(this.listTitle)
    const currentUserId = (await this.sp.web.currentUser.select('Id')()).Id
    const results: IGuestRequest[] = []
    for (const guest of guests) {
      const payload: INewGuestRequest = {
        Title: guest.email,
        SiteUrl: siteUrl,
        SiteTitle: siteTitle,
        Status: 'Pending',
        FirstName: guest.firstName || undefined,
        LastName: guest.lastName || undefined,
        Company: guest.company || undefined,
        M365GroupRole: guest.m365GroupRole ?? 'None',
        // 'Preset' is a UI-only action; persist as AddToExisting (the list CHOICE
        // field only allows None/AddToExisting/CreateNew).
        SPGroupAction:
          guest.spGroupAction === 'Preset' ? 'AddToExisting' : (guest.spGroupAction ?? 'None'),
        SPGroupName: guest.spGroupName,
        SPPermissionLevel: guest.spPermissionLevel,
        RequestedById: currentUserId
      }
      const add = await list.items.add(payload)
      const itemId =
        (add as { data?: { Id: number } }).data?.Id ?? (add as unknown as { Id: number }).Id
      const created = (await list.items
        .getById(itemId)
        .select(...SELECT)
        .expand(...EXPAND)()) as IGuestRequest
      results.push(created)
    }
    return results
  }

  /**
   * Re-trigger the invitation flow for a failed item. The `ProcessGuestRequest`
   * Logic App trigger only fires on NEW items (`/onnewitems`), so updating the
   * existing item's status doesn't restart the workflow. Instead, we create a
   * new list item with the same payload (which fires the trigger) and recycle
   * the old failed item.
   *
   * Recycling is best effort: Guest Requests lets users edit and delete only
   * the items they created, so retrying a co-owner's request leaves the old
   * item in place. The new request is what matters.
   */
  public async retry(itemId: number): Promise<void> {
    const list = this.sp.web.lists.getByTitle(this.listTitle)
    const existing = (await list.items
      .getById(itemId)
      .select(...SELECT)
      .expand(...EXPAND)()) as IGuestRequest

    const currentUserId = (await this.sp.web.currentUser.select('Id')()).Id
    const payload: INewGuestRequest = {
      Title: existing.Title,
      SiteUrl: existing.SiteUrl,
      SiteTitle: existing.SiteTitle,
      Status: 'Pending',
      FirstName: existing.FirstName,
      LastName: existing.LastName,
      Company: existing.Company,
      M365GroupRole: clampRole(existing.M365GroupRole),
      SPGroupAction: existing.SPGroupAction ?? 'None',
      SPGroupName: existing.SPGroupName,
      SPPermissionLevel: clampPermissionLevel(existing.SPPermissionLevel),
      RequestedById: currentUserId,
      // The guest can have got access before the request failed. The old item goes
      // away, so without the id nobody would know that when the guest is removed.
      GuestId: existing.GuestId || undefined
    }

    await list.items.add(payload)
    try {
      await list.items.getById(itemId).recycle()
    } catch (error) {
      // eslint-disable-next-line no-console
      console.warn(
        `(GuestRequestService) (retry) New request created, but request ${itemId} could not be recycled:`,
        error
      )
    }
  }
}
