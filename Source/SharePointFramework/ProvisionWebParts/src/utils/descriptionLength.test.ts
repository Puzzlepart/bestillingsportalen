import { isDescriptionTooLong, MAX_DESCRIPTION_LENGTH } from './descriptionLength'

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
