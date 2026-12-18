import {
  GetField,
  getRequestGuests,
  IExternalSharingState,
  isExternalSharingFieldHidden,
  isExternalSharingRequested,
  isGuestFieldHidden,
  markHiddenGuestField
} from './externalSharing'
import { IProvisionField } from './types'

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

/** A type that allows external sharing, with external sharing on in the form. */
const sharingOn: IExternalSharingState = { typeAllowsExternalSharing: true, externalSharing: true }

/** A type that allows external sharing, with external sharing off in the form. */
const sharingOff: IExternalSharingState = {
  typeAllowsExternalSharing: true,
  externalSharing: false
}

/**
 * A type with External Sharing = No. The form has external sharing on, as it
 * does when `EnableExternalSharingByDefault` is true.
 */
const typeWithoutSharing: IExternalSharingState = {
  typeAllowsExternalSharing: false,
  externalSharing: true
}

const guests = ['ola.nordmann@example.com', 'kari.nordmann@example.com']

describe('isExternalSharingRequested', () => {
  it('asks for external sharing when it is on', () => {
    expect(isExternalSharingRequested(sharingOn)).toBe(true)
  })

  it('does not ask for external sharing when it is off', () => {
    expect(isExternalSharingRequested(sharingOff)).toBe(false)
  })

  it('never asks for external sharing for a type with External Sharing = No', () => {
    expect(isExternalSharingRequested(typeWithoutSharing)).toBe(false)
  })
})

describe('isExternalSharingFieldHidden', () => {
  it('shows the field for a type that allows external sharing', () => {
    expect(isExternalSharingFieldHidden(createGetField(), true)).toBe(false)
  })

  it('hides the field for a type with External Sharing = No', () => {
    expect(isExternalSharingFieldHidden(createGetField(), false)).toBe(true)
  })

  it('hides the field when it is hidden under Konfigurer felter', () => {
    expect(isExternalSharingFieldHidden(createGetField(['externalSharing']), true)).toBe(true)
  })
})

describe('isGuestFieldHidden', () => {
  it('shows the field when external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(), sharingOn)).toBe(false)
  })

  it('hides the field until external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(), sharingOff)).toBe(true)
  })

  it('hides the field when it is hidden under Konfigurer felter, also when external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(['guest']), sharingOn)).toBe(true)
  })

  it('hides the field when the field for external sharing is hidden', () => {
    expect(isGuestFieldHidden(createGetField(['externalSharing']), sharingOn)).toBe(true)
  })

  it('hides the field for a type with External Sharing = No, also when external sharing is on', () => {
    expect(isGuestFieldHidden(createGetField(), typeWithoutSharing)).toBe(true)
  })

  it('hides the field when the form does not have it', () => {
    expect(isGuestFieldHidden(createGetField([], ['guest']), sharingOn)).toBe(true)
  })
})

describe('getRequestGuests', () => {
  it('sends the guests separated by semicolons when the field is shown', () => {
    expect(getRequestGuests(createGetField(), sharingOn, guests)).toBe(
      'ola.nordmann@example.com;kari.nordmann@example.com'
    )
  })

  it('sends no guests when the field is hidden under Konfigurer felter', () => {
    expect(getRequestGuests(createGetField(['guest']), sharingOn, guests)).toBe('')
  })

  it('sends no guests when the field for external sharing is hidden', () => {
    expect(getRequestGuests(createGetField(['externalSharing']), sharingOn, guests)).toBe('')
  })

  it('sends no guests when external sharing is off', () => {
    expect(getRequestGuests(createGetField(), sharingOff, guests)).toBe('')
  })

  it('sends no guests for a type with External Sharing = No', () => {
    expect(getRequestGuests(createGetField(), typeWithoutSharing, guests)).toBe('')
  })
})

describe('markHiddenGuestField', () => {
  const field = (fieldName: string, required = false): IProvisionField => ({
    order: 0,
    fieldName,
    displayName: fieldName,
    required,
    hidden: false
  })
  const fields = [field('name', true), field('externalSharing'), field('guest', true)]
  const guestField = (result: IProvisionField[]) => result.find((f) => f.fieldName === 'guest')

  it('marks a required Gjest(er) field hidden until external sharing is on, so it does not block saving', () => {
    expect(guestField(markHiddenGuestField(fields, sharingOff))).toMatchObject({
      required: true,
      hidden: true
    })
  })

  it('marks the Gjest(er) field hidden for a type with External Sharing = No', () => {
    expect(guestField(markHiddenGuestField(fields, typeWithoutSharing))?.hidden).toBe(true)
  })

  it('leaves the Gjest(er) field as it is when the form shows it', () => {
    expect(guestField(markHiddenGuestField(fields, sharingOn))).toEqual(field('guest', true))
  })

  it('leaves the other fields as they are', () => {
    const result = markHiddenGuestField(fields, sharingOff)
    expect(result.filter((f) => f.fieldName !== 'guest')).toEqual(
      fields.filter((f) => f.fieldName !== 'guest')
    )
  })
})
