import { isVisibleToUser, toUserIds } from './userIds'

describe('toUserIds', () => {
  it('reads a multi-person field as SharePoint returns it with minimal metadata', () => {
    expect(toUserIds([9, 12])).toEqual([9, 12])
  })

  it('reads a multi-person field as SharePoint returns it with odata=verbose', () => {
    expect(toUserIds({ results: [9, 12] })).toEqual([9, 12])
  })

  it('reads a single person field', () => {
    expect(toUserIds(9)).toEqual([9])
  })

  it('accepts IDs as strings', () => {
    expect(toUserIds(['9', '12'])).toEqual([9, 12])
    expect(toUserIds('9')).toEqual([9])
  })

  it('returns no IDs for an empty field', () => {
    expect(toUserIds(undefined)).toEqual([])
    expect(toUserIds(null)).toEqual([])
    expect(toUserIds([])).toEqual([])
    expect(toUserIds({ results: [] })).toEqual([])
    expect(toUserIds('')).toEqual([])
  })

  it('skips values that are not IDs', () => {
    expect(toUserIds([9, null, 'abc', undefined, 0, 12])).toEqual([9, 12])
  })
})

describe('isVisibleToUser', () => {
  it('shows a type with no one in Visible To to everyone', () => {
    expect(isVisibleToUser([], 9)).toBe(true)
    expect(isVisibleToUser(undefined, 9)).toBe(true)
  })

  it('shows a type to the users in Visible To', () => {
    expect(isVisibleToUser([4, 9], 9)).toBe(true)
  })

  it('hides a type from users who are not in Visible To', () => {
    expect(isVisibleToUser([4, 12], 9)).toBe(false)
  })

  it('hides a limited type when the current user is unknown', () => {
    expect(isVisibleToUser([4], undefined)).toBe(false)
  })
})
