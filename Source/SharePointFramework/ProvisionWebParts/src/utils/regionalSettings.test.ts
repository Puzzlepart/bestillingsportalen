import {
  FALLBACK_LCID,
  FALLBACK_TIME_ZONE_ID,
  getRegionalDefaults,
  getRegionalTitle,
  parseRegionalId,
  resolveRegionalSettings,
  toRegionalOptions
} from './regionalSettings'

const settings = (lcid?: unknown, timeZone?: unknown) => [
  { title: 'EnableAutoApproval', value: true },
  ...(lcid === undefined ? [] : [{ title: 'DefaultLCID', value: lcid }]),
  ...(timeZone === undefined ? [] : [{ title: 'DefaultTimeZone', value: timeZone }])
]

describe('parseRegionalId', () => {
  it('reads positive whole numbers, as text or number', () => {
    expect(parseRegionalId('1033')).toBe(1033)
    expect(parseRegionalId(' 1044 ')).toBe(1044)
    expect(parseRegionalId(4)).toBe(4)
    expect(parseRegionalId('999999999')).toBe(999999999)
  })

  it('rejects everything else', () => {
    for (const value of [
      undefined,
      null,
      '',
      '   ',
      'abc',
      '0',
      '-4',
      '10.5',
      '1e3',
      '1044 nb',
      '1 044',
      '+5',
      '007',
      '1234567890',
      1234567890,
      0,
      -1,
      2.5,
      NaN,
      '99999999999',
      true,
      false,
      {}
    ]) {
      expect(parseRegionalId(value)).toBeUndefined()
    }
  })
})

describe('getRegionalDefaults', () => {
  it('uses the values from the settings', () => {
    expect(getRegionalDefaults(settings('1033', '2'))).toEqual({ lcid: 1033, timeZoneId: 2 })
  })

  it('falls back to 1044 and 4 when the rows are missing', () => {
    expect(getRegionalDefaults(settings())).toEqual({ lcid: 1044, timeZoneId: 4 })
    expect(getRegionalDefaults([])).toEqual({ lcid: FALLBACK_LCID, timeZoneId: 4 })
    expect(getRegionalDefaults(undefined)).toEqual({
      lcid: FALLBACK_LCID,
      timeZoneId: FALLBACK_TIME_ZONE_ID
    })
  })

  it('falls back per value when a row is empty or invalid', () => {
    expect(getRegionalDefaults(settings('', '13'))).toEqual({ lcid: 1044, timeZoneId: 13 })
    expect(getRegionalDefaults(settings('1033', 'Oslo'))).toEqual({ lcid: 1033, timeZoneId: 4 })
    // The settings reader turns 'true'/'false' into booleans
    expect(getRegionalDefaults(settings(true, false))).toEqual({ lcid: 1044, timeZoneId: 4 })
  })

  it('keeps 1044 and 4 for an installation with the seeded settings', () => {
    expect(getRegionalDefaults(settings('1044', '4'))).toEqual({ lcid: 1044, timeZoneId: 4 })
  })
})

describe('resolveRegionalSettings', () => {
  const configured = settings('1033', '2')

  it('ignores the form values when choosing is off', () => {
    expect(resolveRegionalSettings(configured, { language: '1044', timeZone: '4' }, false)).toEqual(
      { lcid: 1033, timeZoneId: 2 }
    )
  })

  it('uses the choice when choosing is on', () => {
    expect(resolveRegionalSettings(configured, { language: '1044', timeZone: '4' }, true)).toEqual({
      lcid: 1044,
      timeZoneId: 4
    })
  })

  it('uses the defaults for what the user has not chosen', () => {
    expect(resolveRegionalSettings(configured, { language: '1053' }, true)).toEqual({
      lcid: 1053,
      timeZoneId: 2
    })
    expect(resolveRegionalSettings(configured, { language: null, timeZone: '' }, true)).toEqual({
      lcid: 1033,
      timeZoneId: 2
    })
  })
})

describe('toRegionalOptions', () => {
  it('maps list items to options in list order', () => {
    expect(
      toRegionalOptions(
        [
          { Title: '(UTC-12:00) International Date Line West', TimeZoneId: 39 },
          { Title: '(UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna', TimeZoneId: 4 }
        ],
        'TimeZoneId'
      )
    ).toEqual([
      { id: 39, title: '(UTC-12:00) International Date Line West' },
      { id: 4, title: '(UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna' }
    ])
  })

  it('drops items without a valid ID or title, and duplicate IDs', () => {
    expect(
      toRegionalOptions(
        [
          { Title: 'Norwegian (Bokmål)', LCID: 1044 },
          { Title: 'No ID' },
          { Title: 'Bad ID', LCID: 0 },
          { Title: '  ', LCID: 1033 },
          { Title: 'Duplicate', LCID: 1044 },
          null,
          { Title: 'English - United States', LCID: 1033 }
        ],
        'LCID'
      )
    ).toEqual([
      { id: 1044, title: 'Norwegian (Bokmål)' },
      { id: 1033, title: 'English - United States' }
    ])
  })

  it('returns no options for a missing list', () => {
    expect(toRegionalOptions(undefined, 'LCID')).toEqual([])
  })
})

describe('getRegionalTitle', () => {
  const locales = [
    { id: 1044, title: 'Norwegian (Bokmål)' },
    { id: 1033, title: 'English - United States' }
  ]

  it('finds the name for an ID', () => {
    expect(getRegionalTitle(locales, 1033)).toBe('English - United States')
  })

  it('returns undefined when the list does not have the ID', () => {
    expect(getRegionalTitle(locales, 1053)).toBeUndefined()
    expect(getRegionalTitle(undefined, 1044)).toBeUndefined()
  })
})
