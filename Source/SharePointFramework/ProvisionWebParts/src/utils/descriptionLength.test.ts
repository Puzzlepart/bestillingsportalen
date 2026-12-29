import {
  isDescriptionTooLong,
  MAX_DESCRIPTION_LENGTH,
  tooLongDescriptionStopsSaving
} from './descriptionLength'

describe('isDescriptionTooLong', () => {
  it('accepts up to 1024 characters, the limit in Microsoft Graph', () => {
    expect(MAX_DESCRIPTION_LENGTH).toBe(1024)
    expect(isDescriptionTooLong('a'.repeat(1024))).toBe(false)
  })

  it('rejects more than 1024 characters', () => {
    expect(isDescriptionTooLong('a'.repeat(1025))).toBe(true)
  })

  it('leaves an empty or missing description to the required check', () => {
    expect(isDescriptionTooLong('')).toBe(false)
    expect(isDescriptionTooLong(undefined)).toBe(false)
    expect(isDescriptionTooLong(null)).toBe(false)
  })
})

describe('tooLongDescriptionStopsSaving', () => {
  const short = 'a'.repeat(1024)
  const long = 'a'.repeat(1025)

  it('stops saving when the typed text is too long, before the column has it', () => {
    expect(tooLongDescriptionStopsSaving({ hidden: false }, long, short)).toBe(true)
  })

  it('stops saving until the column has the shortened text, since the column is what is sent', () => {
    expect(tooLongDescriptionStopsSaving({ hidden: false }, short, long)).toBe(true)
  })

  it('lets a description within the limit through', () => {
    expect(tooLongDescriptionStopsSaving({ hidden: false }, short, short)).toBe(false)
  })

  it('does not stop saving when the field is hidden, since the requester cannot fix it', () => {
    expect(tooLongDescriptionStopsSaving({ hidden: true }, long, long)).toBe(false)
    expect(tooLongDescriptionStopsSaving(undefined, long, long)).toBe(false)
  })
})
