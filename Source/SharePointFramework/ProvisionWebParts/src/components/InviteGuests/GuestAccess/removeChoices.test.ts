import type { GuestRemovalStatus, IGuestRemoval } from '../../../models/IGuestRemoval'
import type { IGuestRow } from '../../../services/guestRows'
import {
  canRetry,
  getDefaultChoice,
  countFailedRemovals,
  getRemovalState,
  getRemoveChoices,
  isAwaitingResult
} from './removeChoices'

const row = (over: Partial<IGuestRow> = {}): IGuestRow => ({
  key: 'kari',
  guestUserId: 'kari_firma.example#ext#@contoso.onmicrosoft.com',
  name: 'Kari Nordmann',
  email: 'kari@firma.example',
  spGroups: [],
  inM365Group: false,
  hasSharedContent: false,
  ...over
})

const removal = (Status: GuestRemovalStatus, ResultMessage?: string): IGuestRemoval => ({
  Id: 1,
  Title: 'kari@firma.example',
  GuestUserId: 'kari_firma.example#ext#@contoso.onmicrosoft.com',
  SiteUrl: 'https://contoso.sharepoint.com/sites/alfa',
  RemovalScope: 'Site',
  Status,
  ResultMessage,
  Created: '2026-04-01T10:00:00Z'
})

const NOW = Date.parse('2026-04-01T10:30:00Z')
const AFTER_AN_HOUR = Date.parse('2026-04-01T11:00:01Z')
const ON = { enabled: true, accountDeletionEnabled: true }
const NO_DELETION = { enabled: true, accountDeletionEnabled: false }

describe('getRemoveChoices', () => {
  it('gives one choice per SharePoint group, then the site', () => {
    expect(getRemoveChoices(row({ spGroups: ['Leverandør', 'Prosjekt'] }), NO_DELETION)).toEqual([
      { scope: 'SPGroup', spGroupName: 'Leverandør' },
      { scope: 'SPGroup', spGroupName: 'Prosjekt' },
      { scope: 'Site' }
    ])
  })

  it('gives the Microsoft 365 group only to a guest known to be in it', () => {
    expect(getRemoveChoices(row({ inM365Group: true }), NO_DELETION)).toEqual([
      { scope: 'M365Group' },
      { scope: 'Site' }
    ])
  })

  it('always gives the site, also without any known group', () => {
    expect(getRemoveChoices(row(), NO_DELETION)).toEqual([{ scope: 'Site' }])
  })

  it('gives the account last, and only when deletion is on', () => {
    expect(getRemoveChoices(row(), ON)).toEqual([{ scope: 'Site' }, { scope: 'Account' }])
  })
})

describe('getDefaultChoice', () => {
  const defaultFor = (over: Partial<IGuestRow>): string | undefined =>
    getDefaultChoice(getRemoveChoices(row(over), ON))?.scope

  it('is the site when the guest is in at most one group', () => {
    expect(defaultFor({})).toBe('Site')
    expect(defaultFor({ spGroups: ['Leverandør'] })).toBe('Site')
    expect(defaultFor({ inM365Group: true })).toBe('Site')
  })

  it('is left to the owner when the guest is in several groups', () => {
    expect(defaultFor({ spGroups: ['Leverandør', 'Prosjekt'] })).toBeUndefined()
    expect(defaultFor({ spGroups: ['Leverandør'], inM365Group: true })).toBeUndefined()
  })
})

describe('getRemovalState', () => {
  it('follows the latest removal', () => {
    expect(getRemovalState(row({ latestRemoval: removal('Pending') }), NOW)).toBe('pending')
    expect(getRemovalState(row({ latestRemoval: removal('PartiallyRemoved') }), NOW)).toBe(
      'partial'
    )
    expect(getRemovalState(row({ latestRemoval: removal('Failed') }), NOW)).toBe('failed')
  })

  it('is none without a removal, and after one that is done', () => {
    expect(getRemovalState(row(), NOW)).toBe('none')
    expect(getRemovalState(row({ latestRemoval: removal('Removed') }), NOW)).toBe('none')
  })
})

describe('canRetry', () => {
  const retry = (status: GuestRemovalStatus, message?: string): boolean =>
    canRetry(row({ latestRemoval: removal(status, message) }), ON, NOW)

  it('is off when a partial result ends with the text for the administrator', () => {
    expect(retry('PartiallyRemoved', 'Ikke all tilgangen er fjernet. Kontakt administrator.')).toBe(
      false
    )
    expect(retry('PartiallyRemoved', 'Ikke alt er fjernet. Kontakt administrator.\n')).toBe(false)
  })

  it('stays on after a failed account deletion, which also mentions an administrator', () => {
    expect(
      retry(
        'PartiallyRemoved',
        'Kontoen ble ikke slettet. Prøv igjen, eller kontakt administrator.'
      )
    ).toBe(true)
  })

  it('is on for other partial results', () => {
    expect(retry('PartiallyRemoved', 'Kontakt administrator. Gjesten er her fortsatt.')).toBe(true)
    expect(retry('PartiallyRemoved')).toBe(true)
  })

  it('is always on for a failed removal', () => {
    expect(retry('Failed', 'Forbidden. Kontakt administrator.')).toBe(true)
  })

  it('is off when there is nothing to retry', () => {
    expect(canRetry(row(), ON, NOW)).toBe(false)
    expect(retry('Pending')).toBe(false)
    expect(retry('Removed')).toBe(false)
  })

  it('is on for a removal without an answer after an hour', () => {
    const unanswered = row({ latestRemoval: removal('Pending') })
    expect(getRemovalState(unanswered, AFTER_AN_HOUR)).toBe('failed')
    expect(canRetry(unanswered, ON, AFTER_AN_HOUR)).toBe(true)
  })

  it('is off for an account when account deletion is turned off', () => {
    const account = row({ latestRemoval: { ...removal('Failed'), RemovalScope: 'Account' } })
    expect(canRetry(account, ON, NOW)).toBe(true)
    expect(canRetry(account, NO_DELETION, NOW)).toBe(false)
  })
})

describe('isAwaitingResult', () => {
  it('is on for the first hour of a pending removal only', () => {
    expect(isAwaitingResult(removal('Pending'), NOW)).toBe(true)
    expect(isAwaitingResult(removal('Pending'), AFTER_AN_HOUR)).toBe(false)
    expect(isAwaitingResult(removal('Failed'), NOW)).toBe(false)
  })
})

describe('countFailedRemovals', () => {
  it('counts the guests whose row says that the removal failed', () => {
    const recent = new Date(NOW - 60 * 1000).toISOString()
    const old = new Date(NOW - 2 * 60 * 60 * 1000).toISOString()
    const rows = [
      row({}),
      row({ latestRemoval: removal('Failed') }),
      row({ latestRemoval: removal('PartiallyRemoved') }),
      row({ latestRemoval: removal('Removed') }),
      row({ latestRemoval: { ...removal('Pending'), Created: recent } }),
      row({ latestRemoval: { ...removal('Pending'), Created: old } })
    ]
    expect(countFailedRemovals(rows, NOW)).toBe(2)
    expect(countFailedRemovals([], NOW)).toBe(0)
  })
})
