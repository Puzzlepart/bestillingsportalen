import type { SPFI } from '@pnp/sp'

export interface IGuestSiteUser {
  loginName: string
  title: string
  email: string
  /** Titles of every SharePoint group, including the ones SharePoint makes itself. */
  groups: string[]
}

// The claim of a guest ends with the UPN, which for a guest contains '#ext#'.
export const getUpn = (loginName: string): string => loginName.split('|').pop() || ''
export const isGuestLogin = (loginName: string): boolean =>
  getUpn(loginName).toLowerCase().indexOf('#ext#') !== -1

const PAGE_SIZE = 5000

/** Reads the guests in the user list of the current site. */
export class GuestAccessService {
  constructor(private readonly sp: SPFI) {}

  public async getGuestUsers(): Promise<IGuestSiteUser[]> {
    const users: {
      LoginName: string
      Title: string
      Email?: string
      Groups?: { Title: string }[]
    }[] = []
    // A guest on a page nobody read would look like a guest without access.
    let pageLength: number
    do {
      const page = await this.sp.web.siteUsers
        .select('LoginName', 'Title', 'Email', 'Groups/Title')
        .expand('Groups')
        .filter('PrincipalType eq 1')
        .top(PAGE_SIZE)
        .skip(users.length)()
      users.push(...(page as typeof users))
      pageLength = page.length
    } while (pageLength === PAGE_SIZE)
    // '#' is awkward in an OData filter, so guests are picked out here.
    return users
      .filter((u) => isGuestLogin(u.LoginName))
      .map((u) => ({
        loginName: u.LoginName,
        title: u.Title,
        email: u.Email || '',
        groups: (u.Groups || []).map((g) => g.Title)
      }))
  }
}
