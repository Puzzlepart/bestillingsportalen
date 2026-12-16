import { parseSiteClassifications } from './parseSiteClassifications'

describe('parseSiteClassifications', () => {
  it('returns no classes for an unset or empty setting', () => {
    expect(parseSiteClassifications(undefined)).toEqual([])
    expect(parseSiteClassifications(null)).toEqual([])
    expect(parseSiteClassifications('')).toEqual([])
    expect(parseSiteClassifications('  ,  , ')).toEqual([])
  })

  it('ignores values that are not text', () => {
    // The settings reader turns 'true'/'false' into booleans
    expect(parseSiteClassifications(true)).toEqual([])
    expect(parseSiteClassifications(false)).toEqual([])
    expect(parseSiteClassifications(3)).toEqual([])
  })

  it('splits a comma-separated list and trims each class', () => {
    expect(parseSiteClassifications('Åpen,Intern,Fortrolig')).toEqual([
      'Åpen',
      'Intern',
      'Fortrolig'
    ])
    expect(parseSiteClassifications(' Åpen , Intern ,Fortrolig ')).toEqual([
      'Åpen',
      'Intern',
      'Fortrolig'
    ])
  })

  it('accepts one class per line as well', () => {
    expect(parseSiteClassifications('Åpen\nIntern\r\nFortrolig')).toEqual([
      'Åpen',
      'Intern',
      'Fortrolig'
    ])
  })

  it('drops empty entries and duplicates, keeping the first occurrence', () => {
    expect(parseSiteClassifications('Åpen,,Intern,Åpen')).toEqual(['Åpen', 'Intern'])
  })

  it('normalizes decomposed letters, so Å typed as A + ring is the same class', () => {
    const decomposed = 'Åpen'
    const [result] = parseSiteClassifications(decomposed)
    expect(result).toBe('Åpen')
    expect(parseSiteClassifications(`Åpen,${decomposed}`)).toEqual(['Åpen'])
  })
})
