// Pure logic behind the removal dialog and the guest table. Only type imports,
// so it can be tested under jest.
import type { GuestRemovalScope } from '../../../models/IGuestRemoval'
import type { IGuestRemovalSettings } from '../../../services/GuestRemovalService'
import type { IGuestRow } from '../../../services/guestRows'

export interface IRemoveChoice {
  scope: GuestRemovalScope
  spGroupName?: string
}

export type RemovalState = 'none' | 'pending' | 'partial' | 'failed'

export const isGroupChoice = (choice: IRemoveChoice): boolean =>
  choice.scope === 'SPGroup' || choice.scope === 'M365Group'

/** What the owner can remove the guest from, from the least to the most. */
export function getRemoveChoices(row: IGuestRow, settings: IGuestRemovalSettings): IRemoveChoice[] {
  const choices: IRemoveChoice[] = row.spGroups.map((spGroupName) => ({
    scope: 'SPGroup',
    spGroupName
  }))
  if (row.inM365Group) choices.push({ scope: 'M365Group' })
  choices.push({ scope: 'Site' })
  if (settings.accountDeletionEnabled) choices.push({ scope: 'Account' })
  return choices
}

/** The site, unless the guest is in several groups: then the owner has to choose. */
export function getDefaultChoice(choices: IRemoveChoice[]): IRemoveChoice | undefined {
  return choices.filter(isGroupChoice).length <= 1
    ? choices.find((c) => c.scope === 'Site')
    : undefined
}

export function getRemovalState(row: IGuestRow): RemovalState {
  switch (row.latestRemoval?.Status) {
    case 'Pending':
      return 'pending'
    case 'PartiallyRemoved':
      return 'partial'
    case 'Failed':
      return 'failed'
    default:
      return 'none'
  }
}

// The runbook ends the message with this when only an administrator can do
// something about what is left. Not translated and matched with case: a failed
// account deletion ends with «… eller kontakt administrator.» and can be retried.
const ADMINISTRATOR_ONLY = 'Kontakt administrator.'

export function canRetry(row: IGuestRow): boolean {
  const state = getRemovalState(row)
  if (state === 'failed') return true
  return (
    state === 'partial' &&
    !(row.latestRemoval?.ResultMessage || '').trim().endsWith(ADMINISTRATOR_ONLY)
  )
}
