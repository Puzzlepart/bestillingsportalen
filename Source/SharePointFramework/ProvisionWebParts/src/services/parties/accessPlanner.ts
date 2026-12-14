import {
  type IAccessSnapshot,
  type IAccessTarget,
  type PartyRole,
  RoleKind
} from '../../models/IExternalParties'
import {
  accessForPrincipal,
  effectiveAssignments,
  pruneInheritedDesired,
  sameRole
} from './accessModel'

/** One SharePoint operation needed to reach the desired access. */
export type AccessStep =
  | { type: 'breakInheritance'; target: IAccessTarget }
  | { type: 'add'; target: IAccessTarget; role: PartyRole }
  | { type: 'change'; target: IAccessTarget; from: PartyRole; role: PartyRole }
  | { type: 'remove'; target: IAccessTarget }
  | { type: 'ensureExternalProjectManager'; target: IAccessTarget }

export type AccessChangeKind = 'add' | 'change' | 'remove'

export interface IAccessChange {
  kind: AccessChangeKind
  target: IAccessTarget
  role?: PartyRole
  /** The role today: a built-in key or a role name. */
  from?: PartyRole
  /** True when inheritance is broken (with copy) before the party is added. */
  breaksInheritance: boolean
}

export interface IAccessPlan {
  changes: IAccessChange[]
  steps: AccessStep[]
  /** Keys of targets that were requested but cannot be shared (protected or unknown). */
  rejected: string[]
}

export interface IPlanAccessInput {
  snapshot: IAccessSnapshot
  partyId: number
  /** Group id of the external project manager, if the group exists. */
  externalProjectManagerId?: number
  /**
   * The access the party should have after saving, per target key. A target
   * that is missing or undefined means no access.
   */
  desired: Record<string, PartyRole | undefined>
}

/**
 * Compares the party's access today with the desired access and returns the
 * changes and the SharePoint steps to get there. Pure: reads nothing and
 * changes nothing. Follows the rules in Grant-Samarbeidstilgang.ps1:
 *
 * - Protected libraries (and anything not in the snapshot) are rejected.
 * - A target that inherits gets inheritance broken with copy first, so owners,
 *   members and the external project manager keep their access.
 * - When the party is added to a target where the external project manager
 *   has no access after the break, the external project manager gets Read.
 * - Roles are compared by key (Contributor, Reader) or by name, ignoring
 *   case, so a custom role such as «Ekstern Bidra» that is unchanged is no change.
 * - Changing a role adds the new role and removes the old one.
 * - Removing access removes only the party's role assignment. Inheritance is
 *   not restored, because others may have been given access there.
 */
export const planAccessChanges = (input: IPlanAccessInput): IAccessPlan => {
  const { snapshot, partyId, externalProjectManagerId } = input
  // Targets that inherit from another chosen target get the access from it.
  const desired = pruneInheritedDesired(snapshot, input.desired)
  const current = new Map<string, PartyRole>()
  for (const a of accessForPrincipal(snapshot, partyId)) current.set(a.target.key, a.role)

  const targetByKey = new Map(snapshot.targets.map((t) => [t.key, t]))
  const changes: IAccessChange[] = []
  const steps: AccessStep[] = []
  const rejected: string[] = []

  // Keep the order of the snapshot so libraries come before their folders.
  const keys = snapshot.targets
    .map((t) => t.key)
    .filter((k) => current.has(k) || desired[k] !== undefined)
  for (const key of Object.keys(desired)) {
    if (desired[key] !== undefined && !targetByKey.has(key)) rejected.push(key)
  }

  for (const key of keys) {
    const target = targetByKey.get(key)
    const want = desired[key]
    const have = current.get(key)

    if (want === undefined) {
      if (have !== undefined) {
        changes.push({ kind: 'remove', target, from: have, breaksInheritance: false })
        steps.push({ type: 'remove', target })
      }
      continue
    }

    if (target.isProtected) {
      rejected.push(key)
      continue
    }

    if (have === undefined) {
      const breaksInheritance = !target.hasUniqueRoleAssignments
      if (breaksInheritance) steps.push({ type: 'breakInheritance', target })
      steps.push({ type: 'add', target, role: want })
      const assignmentsAfter = effectiveAssignments(snapshot, target)
      // The fixed role has its own access on the site, so the site is skipped.
      if (
        target.kind !== 'web' &&
        externalProjectManagerId !== undefined &&
        !assignmentsAfter.some((a) => a.principalId === externalProjectManagerId)
      ) {
        steps.push({ type: 'ensureExternalProjectManager', target })
      }
      changes.push({ kind: 'add', target, role: want, breaksInheritance })
      continue
    }

    if (!sameRole(have, want)) {
      changes.push({ kind: 'change', target, role: want, from: have, breaksInheritance: false })
      steps.push({ type: 'change', target, from: have, role: want })
    }
  }

  return { changes, steps, rejected }
}

/** The party's access today as a desired-access map, the starting point for editing. */
export const currentDesiredAccess = (
  snapshot: IAccessSnapshot,
  partyId: number
): Record<string, PartyRole | undefined> => {
  const result: Record<string, PartyRole | undefined> = {}
  for (const a of accessForPrincipal(snapshot, partyId)) {
    // Contribute, Read and custom roles (e.g. Ekstern Bidra) are kept as they are.
    // Stronger built-in roles (e.g. Edit) are shown as Contributor, as before.
    const stronger = a.kind !== RoleKind.None && a.role !== 'Contributor' && a.role !== 'Reader'
    result[a.target.key] = stronger ? 'Contributor' : a.role
  }
  return result
}

/**
 * The plan for «Avslutt part»: a remove for every place the party has a
 * direct role assignment (the site, libraries, folders, its own library
 * included). buildEndPartyOperations deletes the group after these steps.
 * Every assignment is counted, whatever the role, so a custom role is removed
 * too. Pure: reads nothing and changes nothing.
 */
export const planEndParty = (snapshot: IAccessSnapshot, partyId: number): IAccessPlan => {
  const changes: IAccessChange[] = []
  const steps: AccessStep[] = []
  for (const target of snapshot.targets) {
    if (!target.hasUniqueRoleAssignments) continue
    const has = (snapshot.assignments[target.key] || []).some((a) => a.principalId === partyId)
    if (!has) continue
    changes.push({ kind: 'remove', target, breaksInheritance: false })
    steps.push({ type: 'remove', target })
  }
  return { changes, steps, rejected: [] }
}
