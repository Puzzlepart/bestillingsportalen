import * as strings from 'ProvisionWebPartsStrings'

import { type PartyRole, RoleKind } from '../../models/IExternalParties'
import {
  builtinRoleKind,
  type IOperationLabel,
  type IOperationState,
  type OperationStatus
} from '../../services/parties'
import { format } from '../../utils/format'

/** Built-in keys get the translated text (Bidra, Lese). A role name is shown as it is. */
export const roleText = (role: PartyRole | undefined): string => {
  const kind = builtinRoleKind(role)
  if (kind === RoleKind.Contributor) return strings.Parties.RoleContributor
  if (kind === RoleKind.Reader) return strings.Parties.RoleReader
  return (role || '').trim()
}

/** Text for one step in the progress list. */
export const operationText = (label: IOperationLabel): string => {
  const target = label.target || ''
  switch (label.action) {
    case 'check':
      return strings.Parties.OpCheck
    case 'createGroup':
      return format(strings.Parties.OpCreateGroup, target)
    case 'createLibrary':
      return format(strings.Parties.OpCreateLibrary, target)
    case 'breakInheritance':
      return format(strings.Parties.OpBreakInheritance, target)
    case 'addRole':
      return format(strings.Parties.OpAddRole, target, roleText(label.role))
    case 'changeRole':
      return format(strings.Parties.OpChangeRole, target, roleText(label.role))
    case 'removeRole':
      return format(strings.Parties.OpRemoveRole, target)
    case 'ensureExternalProjectManager':
      return format(strings.Parties.OpEnsureEpl, target, label.principal || '')
    case 'addNavigationLink':
      return format(strings.Parties.OpNavigation, target)
    case 'setIcon':
      return format(strings.Parties.OpSetIcon, target)
    case 'updateNavigationLink':
      return format(strings.Parties.OpUpdateNavigation, target)
    case 'checkParty':
      return format(strings.Parties.OpCheckParty, target)
    case 'deleteGroup':
      return format(strings.Parties.OpDeleteGroup, target)
    case 'readAccess':
      return format(strings.Parties.OpReadAccess, target)
    default:
      return target
  }
}

export const operationStatusText: Record<OperationStatus, string> = {
  pending: strings.Parties.StatusPending,
  running: strings.Parties.StatusRunning,
  done: strings.Parties.StatusDone,
  skipped: strings.Parties.StatusSkipped,
  warning: strings.Parties.StatusWarning,
  failed: strings.Parties.StatusFailed
}

/** The error for a failed step, translated when it has a known code. */
export const operationErrorText = (state: IOperationState): string | undefined => {
  if (state.status !== 'failed' && state.status !== 'warning') return undefined
  switch (state.errorCode) {
    case 'GroupExists':
      return format(strings.Parties.ErrorGroupExists, state.error)
    case 'GroupMissing':
      return format(strings.Parties.ErrorGroupMissing, state.error)
    case 'LibraryUrlInUse':
      return format(strings.Parties.ErrorLibraryUrlInUse, state.error)
    case 'LibraryTitleInUse':
      return format(strings.Parties.ErrorLibraryTitleInUse, state.error)
    case 'RoleMissing':
      return format(strings.Parties.ErrorRoleMissing, state.error)
    case 'NotAParty':
      return format(strings.Parties.ErrorNotAParty, state.error)
    case 'OwnerGroupMissing':
      return strings.Parties.ErrorOwnerGroupMissing
    case 'ReadLibraryMissing':
      return format(strings.Parties.ErrorReadLibraryMissing, state.error)
    default:
      return state.error
  }
}
