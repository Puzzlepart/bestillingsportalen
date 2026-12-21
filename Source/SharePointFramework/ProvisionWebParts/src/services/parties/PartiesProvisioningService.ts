import type { SPFI } from '@pnp/sp'
import { spPost, SPQueryable } from '@pnp/sp'
import { body, InjectHeaders } from '@pnp/queryable'
import '@pnp/sp/webs'
import '@pnp/sp/lists'
import '@pnp/sp/items'
import '@pnp/sp/folders'
import '@pnp/sp/site-groups/web'
import '@pnp/sp/site-users/web'
import '@pnp/sp/security'
import '@pnp/sp/navigation'

import { type PartyRole, RoleKind } from '../../models/IExternalParties'
import { builtinRoleKind } from './accessModel'
import type { IPartiesSiteInfo } from './PartiesService'
import {
  type INavigationLinkRef,
  type IPartiesWriter,
  type ISecurableRef,
  PartyOperationError
} from './partyOperations'
import { buildSetGroupOwnerXml } from './groupOwnerCsom'
import { isLinklessHeading, normalizeNavUrl } from './partyNaming'

const LINKLESS_HEADING_URL = 'http://linkless.header/'

const odataString = (value: string): string => `'${value.replace(/'/g, "''")}'`

const isNotFound = (error: unknown): boolean =>
  /\[404\]|does not exist|finnes ikke|ikke funnet/i.test((error as Error)?.message || '')

interface IRawBinding {
  Name: string
  RoleTypeKind: number
  Hidden: boolean
}

/**
 * The SharePoint writes behind "Ny part" and "Gi tilgang". Runs with the
 * current user's own permissions (an owner), so no extra API permissions are
 * needed. Every method is safe to call again: it changes nothing that is
 * already in place. The rules follow New-Samarbeidspart.ps1 and
 * Grant-Samarbeidstilgang.ps1.
 */
export class PartiesProvisioningService implements IPartiesWriter {
  /** Role definition ids by lower-case built-in key or role name. */
  private readonly _roleDefinitionIds = new Map<string, number>()

  constructor(
    private readonly sp: SPFI,
    private readonly site: IPartiesSiteInfo
  ) {}

  public async findGroup(title: string): Promise<{ id: number; description: string } | undefined> {
    const groups = (await this.sp.web.siteGroups
      .filter(`Title eq ${odataString(title)}`)
      .select('Id', 'Description')()) as { Id: number; Description?: string }[]
    return groups[0] ? { id: groups[0].Id, description: groups[0].Description || '' } : undefined
  }

  public async createGroup(title: string, description: string): Promise<number> {
    const group = await this.sp.web.siteGroups.add({
      Title: title,
      Description: description,
      OnlyAllowMembersViewMembership: true,
      AllowMembersEditMembership: false,
      AllowRequestToJoinLeave: false
    })
    await this.ensureGroupOwner(group.Id)
    // SharePoint can add the creator as a member. The party group is for the party only.
    const members = (await this.sp.web.siteGroups.getById(group.Id).users.select('Id')()) as {
      Id: number
    }[]
    if (members.some((m) => m.Id === this.site.currentUserId)) {
      await this.sp.web.siteGroups.getById(group.Id).users.removeById(this.site.currentUserId)
    }
    return group.Id
  }

  public async ensureGroupOwner(groupId: number): Promise<boolean> {
    const ownerId = this.site.ownerGroupId
    // Without an owner group the creator stays owner. Say so instead of skipping silently.
    if (!ownerId) throw new PartyOperationError('OwnerGroupMissing', String(groupId))
    if ((await this._groupOwnerId(groupId)) === ownerId) return false
    const result = await spPost<{ ErrorInfo?: { ErrorMessage?: string } | null }[]>(
      SPQueryable([this.sp.web, `${this.site.absoluteUrl}/_vti_bin/client.svc/ProcessQuery`]).using(
        // Added after the default JSON headers, so this one wins.
        InjectHeaders({ 'Content-Type': 'text/xml' })
      ),
      { body: buildSetGroupOwnerXml(groupId, ownerId) }
    )
    const error = Array.isArray(result) ? result[0]?.ErrorInfo : undefined
    if (error) throw new Error(error.ErrorMessage || 'Kunne ikke sette eieren av gruppen.')
    if ((await this._groupOwnerId(groupId)) !== ownerId) {
      throw new Error(`Eieren av gruppen ${groupId} ble ikke endret til eiergruppen.`)
    }
    return true
  }

  public async findLibrary(
    serverRelativeUrl: string
  ): Promise<{ id: string; title: string; description: string } | undefined> {
    try {
      const list = (await this.sp.web
        .getList(serverRelativeUrl)
        .select('Id', 'Title', 'Description')()) as {
        Id: string
        Title: string
        Description?: string
      }
      return { id: list.Id, title: list.Title, description: list.Description || '' }
    } catch (e) {
      if (isNotFound(e)) return undefined
      throw e
    }
  }

  public async findLibraryByName(
    name: string
  ): Promise<{ id: string; title: string; serverRelativeUrl: string } | undefined> {
    type RawList = { Id: string; Title: string; RootFolder: { ServerRelativeUrl: string } }
    const value = name.trim()
    if (!value) return undefined
    // First the URL name, e.g. SitePages, which does not change with the site's language.
    const byUrl = `${this.site.serverRelativeUrl.replace(/\/$/, '')}/${value}`
    try {
      const list = (await this.sp.web
        .getList(byUrl)
        .select('Id', 'Title', 'RootFolder/ServerRelativeUrl')
        .expand('RootFolder')()) as RawList
      return {
        id: list.Id,
        title: list.Title,
        serverRelativeUrl: list.RootFolder.ServerRelativeUrl
      }
    } catch (e) {
      if (!isNotFound(e)) throw e
    }
    const lists = (await this.sp.web.lists
      .filter(`Title eq ${odataString(value)}`)
      .select('Id', 'Title', 'RootFolder/ServerRelativeUrl')
      .expand('RootFolder')()) as RawList[]
    const list = lists[0]
    return list
      ? { id: list.Id, title: list.Title, serverRelativeUrl: list.RootFolder.ServerRelativeUrl }
      : undefined
  }

  public async libraryTitleInUse(title: string, exceptUrl: string): Promise<boolean> {
    const lists = (await this.sp.web.lists
      .filter(`Title eq ${odataString(title)}`)
      .select('Id', 'RootFolder/ServerRelativeUrl')
      .expand('RootFolder')()) as { RootFolder: { ServerRelativeUrl: string } }[]
    return lists.some(
      (l) => l.RootFolder.ServerRelativeUrl.toLowerCase() !== exceptUrl.toLowerCase()
    )
  }

  public async createLibrary(urlName: string, title: string, description: string): Promise<string> {
    // The title given at creation becomes the URL. The display title is set afterwards.
    const list = await this.sp.web.lists.add(urlName, description, 101, false, {
      EnableVersioning: true
    })
    await this.sp.web.lists.getById(list.Id).update({ Title: title, Description: description })
    return list.Id
  }

  public async setLibraryTitle(listId: string, title: string): Promise<void> {
    await this.sp.web.lists.getById(listId).update({ Title: title })
  }

  public async ensureFolders(listId: string, names: string[]): Promise<number> {
    if (!names.length) return 0
    const existing = (await this.sp.web.lists
      .getById(listId)
      .rootFolder.folders.select('Name')()) as { Name: string }[]
    const have = new Set(existing.map((f) => f.Name.toLowerCase()))
    let created = 0
    for (const name of names) {
      if (have.has(name.toLowerCase())) continue
      await this.sp.web.lists.getById(listId).rootFolder.folders.addUsingPath(name)
      created++
    }
    return created
  }

  public async hasUniqueRoleAssignments(ref: ISecurableRef): Promise<boolean> {
    const result = (await this._securable(ref).select('HasUniqueRoleAssignments')()) as {
      HasUniqueRoleAssignments: boolean
    }
    return result.HasUniqueRoleAssignments
  }

  public async breakInheritance(ref: ISecurableRef): Promise<void> {
    const userId = this.site.currentUserId
    // When the creator has direct access on the parent, it was given on purpose and is kept.
    const parentHasUser = (await this._parentAssignments(ref, userId)).length > 0
    await this._securable(ref).breakRoleInheritance(true, false)
    if (!parentHasUser && (await this.getRoles(ref, userId, true)).length > 0) {
      await this._securable(ref).roleAssignments.getById(userId).delete()
    }
  }

  public async getRoles(
    ref: ISecurableRef,
    principalId: number,
    includeHidden = false
  ): Promise<{ kind: RoleKind; name: string }[]> {
    const assignments = (await this._securable(ref)
      .roleAssignments.filter(`PrincipalId eq ${principalId}`)
      .expand('RoleDefinitionBindings')
      .select(
        'PrincipalId',
        'RoleDefinitionBindings/Name',
        'RoleDefinitionBindings/RoleTypeKind',
        'RoleDefinitionBindings/Hidden'
      )()) as {
      RoleDefinitionBindings: IRawBinding[]
    }[]
    return assignments
      .flatMap((a) => a.RoleDefinitionBindings || [])
      .filter((b) => includeHidden || (!b.Hidden && b.RoleTypeKind !== RoleKind.Guest))
      .map((b) => ({ kind: b.RoleTypeKind as RoleKind, name: b.Name }))
  }

  public async addRole(ref: ISecurableRef, principalId: number, role: PartyRole): Promise<void> {
    await this._securable(ref).roleAssignments.add(principalId, await this._roleDefinitionId(role))
  }

  public async ensureRoleExists(role: PartyRole): Promise<void> {
    await this._roleDefinitionId(role)
  }

  public async removePrincipal(ref: ISecurableRef, principalId: number): Promise<void> {
    await this._securable(ref).roleAssignments.getById(principalId).delete()
  }

  public async ensureNavigationLink(heading: string, title: string, url: string): Promise<boolean> {
    const nodes = (await this.sp.web.navigation.quicklaunch.select('Id', 'Title', 'Url')()) as {
      Id: number
      Title: string
      Url: string
    }[]
    let headingId = nodes.find(
      (n) =>
        n.Title.trim().toLowerCase() === heading.trim().toLowerCase() && isLinklessHeading(n.Url)
    )?.Id
    if (headingId === undefined) {
      // PnPjs add() cannot set IsExternal, which a heading without a link needs.
      const created = await spPost<{ Id: number }>(
        this.sp.web.navigation.quicklaunch,
        body({ Title: heading, Url: LINKLESS_HEADING_URL, IsExternal: true, IsVisible: true })
      )
      headingId = created.Id
    }
    const children = (await this.sp.web.navigation.quicklaunch
      .getById(headingId)
      .children.select('Url')()) as { Url: string }[]
    const wanted = normalizeNavUrl(url)
    if (children.some((c) => normalizeNavUrl(c.Url) === wanted)) return false
    await this.sp.web.navigation.quicklaunch.getById(headingId).children.add(title, url, true)
    return true
  }

  public async updateGroupDescription(groupId: number, description: string): Promise<void> {
    await this.sp.web.siteGroups.getById(groupId).update({ Description: description })
  }

  public async findNavigationLink(url: string): Promise<INavigationLinkRef | undefined> {
    type Node = { Id: number; Title: string; Url: string }
    const wanted = normalizeNavUrl(url)
    const match = (nodes: Node[], parentId?: number): INavigationLinkRef | undefined => {
      const node = nodes.find((n) => normalizeNavUrl(n.Url) === wanted)
      return node ? { id: node.Id, parentId, title: node.Title } : undefined
    }
    const quicklaunch = this.sp.web.navigation.quicklaunch
    const top = (await quicklaunch.select('Id', 'Title', 'Url')()) as Node[]
    const found = match(top)
    if (found) return found
    for (const parent of top) {
      const children = (await quicklaunch
        .getById(parent.Id)
        .children.select('Id', 'Title', 'Url')()) as Node[]
      const child = match(children, parent.Id)
      if (child) return child
    }
    return undefined
  }

  public async setNavigationLinkTitle(link: INavigationLinkRef, title: string): Promise<void> {
    const quicklaunch = this.sp.web.navigation.quicklaunch
    const node =
      link.parentId === undefined
        ? quicklaunch.getById(link.id)
        : quicklaunch.getById(link.parentId).children.getById(link.id)
    await node.update({ Title: title })
  }

  public async deleteGroup(groupId: number): Promise<void> {
    await this.sp.web.siteGroups.removeById(groupId)
  }

  private async _groupOwnerId(groupId: number): Promise<number | undefined> {
    const group = (await this.sp.web.siteGroups
      .getById(groupId)
      .select('Owner/Id')
      .expand('Owner')()) as { Owner?: { Id: number } }
    return group.Owner?.Id
  }

  private _securable(ref: ISecurableRef) {
    if (ref.web) return this.sp.web
    const list = this.sp.web.lists.getById(ref.listId)
    return ref.itemId ? list.items.getById(ref.itemId) : list
  }

  /** Role assignments for the principal on the parent scope the object would copy from. */
  private _parentAssignments(ref: ISecurableRef, principalId: number): Promise<unknown[]> {
    const parent = ref.itemId ? this.sp.web.lists.getById(ref.listId) : this.sp.web
    return parent.roleAssignments.filter(`PrincipalId eq ${principalId}`).select('PrincipalId')()
  }

  /**
   * The id of the role definition for a party role. Built-in keys are found by
   * type, so the site's language does not matter. Other roles are found by
   * name (ignoring case). A missing role fails with RoleMissing: there is no
   * fallback to another role.
   */
  private async _roleDefinitionId(role: PartyRole): Promise<number> {
    const cacheKey = role.trim().toLowerCase()
    if (!this._roleDefinitionIds.has(cacheKey)) {
      const kind = builtinRoleKind(role)
      if (kind !== undefined) {
        const def = (await this.sp.web.roleDefinitions
          .getByType(kind as number as 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7)
          .select('Id')()) as { Id: number }
        this._roleDefinitionIds.set(cacheKey, def.Id)
      } else {
        const defs = (await this.sp.web.roleDefinitions.select('Id', 'Name', 'Hidden')()) as {
          Id: number
          Name: string
          Hidden: boolean
        }[]
        const def = defs.find((d) => !d.Hidden && d.Name.trim().toLowerCase() === cacheKey)
        if (!def) throw new PartyOperationError('RoleMissing', role.trim())
        this._roleDefinitionIds.set(cacheKey, def.Id)
      }
    }
    return this._roleDefinitionIds.get(cacheKey)
  }
}
