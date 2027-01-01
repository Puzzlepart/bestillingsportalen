import { getGuestPerson } from './guestPerson'

describe('getGuestPerson', () => {
  it('shows the name, and keeps the address and company for the card', () => {
    expect(
      getGuestPerson({ name: 'Kari Nordmann', email: 'kari@firma.no', company: 'Firma AS' })
    ).toEqual({
      label: 'Kari Nordmann',
      initialsName: 'Kari Nordmann',
      email: 'kari@firma.no',
      company: 'Firma AS',
      description: 'Kari Nordmann, kari@firma.no, Firma AS'
    })
  })

  it.each([undefined, '', '  ', 'kari@firma.no', 'Kari@Firma.no'])(
    'shows the address once and no initials when the name is %p',
    (name) => {
      const person = getGuestPerson({ name, email: 'kari@firma.no' })
      expect(person.label.toLowerCase()).toBe('kari@firma.no')
      expect(person.initialsName).toBeUndefined()
      expect(person.email).toBeUndefined()
      expect(person.description.toLowerCase()).toBe('kari@firma.no')
    }
  )

  it('has no initials when the name is the part before the @', () => {
    const person = getGuestPerson({ name: 'bptest-1', email: 'bptest-1@firma.no' })
    expect(person.label).toBe('bptest-1')
    expect(person.initialsName).toBeUndefined()
    expect(person.email).toBe('bptest-1@firma.no')
  })

  it('handles a guest without an address', () => {
    expect(getGuestPerson({ name: 'Kari Nordmann' })).toEqual({
      label: 'Kari Nordmann',
      initialsName: 'Kari Nordmann',
      email: undefined,
      company: undefined,
      description: 'Kari Nordmann'
    })
  })
})
