import type { IAccessTarget, PartyRole, RoleKind } from '../../models/IExternalParties'
import type { IAccessPlan } from './accessPlanner'
import { roleMatches } from './accessModel'
import type { IOperation } from './operationRunner'
import type { INewPartyDefinition } from './partyNaming'
import { normalizePartyIcon, withoutPartyIcon, withPartyIcon } from './partyIcons'
import { PARTY_MARKER_PREFIX, setPartyIcon } from './partyMarker'

/** A library, or a folder in a library, that role assignments are set on. */
export interface ISecurableRef {
  listId: string
  itemId?: number
  /** The site itself. listId and itemId are not used. */
  web?: boolean
}

/**
 * The SharePoint writes the web part needs. Implemented by
 * PartiesProvisioningService. Kept as an interface so the operations can be
 * tested without SharePoint.
 */
export interface IPartiesWriter {
  findGroup(title: string): Promise<{ id: number; description: string } | undefined>
  /** Creates the group, makes the owner group its owner and removes the creator as member. */
  createGroup(title: string, description: string): Promise<number>
  /** Makes the site's owner group the owner of the group. True when the owner changed. */
  ensureGroupOwner(groupId: number): Promise<boolean>
  findLibrary(
    serverRelativeUrl: string
  ): Promise<{ id: string; title: string; description: string } | undefined>
  /** A library on the site by URL name (e.g. SitePages) or title. */
  findLibraryByName(
    name: string
  ): Promise<{ id: string; title: string; serverRelativeUrl: string } | undefined>
  /** True when another library than the one at exceptUrl has the title. */
  libraryTitleInUse(title: string, exceptUrl: string): Promise<boolean>
  createLibrary(urlName: string, title: string, description: string): Promise<string>
  setLibraryTitle(listId: string, title: string): Promise<void>
  /** Creates the folders that are missing in the library root. Returns the number created. */
  ensureFolders(listId: string, names: string[]): Promise<number>
  hasUniqueRoleAssignments(ref: ISecurableRef): Promise<boolean>
  /** Breaks inheritance with copy and removes the direct access SharePoint gives the creator. */
  breakInheritance(ref: ISecurableRef): Promise<void>
  /** Roles the principal has directly on the object (hidden roles left out). */
  getRoles(ref: ISecurableRef, principalId: number): Promise<{ kind: RoleKind; name: string }[]>
  /**
   * Gives the principal the role: a built-in key (Contributor, Reader) or the
   * name of a role definition on the site. Throws a PartyOperationError with
   * the code RoleMissing when the site has no role with that name.
   */
  addRole(ref: ISecurableRef, principalId: number, role: PartyRole): Promise<void>
  /**
   * Checks that the site has the role, before anything is removed. Throws a
   * PartyOperationError with the code RoleMissing when it does not.
   */
  ensureRoleExists(role: PartyRole): Promise<void>
  /** Removes all the principal's roles on the object. */
  removePrincipal(ref: ISecurableRef, principalId: number): Promise<void>
  /** Adds the link under the heading. Creates the heading when it is missing. */
  ensureNavigationLink(heading: string, title: string, url: string): Promise<boolean>
  updateGroupDescription(groupId: number, description: string): Promise<void>
  /** The first quick launch link to the URL, on the top level or under a heading. */
  findNavigationLink(url: string): Promise<INavigationLinkRef | undefined>
  setNavigationLinkTitle(link: INavigationLinkRef, title: string): Promise<void>
  /** Deletes the SharePoint group. Its role assignments go with it. */
  deleteGroup(groupId: number): Promise<void>
}

/** A quick launch link. parentId is the heading it is under, when it has one. */
export interface INavigationLinkRef {
  id: number
  parentId?: number
  title: string
}

/** A group by id and title. The title is written to the activity log. */
export interface IPrincipalRef {
  id: number
  title: string
  /** Short name shown in the UI, e.g. «Ekstern prosjektleder». Defaults to the title. */
  name?: string
}

/** Error with a code the UI can translate. */
export class PartyOperationError extends Error {
  constructor(
    public readonly code:
      | 'GroupExists'
      | 'GroupMissing'
      | 'LibraryUrlInUse'
      | 'LibraryTitleInUse'
      | 'RoleMissing'
      | 'NotAParty'
      | 'OwnerGroupMissing'
      | 'ReadLibraryMissing',
    message: string
  ) {
    super(message)
    this.name = 'PartyOperationError'
  }
}

/** A problem that is shown on the step without stopping the run, because nothing was changed. */
export class PartyOperationWarning extends PartyOperationError {
  public readonly warning = true
}

const hasMarker = (description: string | undefined): boolean =>
  (description || '').startsWith(PARTY_MARKER_PREFIX)

const toRef = (target: IAccessTarget): ISecurableRef =>
  target.kind === 'web'
    ? { listId: '', web: true }
    : { listId: target.listId, itemId: target.kind === 'folder' ? target.itemId : undefined }

const targetType = (target: IAccessTarget): 'Site' | 'Library' | 'Folder' =>
  target.kind === 'web' ? 'Site' : target.kind === 'folder' ? 'Folder' : 'Library'

export interface INewPartyContext {
  groupId?: number
  listId?: string
}

/**
 * Operations for a new party, in the order of New-Samarbeidspart.ps1: check
 * names, group, own library with folders, break inheritance with copy, the
 * party's role, the external project manager, and a quick launch link. The
 * group id and library id are written to the context for the next step.
 */
export const buildNewPartyOperations = (
  writer: IPartiesWriter,
  definition: INewPartyDefinition,
  options: {
    externalProjectManager?: IPrincipalRef
    navigationHeading?: string
    /**
     * False when the site has no owner group to make the group's owner. The
     * first step then stops before anything is created. Undefined skips the check.
     */
    hasOwnerGroup?: boolean
    /**
     * Libraries where the party gets Read when it is created, from the type's
     * readLibraries. One step each.
     */
    readLibraries?: string[]
  },
  context: INewPartyContext = {}
): IOperation[] => {
  const { groupTitle, library } = definition
  const ops: IOperation[] = [
    {
      id: 'check',
      label: { action: 'check', target: definition.name },
      run: async () => {
        if (options.hasOwnerGroup === false) {
          throw new PartyOperationError('OwnerGroupMissing', groupTitle)
        }
        const group = await writer.findGroup(groupTitle)
        if (group && !hasMarker(group.description)) {
          throw new PartyOperationError('GroupExists', groupTitle)
        }
        if (library) {
          const existing = await writer.findLibrary(library.serverRelativeUrl)
          if (existing && !hasMarker(existing.description)) {
            throw new PartyOperationError('LibraryUrlInUse', library.serverRelativeUrl)
          }
          if (await writer.libraryTitleInUse(library.title, library.serverRelativeUrl)) {
            throw new PartyOperationError('LibraryTitleInUse', library.title)
          }
        }
        return 'done'
      }
    },
    {
      id: 'group',
      label: { action: 'createGroup', target: groupTitle },
      log: { targetType: 'Group', principal: groupTitle },
      run: async () => {
        const existing = await writer.findGroup(groupTitle)
        if (existing) {
          context.groupId = existing.id
          // Groups created before the owner was set correctly get the owner group now.
          return (await writer.ensureGroupOwner(existing.id)) ? 'done' : 'skipped'
        }
        context.groupId = await writer.createGroup(groupTitle, definition.groupDescription)
        return 'done'
      }
    }
  ]
  for (const name of options.readLibraries || []) {
    ops.push({
      id: `read-${name}`,
      label: { action: 'readAccess', target: name },
      log: { targetType: 'Library', targetUrl: name, principal: groupTitle, role: 'Reader' },
      run: async () => {
        const target = await writer.findLibraryByName(name)
        if (!target) throw new PartyOperationWarning('ReadLibraryMissing', name)
        const ref: ISecurableRef = { listId: target.id }
        // Any role there already gives at least Read, so nothing is added.
        if ((await writer.getRoles(ref, context.groupId)).length > 0) return 'skipped'
        // Inheritance is broken with copy, so nobody else loses access.
        if (!(await writer.hasUniqueRoleAssignments(ref))) await writer.breakInheritance(ref)
        await writer.addRole(ref, context.groupId, 'Reader')
        return 'done'
      }
    })
  }
  if (!library) return ops

  const ref = (): ISecurableRef => ({ listId: context.listId })
  ops.push(
    {
      id: 'library',
      label: { action: 'createLibrary', target: library.title },
      log: { targetType: 'Library', targetUrl: library.serverRelativeUrl },
      run: async () => {
        const existing = await writer.findLibrary(library.serverRelativeUrl)
        context.listId = existing
          ? existing.id
          : await writer.createLibrary(library.urlName, library.title, library.description)
        // A library is created with the URL name as title and renamed right after.
        // A run that stopped in between left it with the URL name: finish the rename.
        // A title an owner has chosen is kept.
        const renamed =
          !!existing &&
          existing.title.toLowerCase() === library.urlName.toLowerCase() &&
          existing.title !== library.title
        if (renamed) await writer.setLibraryTitle(existing.id, library.title)
        const created = await writer.ensureFolders(context.listId, library.folders)
        return existing && !renamed && created === 0 ? 'skipped' : 'done'
      }
    },
    {
      id: 'library-break',
      label: { action: 'breakInheritance', target: library.title },
      log: { targetType: 'Library', targetUrl: library.serverRelativeUrl },
      run: async () => {
        if (await writer.hasUniqueRoleAssignments(ref())) return 'skipped'
        await writer.breakInheritance(ref())
        return 'done'
      }
    },
    {
      id: 'library-role',
      label: { action: 'addRole', target: library.title, role: library.role },
      log: {
        targetType: 'Library',
        targetUrl: library.serverRelativeUrl,
        principal: groupTitle,
        role: library.role
      },
      run: async () => {
        const roles = await writer.getRoles(ref(), context.groupId)
        if (roles.some((r) => roleMatches(r, library.role))) return 'skipped'
        await writer.addRole(ref(), context.groupId, library.role)
        return 'done'
      }
    }
  )
  if (options.externalProjectManager) {
    const epl = options.externalProjectManager
    ops.push({
      id: 'library-epl',
      label: {
        action: 'ensureExternalProjectManager',
        target: library.title,
        principal: epl.name || epl.title
      },
      log: {
        targetType: 'Library',
        targetUrl: library.serverRelativeUrl,
        principal: epl.title,
        role: 'Reader'
      },
      run: async () => {
        if ((await writer.getRoles(ref(), epl.id)).length > 0) return 'skipped'
        await writer.addRole(ref(), epl.id, 'Reader')
        return 'done'
      }
    })
  }
  if (options.navigationHeading) {
    ops.push({
      id: 'navigation',
      label: { action: 'addNavigationLink', target: library.title },
      log: { targetType: 'Navigation', targetUrl: library.serverRelativeUrl },
      run: async () =>
        (await writer.ensureNavigationLink(
          options.navigationHeading,
          library.navigationTitle,
          library.serverRelativeUrl
        ))
          ? 'done'
          : 'skipped'
    })
  }
  return ops
}

/**
 * Operations for an access plan from planAccessChanges. Each step checks the
 * current state first, so a plan can be run again after a failure.
 */
export const buildAccessOperations = (
  writer: IPartiesWriter,
  plan: IAccessPlan,
  party: IPrincipalRef,
  externalProjectManager?: IPrincipalRef
): IOperation[] =>
  plan.steps.map((step, i): IOperation => {
    const target = step.target
    const ref = toRef(target)
    const log = { targetType: targetType(target), targetUrl: target.key, principal: party.title }
    const id = `${i}-${step.type}`
    switch (step.type) {
      case 'breakInheritance':
        return {
          id,
          label: { action: 'breakInheritance', target: target.title },
          log: { targetType: log.targetType, targetUrl: log.targetUrl },
          run: async () => {
            if (await writer.hasUniqueRoleAssignments(ref)) return 'skipped'
            await writer.breakInheritance(ref)
            return 'done'
          }
        }
      case 'add':
        return {
          id,
          label: { action: 'addRole', target: target.title, role: step.role },
          log: { ...log, role: step.role },
          run: async () => {
            const roles = await writer.getRoles(ref, party.id)
            if (roles.some((r) => roleMatches(r, step.role))) return 'skipped'
            await writer.addRole(ref, party.id, step.role)
            return 'done'
          }
        }
      case 'change':
        return {
          id,
          label: { action: 'changeRole', target: target.title, role: step.role },
          log: { ...log, role: step.role },
          run: async () => {
            // Done when the party has exactly the new role and nothing else.
            const roles = await writer.getRoles(ref, party.id)
            if (roles.length === 1 && roleMatches(roles[0], step.role)) return 'skipped'
            // A missing role must fail before the party loses the access it has.
            await writer.ensureRoleExists(step.role)
            if (roles.length > 0) await writer.removePrincipal(ref, party.id)
            await writer.addRole(ref, party.id, step.role)
            return 'done'
          }
        }
      case 'remove':
        return {
          id,
          label: { action: 'removeRole', target: target.title },
          log,
          run: async () => {
            if ((await writer.getRoles(ref, party.id)).length === 0) return 'skipped'
            await writer.removePrincipal(ref, party.id)
            return 'done'
          }
        }
      case 'ensureExternalProjectManager':
        return {
          id,
          label: {
            action: 'ensureExternalProjectManager',
            target: target.title,
            principal: externalProjectManager?.name || externalProjectManager?.title
          },
          log: {
            targetType: log.targetType,
            targetUrl: log.targetUrl,
            principal: externalProjectManager?.title,
            role: 'Reader' as PartyRole
          },
          run: async () => {
            if (!externalProjectManager) return 'skipped'
            const eplId = externalProjectManager.id
            if ((await writer.getRoles(ref, eplId)).length > 0) return 'skipped'
            await writer.addRole(ref, eplId, 'Reader')
            return 'done'
          }
        }
    }
  })

/**
 * Operations that set, change or remove the icon of a party that exists. The
 * icon is saved in the group description. The menu link to the party's own
 * library gets the icon in front of its title, when the link is there: the
 * rest of the title is kept, so a link an owner has renamed keeps its name.
 */
export const buildSetIconOperations = (
  writer: IPartiesWriter,
  party: { title: string; name: string; icon?: string },
  icon: string | undefined,
  ownLibraryUrl?: string
): IOperation[] => {
  const next = normalizePartyIcon(icon)
  const ops: IOperation[] = [
    {
      id: 'icon',
      label: { action: 'setIcon', target: party.name },
      log: { targetType: 'Group', principal: party.title },
      run: async () => {
        const group = await writer.findGroup(party.title)
        if (!group) throw new PartyOperationError('GroupMissing', party.title)
        const description = setPartyIcon(group.description, next)
        if (description === group.description) return 'skipped'
        await writer.updateGroupDescription(group.id, description)
        return 'done'
      }
    }
  ]
  if (ownLibraryUrl) {
    ops.push({
      id: 'navigation',
      label: { action: 'updateNavigationLink', target: party.name },
      log: { targetType: 'Navigation', targetUrl: ownLibraryUrl },
      run: async () => {
        const link = await writer.findNavigationLink(ownLibraryUrl)
        if (!link) return 'skipped'
        // The new icon is removed too, so a second run never doubles it.
        const base = withoutPartyIcon(next, withoutPartyIcon(party.icon, link.title))
        const title = withPartyIcon(next, base)
        if (title === link.title) return 'skipped'
        await writer.setNavigationLinkTitle(link, title)
        return 'done'
      }
    })
  }
  return ops
}

/**
 * Operations for «Avslutt part»: a check that the group is a party, the
 * removes from planEndParty, then the group is deleted. Only a group with the
 * party marker and the same id is touched, never the fixed role or a plain
 * group. A group that is already gone gives skipped, so the list can be run
 * again after a failure. The party's own library and menu link are kept.
 */
export const buildEndPartyOperations = (
  writer: IPartiesWriter,
  plan: IAccessPlan,
  party: IPrincipalRef,
  externalProjectManagerId?: number
): IOperation[] => {
  const name = party.name || party.title
  /** The group when it is this party, undefined when it is gone. Throws for anything else. */
  const partyGroup = async (): Promise<{ id: number } | undefined> => {
    if (party.id === externalProjectManagerId) {
      throw new PartyOperationError('NotAParty', party.title)
    }
    const group = await writer.findGroup(party.title)
    if (!group) return undefined
    if (group.id !== party.id || !hasMarker(group.description)) {
      throw new PartyOperationError('NotAParty', party.title)
    }
    return group
  }
  return [
    {
      id: 'check-party',
      label: { action: 'checkParty', target: name },
      run: async () => ((await partyGroup()) ? 'done' : 'skipped')
    },
    ...buildAccessOperations(writer, plan, party),
    {
      id: 'delete-group',
      label: { action: 'deleteGroup', target: name },
      log: { targetType: 'Group', principal: party.title },
      run: async () => {
        const group = await partyGroup()
        if (!group) return 'skipped'
        await writer.deleteGroup(group.id)
        return 'done'
      }
    }
  ]
}
