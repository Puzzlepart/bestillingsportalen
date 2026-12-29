import type { SPFI } from '@pnp/sp'
import type { GuestRemovalScope, IGuestRemoval } from '../models/IGuestRemoval'
import { getGuestAddress, type IGuestRow } from './guestRows'

export interface IGuestRemovalSettings {
  enabled: boolean
  accountDeletionEnabled: boolean
}

const SELECT = [
  'Id',
  'Title',
  'GuestUserId',
  'GuestName',
  'SiteUrl',
  'SiteTitle',
  'RemovalScope',
  'SPGroupName',
  'Status',
  'ResultMessage',
  'Created',
  'Author/Id',
  'Author/Title',
  'Editor/Id'
]
const PAGE_SIZE = 2000

const quote = (value: string): string => `'${value.replace(/'/g, "''")}'`

/** The Guest Removals list and the settings that turn removal on. */
export class GuestRemovalService {
  private currentUserId: number | undefined

  constructor(
    private readonly sp: SPFI,
    private readonly listTitle: string = 'Guest Removals'
  ) {}

  /**
   * Read without cache, so turning the feature on or off takes effect at once.
   * Anything that cannot be read is off: an installation that is not upgraded
   * has neither the settings nor the list.
   */
  public async getSettings(): Promise<IGuestRemovalSettings> {
    try {
      const rows = (await this.sp.web.lists
        .getByTitle('Provisioning Request Settings')
        .items.select('Title', 'Value')
        .filter(`Title eq 'EnableGuestRemoval' or Title eq 'EnableGuestAccountDeletion'`)()) as {
        Title: string
        Value?: string
      }[]
      // As in the runbook: a setting there twice with different values is off.
      const isOn = (name: string): boolean => {
        const values = rows.filter((r) => r.Title === name)
        return values.length > 0 && values.every((r) => (r.Value || '').toLowerCase() === 'true')
      }
      const enabled = isOn('EnableGuestRemoval')
      return { enabled, accountDeletionEnabled: enabled && isOn('EnableGuestAccountDeletion') }
    } catch (error) {
      // eslint-disable-next-line no-console
      console.warn('(GuestRemovalService) (getSettings) Guest removal is off:', error)
      return { enabled: false, accountDeletionEnabled: false }
    }
  }

  /** The id on the site of the lists, which is not the id on the site of the page. */
  public async getCurrentUserId(): Promise<number> {
    if (this.currentUserId === undefined) {
      this.currentUserId = (await this.sp.web.currentUser.select('Id')()).Id
    }
    return this.currentUserId
  }

  public getForSite(siteUrl: string): Promise<IGuestRemoval[]> {
    // The filter ignores case, but not a trailing slash.
    const url = siteUrl.replace(/\/+$/, '')
    return this.getItems(`SiteUrl eq ${quote(url)} or SiteUrl eq ${quote(`${url}/`)}`)
  }

  /** Removals of one guest on every site. */
  public getForGuest(guestUserId: string, email: string): Promise<IGuestRemoval[]> {
    const byId = `GuestUserId eq ${quote(guestUserId)}`
    return this.getItems(email ? `${byId} or Title eq ${quote(email)}` : byId)
  }

  /** Deleted accounts, which took the guest off every site. */
  public getDeletedAccounts(): Promise<IGuestRemoval[]> {
    return this.getItems(`RemovalScope eq 'Account' and Status eq 'Removed'`)
  }

  /** Asks for a removal. The list sets Status, and the Logic App does the work. */
  public async create(
    row: IGuestRow,
    scope: GuestRemovalScope,
    siteUrl: string,
    siteTitle: string,
    spGroupName?: string
  ): Promise<void> {
    await this.sp.web.lists.getByTitle(this.listTitle).items.add({
      Title: getGuestAddress(row),
      GuestUserId: row.guestUserId,
      GuestName: row.name,
      SiteUrl: siteUrl,
      SiteTitle: siteTitle,
      RemovalScope: scope,
      SPGroupName: scope === 'SPGroup' ? spGroupName : undefined
    })
  }

  private async getItems(filter: string): Promise<IGuestRemoval[]> {
    const pages = this.sp.web.lists
      .getByTitle(this.listTitle)
      .items.select(...SELECT)
      .expand('Author', 'Editor')
      .filter(filter)
      .orderBy('Created', false)
      .top(PAGE_SIZE)
    const items: IGuestRemoval[] = []
    for await (const page of pages) {
      items.push(...(page as IGuestRemoval[]))
    }
    return items
  }
}
