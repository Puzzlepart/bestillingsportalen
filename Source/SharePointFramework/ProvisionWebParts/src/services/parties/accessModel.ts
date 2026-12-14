import {
  type IAccessSnapshot,
  type IAccessTarget,
  type IPrincipalAccess,
  type IRoleAssignment,
  type PartyRole,
  RoleKind
} from '../../models/IExternalParties'

/** Order of strength between role kinds. Higher wins when a principal has several. */
const ROLE_STRENGTH: Record<number, number> = {
  [RoleKind.None]: 0,
  [RoleKind.Guest]: 1,
  [RoleKind.Reader]: 2,
  [RoleKind.Contributor]: 3,
  [RoleKind.WebDesigner]: 4,
  [RoleKind.Editor]: 5,
  [RoleKind.Administrator]: 6
}

/**
 * Custom role definitions (e.g. «Ekstern Bidra») have the kind None. They are
 * ranked between Read and Contribute: stronger than Read, so a party with
 * Read and Ekstern Bidra is shown with Ekstern Bidra, and weaker than the
 * built-in roles that can change the site.
 */
const CUSTOM_ROLE_STRENGTH = 2.5

const roleStrength = (role: { kind: RoleKind; name: string }): number =>
  role.kind === RoleKind.None
    ? role.name
      ? CUSTOM_ROLE_STRENGTH
      : 0
    : (ROLE_STRENGTH[role.kind] ?? 0)

/** True when the role gives access: a built-in role or a named custom role. */
export const hasRole = (
  role: { kind: RoleKind; name: string } | undefined
): role is { kind: RoleKind; name: string } =>
  !!role && (role.kind !== RoleKind.None || !!role.name)

/** The kind of a built-in role key (any case), or undefined for a role name. */
export const builtinRoleKind = (role: PartyRole | undefined): RoleKind | undefined => {
  const key = (role || '').trim().toLowerCase()
  if (key === 'contributor') return RoleKind.Contributor
  if (key === 'reader') return RoleKind.Reader
  return undefined
}

/** Built-in keys in their canonical case, names trimmed. */
export const normalizePartyRole = (role: PartyRole): PartyRole => {
  const kind = builtinRoleKind(role)
  if (kind === RoleKind.Contributor) return 'Contributor'
  if (kind === RoleKind.Reader) return 'Reader'
  return (role || '').trim()
}

/** The party role for a role SharePoint returned: the key for Contribute and Read, else the name. */
export const toPartyRole = (role: { kind: RoleKind; name: string }): PartyRole => {
  if (role.kind === RoleKind.Contributor) return 'Contributor'
  if (role.kind === RoleKind.Reader) return 'Reader'
  return role.name
}

/** True when two party roles are the same: the same key or name, ignoring case. */
export const sameRole = (a: PartyRole | undefined, b: PartyRole | undefined): boolean =>
  a !== undefined &&
  b !== undefined &&
  normalizePartyRole(a).toLowerCase() === normalizePartyRole(b).toLowerCase()

/**
 * True when a role SharePoint returned is the party role: by kind for the
 * built-in keys, by name (ignoring case) for the rest.
 */
export const roleMatches = (have: { kind: RoleKind; name: string }, want: PartyRole): boolean => {
  const kind = builtinRoleKind(want)
  if (kind !== undefined) return have.kind === kind
  return !!have.name && have.name.trim().toLowerCase() === want.trim().toLowerCase()
}

interface IRawRoleAssignment {
  PrincipalId: number
  Member?: { Title?: string; PrincipalType?: number }
  RoleDefinitionBindings?: { Name: string; RoleTypeKind: number; Hidden?: boolean }[]
}

/**
 * Maps role assignments from the REST API to the web part model. Hidden role
 * definitions ("Limited Access") are left out, and principals with only hidden
 * roles are dropped.
 */
export const toRoleAssignments = (raw: IRawRoleAssignment[]): IRoleAssignment[] =>
  (raw || [])
    .map((ra) => ({
      principalId: ra.PrincipalId,
      principalTitle: ra.Member?.Title || '',
      principalType: ra.Member?.PrincipalType ?? 0,
      roles: (ra.RoleDefinitionBindings || [])
        .filter((rd) => !rd.Hidden && rd.RoleTypeKind !== RoleKind.Guest)
        .map((rd) => ({ name: rd.Name, kind: rd.RoleTypeKind as RoleKind }))
    }))
    .filter((ra) => ra.roles.length > 0)

/**
 * Returns the strongest role in a list, or None with an empty name. A custom
 * role (kind None with a name) counts as access, see CUSTOM_ROLE_STRENGTH.
 */
export const strongestRole = (roles: { kind: RoleKind; name: string }[]) =>
  roles.reduce<{ kind: RoleKind; name: string }>(
    (best, r) => (roleStrength(r) > roleStrength(best) ? r : best),
    { kind: RoleKind.None, name: '' }
  )

/**
 * The role assignments that apply to a target: its own if it has unique role
 * assignments, otherwise the parent library's if that has, otherwise the web's.
 */
export const effectiveAssignments = (
  snapshot: IAccessSnapshot,
  target: IAccessTarget
): IRoleAssignment[] => {
  if (target.hasUniqueRoleAssignments) return snapshot.assignments[target.key] || []
  if (target.kind === 'folder' && target.parentKey) {
    const parent = snapshot.targets.find((t) => t.key === target.parentKey)
    if (parent && parent.hasUniqueRoleAssignments) return snapshot.assignments[parent.key] || []
  }
  return snapshot.webAssignments
}

/**
 * Direct access a principal has on libraries and first-level folders with
 * unique role assignments. Targets that inherit are not listed, because the
 * access there comes from the parent.
 */
export const accessForPrincipal = (
  snapshot: IAccessSnapshot,
  principalId: number
): IPrincipalAccess[] => {
  const result: IPrincipalAccess[] = []
  for (const target of snapshot.targets) {
    if (!target.hasUniqueRoleAssignments) continue
    const ra = (snapshot.assignments[target.key] || []).find((a) => a.principalId === principalId)
    if (!ra) continue
    const best = strongestRole(ra.roles)
    if (!hasRole(best)) continue
    result.push({ target, role: toPartyRole(best), kind: best.kind, roleName: best.name })
  }
  return result
}

/** The strongest role a principal has directly on the web, or None. */
export const webRoleForPrincipal = (snapshot: IAccessSnapshot, principalId: number) => {
  const ra = snapshot.webAssignments.find((a) => a.principalId === principalId)
  return ra ? strongestRole(ra.roles) : { kind: RoleKind.None, name: '' }
}

/** Libraries and folders with unique role assignments, where the principal has no access. */
export const brokenTargetsWithoutPrincipal = (
  snapshot: IAccessSnapshot,
  principalId: number
): IAccessTarget[] =>
  snapshot.targets.filter(
    (t) =>
      t.kind !== 'web' &&
      t.hasUniqueRoleAssignments &&
      !(snapshot.assignments[t.key] || []).some((a) => a.principalId === principalId)
  )

/** The target a target inherits from: folder → library, library → site, site → none. */
export const parentTarget = (
  snapshot: IAccessSnapshot,
  target: IAccessTarget
): IAccessTarget | undefined => {
  if (target.kind === 'folder') return snapshot.targets.find((t) => t.key === target.parentKey)
  if (target.kind === 'library') return snapshot.targets.find((t) => t.kind === 'web')
  return undefined
}

/**
 * The chosen target a target gets its access from through inheritance, with
 * the role, or undefined. Walks up while the target inherits: a folder that
 * inherits from a chosen library, or a library (and its inheriting folders)
 * that inherits from the chosen site. Stops at the first parent with unique
 * role assignments that is not chosen.
 */
export const inheritedFrom = (
  snapshot: IAccessSnapshot,
  target: IAccessTarget,
  desired: Record<string, PartyRole | undefined>
): { target: IAccessTarget; role: PartyRole } | undefined => {
  let current = target
  while (!current.hasUniqueRoleAssignments) {
    const parent = parentTarget(snapshot, current)
    if (!parent) return undefined
    const role = desired[parent.key]
    if (role !== undefined) return { target: parent, role }
    current = parent
  }
  return undefined
}

/**
 * Removes choices for targets that inherit from another chosen target. They
 * get the access through inheritance, so choosing them as well would break
 * inheritance for nothing.
 */
export const pruneInheritedDesired = (
  snapshot: IAccessSnapshot,
  desired: Record<string, PartyRole | undefined>
): Record<string, PartyRole | undefined> => {
  const result: Record<string, PartyRole | undefined> = { ...desired }
  for (const target of snapshot.targets) {
    if (result[target.key] !== undefined && inheritedFrom(snapshot, target, desired)) {
      delete result[target.key]
    }
  }
  return result
}

export interface IAccessSummary {
  /** Libraries the principal has access to. */
  libraries: IPrincipalAccess[]
  /** First-level folders the principal has access to. */
  folders: IPrincipalAccess[]
}

export const summarizeAccess = (access: IPrincipalAccess[]): IAccessSummary => ({
  libraries: access.filter((a) => a.target.kind === 'library'),
  folders: access.filter((a) => a.target.kind === 'folder')
})
