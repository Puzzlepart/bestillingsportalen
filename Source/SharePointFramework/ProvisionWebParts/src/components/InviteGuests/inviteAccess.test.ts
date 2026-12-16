import { getInviteGuestsView } from './inviteAccess'

describe('getInviteGuestsView', () => {
  it('shows nothing while the access check runs', () => {
    expect(getInviteGuestsView(undefined)).toBe('checking')
  })

  it('lets owners invite guests', () => {
    expect(getInviteGuestsView('Owner')).toBe('invite')
  })

  it('tells members and other users of the site that only owners can invite (F26)', () => {
    expect(getInviteGuestsView('Member')).toBe('notOwner')
    expect(getInviteGuestsView('Other')).toBe('notOwner')
  })

  it('shows nothing when the access check fails, e.g. for a guest who cannot read the site groups', () => {
    expect(getInviteGuestsView('error')).toBe('hidden')
  })
})
