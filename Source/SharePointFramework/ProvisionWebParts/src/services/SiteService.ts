import type { SPFI } from '@pnp/sp'

export type UserAccessLevel = 'Owner' | 'Member' | 'Other'

export interface ISiteGroup {
  Id: number
  Title: string
  LoginName: string
  Description?: string
  PrincipalType?: number
  /** Roles the group holds on the site itself. Undefined when it holds none —
   * the group may still be granted on individual libraries. */
  PermissionLevel?: string
}

// System-managed groups SharePoint auto-creates that admins should never assign
// guests to. Filtered out of the SP group dropdown.
const SYSTEM_GROUP_PREFIXES = ['Limited Access System Group', 'SharingLinks']

export interface IRoleBinding {
  Name: string
  Hidden?: boolean
  RoleTypeKind?: number
  /** As SharePoint REST returns it: 64 bits split in two, often as strings. */
  BasePermissions?: { High: string | number; Low: string | number }
}

// RoleTypeKind of 'Limited Access' (Guest = 1) and 'Web-Only Limited Access'
// (RestrictedGuest = 9): implicit grants that open nothing by themselves.
const IMPLICIT_ROLE_TYPE_KINDS = [1, 9]

// RoleTypeKind of Full Control (Administrator).
const ADMINISTRATOR_ROLE_TYPE_KIND = 5

// SP.PermissionKind ManageSubwebs (24), CreateGroups (25), ManagePermissions (26)
// and ManageWeb (31). Bit = kind - 1, all in the low 32 bits.
const ADMINISTRATIVE_PERMISSIONS_LOW = 0x00800000 | 0x01000000 | 0x02000000 | 0x40000000

/**
 * Whether a role gives Full Control or the right to administer the site or its
 * permissions. Guests are never added to a group with such a role: the
 * AddGuestToSite runbook refuses it (Test-AdministrativeRole), so the web part
 * does not offer the group. Decided by type and permission bits, not by name,
 * because role names are localised.
 */
export const isAdministrativeRole = (binding: IRoleBinding): boolean => {
  if (binding.RoleTypeKind === ADMINISTRATOR_ROLE_TYPE_KIND) return true
  const low = Number(binding.BasePermissions?.Low ?? 0)
  // Bitwise operators work on the low 32 bits, which is where the mask is.
  return Number.isFinite(low) && (low & ADMINISTRATIVE_PERMISSIONS_LOW) !== 0
}

/**
 * The permission levels to show for a group, e.g. «Lese». Limited Access is
 * the implicit grant SharePoint adds when a principal has permissions on a
 * child item, so it says nothing at group level. It is recognised by type and
 * the Hidden flag, not by name, because the name is localised («Begrenset
 * tilgang» on Norwegian sites).
 */
export const groupPermissionNames = (bindings: IRoleBinding[]): string =>
  (bindings || [])
    .filter(
      (b) =>
        !b.Hidden &&
        IMPLICIT_ROLE_TYPE_KINDS.indexOf(b.RoleTypeKind as number) === -1 &&
        b.Name !== 'Limited Access'
    )
    .map((b) => b.Name)
    .join(', ')

export interface ISiteContext {
  isGroupConnected: boolean
  /** Title of the site, used to show group names without the site prefix. */
  webTitle?: string
  groupId?: string
  associatedVisitorGroupId?: number
  associatedVisitorGroupTitle?: string
}

/**
 * Queries the SharePoint site where guests will be granted access — i.e. the
 * site the InviteGuests web part is hosted on, NOT the admin site holding the
 * Guest Requests list. Provides metadata the InviteDrawer needs to render the
 * M365 group + SP group sections (existing groups, group-connected detection).
 */
export class SiteService {
  constructor(private readonly sp: SPFI) {}

  public async getSiteContext(): Promise<ISiteContext> {
    // GroupId lives on the Site object (not Web). Selecting it from web returns
    // undefined silently — has bitten us before in the AddGuestToSite runbook.
    const [site, visitorGroup, web] = await Promise.all([
      this.sp.site.select('GroupId')() as Promise<{ GroupId?: string }>,
      this.sp.web.associatedVisitorGroup
        .select('Id', 'Title')()
        .then((g) => g as { Id: number; Title: string })
        .catch(() => undefined),
      this.sp.web
        .select('Title')()
        .then((w) => w as { Title: string })
        .catch((): undefined => undefined)
    ])
    const isGroupConnected =
      !!site.GroupId && site.GroupId !== '00000000-0000-0000-0000-000000000000'
    return {
      isGroupConnected,
      webTitle: web?.Title,
      groupId: isGroupConnected ? site.GroupId : undefined,
      associatedVisitorGroupId: visitorGroup?.Id,
      associatedVisitorGroupTitle: visitorGroup?.Title
    }
  }

  /** What every group on the site is called and says about itself. */
  public async getGroupDescriptions(): Promise<{ Title: string; Description?: string }[]> {
    const groups = await this.sp.web.siteGroups.select('Title', 'Description').top(5000)()
    return groups
  }

  public async getSiteGroups(
    hiddenTerms: string[] = [],
    allowedTerms: string[] = []
  ): Promise<ISiteGroup[]> {
    const [groups, roleAssignments, ownerGroup] = await Promise.all([
      this.sp.web.siteGroups
        .select('Id', 'Title', 'LoginName', 'Description', 'PrincipalType')
        .filter('PrincipalType eq 8')
        .top(500)() as Promise<ISiteGroup[]>,
      this.sp.web.roleAssignments
        .expand('RoleDefinitionBindings')
        .select(
          'PrincipalId',
          'RoleDefinitionBindings/Name',
          'RoleDefinitionBindings/Hidden',
          'RoleDefinitionBindings/RoleTypeKind',
          'RoleDefinitionBindings/BasePermissions'
        )
        .top(500)() as Promise<{ PrincipalId: number; RoleDefinitionBindings: IRoleBinding[] }[]>,
      this.sp.web.associatedOwnerGroup
        .select('Id')()
        .catch(() => undefined) as Promise<{ Id: number } | undefined>
    ])
    // A group left without a PermissionLevel holds no role on the site itself —
    // the access preview relies on that (see AccessPreviewPanel).
    const permissionsByPrincipalId = new Map<number, string>()
    // The owners group and groups with an administrative role on the site are
    // never offered: the runbook refuses them. It also checks lists with their
    // own permissions, which are not read here.
    const administrativeIds = new Set<number>(ownerGroup ? [ownerGroup.Id] : [])
    for (const ra of roleAssignments) {
      const names = groupPermissionNames(ra.RoleDefinitionBindings)
      if (names) permissionsByPrincipalId.set(ra.PrincipalId, names)
      if ((ra.RoleDefinitionBindings || []).some(isAdministrativeRole)) {
        administrativeIds.add(ra.PrincipalId)
      }
    }
    // Admin-configured allow/hidden terms: a group matches a term when its title
    // contains the term (partial, case-insensitive) or its permission level
    // equals one (exact, case-insensitive). The allowlist is an inverse filter
    // with empty-means-all: when no allowed terms are set every group passes.
    const normalizedAllowed = allowedTerms.map((t) => t.trim().toLowerCase()).filter(Boolean)
    const isAllowed = (g: ISiteGroup): boolean => {
      if (normalizedAllowed.length === 0) return true
      const title = g.Title.toLowerCase()
      const permission = (g.PermissionLevel ?? '').toLowerCase()
      return normalizedAllowed.some((term) => title.includes(term) || permission === term)
    }
    const normalizedHidden = hiddenTerms.map((t) => t.trim().toLowerCase()).filter(Boolean)
    const isHidden = (g: ISiteGroup): boolean => {
      if (normalizedHidden.length === 0) return false
      const title = g.Title.toLowerCase()
      const permission = (g.PermissionLevel ?? '').toLowerCase()
      return normalizedHidden.some((term) => title.includes(term) || permission === term)
    }
    return groups
      .filter((g) => !SYSTEM_GROUP_PREFIXES.some((p) => g.Title.startsWith(p)))
      .filter((g) => !administrativeIds.has(g.Id))
      .map((g) => ({ ...g, PermissionLevel: permissionsByPrincipalId.get(g.Id) }))
      .filter((g) => isAllowed(g))
      .filter((g) => !isHidden(g))
      .sort((a, b) => a.Title.localeCompare(b.Title))
  }

  /**
   * Determines current user's relationship to the site by checking membership
   * in the associated Owner and Member groups (which on M365-group-connected
   * sites are synced with the M365 group's Owners and Members respectively).
   * Site collection admins are always treated as 'Owner'.
   */
  public async getCurrentUserAccessLevel(): Promise<UserAccessLevel> {
    const [currentUser, ownerGroup, memberGroup] = await Promise.all([
      this.sp.web.currentUser.select('Id', 'IsSiteAdmin')() as Promise<{
        Id: number
        IsSiteAdmin: boolean
      }>,
      this.sp.web.associatedOwnerGroup
        .select('Id')()
        .catch(() => undefined) as Promise<{ Id: number } | undefined>,
      this.sp.web.associatedMemberGroup
        .select('Id')()
        .catch(() => undefined) as Promise<{ Id: number } | undefined>
    ])
    if (currentUser.IsSiteAdmin) return 'Owner'
    const userGroups = (await this.sp.web.currentUser.groups.select('Id')()) as { Id: number }[]
    if (ownerGroup && userGroups.some((g) => g.Id === ownerGroup.Id)) return 'Owner'
    if (memberGroup && userGroups.some((g) => g.Id === memberGroup.Id)) return 'Member'
    return 'Other'
  }
}
