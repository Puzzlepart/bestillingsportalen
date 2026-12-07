import { buildPartyDescription, parsePartyIcon, parsePartyType, setPartyIcon } from './partyMarker'

describe('partyMarker', () => {
  it('builds a description that parses back to the type', () => {
    const description = buildPartyDescription('Leverandør', 'Opprettet av Samarbeidsparter.')
    expect(description).toBe('Samarbeidspart: Leverandør. Opprettet av Samarbeidsparter.')
    expect(parsePartyType(description)).toBe('Leverandør')
  })

  it('reads descriptions written by the PowerShell prototype', () => {
    expect(parsePartyType('Samarbeidspart: Konsulent. Opprettet med New-Samarbeidspart.ps1.')).toBe(
      'Konsulent'
    )
  })

  it('builds a description with an icon that parses back to type and icon', () => {
    const description = buildPartyDescription('Leverandør', 'Opprettet med Samarbeidsparter.', '🏗️')
    expect(description).toBe(
      'Samarbeidspart: Leverandør. Ikon: 🏗️. Opprettet med Samarbeidsparter.'
    )
    expect(parsePartyType(description)).toBe('Leverandør')
    expect(parsePartyIcon(description)).toBe('🏗️')
    expect(parsePartyIcon(buildPartyDescription('Leverandør', undefined, '🟦'))).toBe('🟦')
  })

  it('has no icon without the icon part or without the marker', () => {
    expect(parsePartyIcon('Samarbeidspart: Konsulent. Opprettet med New-Samarbeidspart.ps1.')).toBe(
      undefined
    )
    expect(parsePartyIcon('Eiere. Ikon: 🚚.')).toBeUndefined()
    expect(parsePartyIcon(undefined)).toBeUndefined()
  })

  it('returns undefined for groups without the marker', () => {
    expect(parsePartyType(undefined)).toBeUndefined()
    expect(parsePartyType('')).toBeUndefined()
    expect(parsePartyType('Eiere av prosjektet')).toBeUndefined()
    expect(parsePartyType('Samarbeidspart: .')).toBeUndefined()
  })

  it('sets, changes and removes the icon in a description', () => {
    const plain = 'Samarbeidspart: Konsulent. Opprettet med New-Samarbeidspart.ps1.'
    const withIcon = setPartyIcon(plain, '📐')
    expect(withIcon).toBe(
      'Samarbeidspart: Konsulent. Ikon: 📐. Opprettet med New-Samarbeidspart.ps1.'
    )
    expect(setPartyIcon(withIcon, '🟩')).toBe(
      'Samarbeidspart: Konsulent. Ikon: 🟩. Opprettet med New-Samarbeidspart.ps1.'
    )
    expect(setPartyIcon(withIcon)).toBe(plain)
    expect(parsePartyType(withIcon)).toBe('Konsulent')
    expect(setPartyIcon('Eiere av prosjektet', '📐')).toBe('Eiere av prosjektet')
  })
})
