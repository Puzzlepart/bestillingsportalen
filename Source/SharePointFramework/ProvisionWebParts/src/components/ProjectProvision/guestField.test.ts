import { GetField, getRequestGuests, isGuestFieldHidden } from './guestField'

/**
 * The fields in the form.
 *
 * @param hidden Fields hidden under Konfigurer felter
 * @param missing Fields the form does not have
 */
const createGetField =
  (hidden: string[] = [], missing: string[] = []): GetField =>
  (fieldName) =>
    missing.includes(fieldName) ? undefined : { hidden: hidden.includes(fieldName) }

const guests = ['ola.nordmann@example.com', 'kari.nordmann@example.com']

describe('isGuestFieldHidden', () => {
  it('shows the field when external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(), true)).toBe(false)
  })

  it('hides the field until external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(), false)).toBe(true)
  })

  it('hides the field when it is hidden under Konfigurer felter, also when external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(['guest']), true)).toBe(true)
  })

  it('hides the field when the field for external sharing is hidden', () => {
    expect(isGuestFieldHidden(createGetField(['externalSharing']), true)).toBe(true)
  })

  it('hides the field when the form does not have it', () => {
    expect(isGuestFieldHidden(createGetField([], ['guest']), true)).toBe(true)
  })
})

describe('getRequestGuests', () => {
  it('sends the guests separated by semicolons when the field is shown', () => {
    expect(getRequestGuests(createGetField(), true, guests)).toBe(
      'ola.nordmann@example.com;kari.nordmann@example.com'
    )
  })

  it('sends no guests when the field is hidden under Konfigurer felter', () => {
    expect(getRequestGuests(createGetField(['guest']), true, guests)).toBe('')
  })

  it('sends no guests when the field for external sharing is hidden', () => {
    expect(getRequestGuests(createGetField(['externalSharing']), true, guests)).toBe('')
  })

  it('sends no guests when external sharing is off', () => {
    expect(getRequestGuests(createGetField(), false, guests)).toBe('')
  })
})
