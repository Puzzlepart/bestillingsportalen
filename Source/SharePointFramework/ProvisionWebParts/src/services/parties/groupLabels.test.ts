import { createGroupLabels } from './groupLabels'
import { buildPartyDescription } from './partyMarker'

const SITE = 'Nytt bygg'

describe('createGroupLabels', () => {
  const getLabel = createGroupLabels(
    [
      { Title: 'Nytt bygg – Firma A', Description: buildPartyDescription('Leverandør', 'x', '🚚') },
      { Title: 'Nytt bygg – Firma B', Description: buildPartyDescription('Rådgiver') },
      { Title: 'Gruppe med Bidra-tilgang', Description: 'Ikon: 🚚.' },
      { Title: 'Nytt bygg – Drift' },
      { Title: 'Drift' }
    ],
    SITE
  )

  it('shows a party with its icon, short name and type', () => {
    expect(getLabel('Nytt bygg – Firma A')).toEqual({
      label: '🚚 Firma A',
      partyType: 'Leverandør'
    })
  })

  it('shows a party without an icon by its short name', () => {
    expect(getLabel('nytt bygg – Firma B')).toEqual({ label: 'Firma B', partyType: 'Rådgiver' })
  })

  it('does not treat other groups as parties', () => {
    expect(getLabel('Gruppe med Bidra-tilgang')).toEqual({
      label: 'Gruppe med Bidra-tilgang',
      partyType: undefined
    })
  })

  it('removes the prefix from a group that is gone', () => {
    expect(getLabel('Nytt bygg – Slettet').label).toBe('Slettet')
  })

  it('keeps the full titles of groups that would look the same', () => {
    expect(getLabel('Nytt bygg – Drift').label).toBe('Nytt bygg – Drift')
    expect(getLabel('Drift').label).toBe('Drift')
  })

  it('keeps the full title of a deleted group that looks like another one', () => {
    const drift = createGroupLabels([{ Title: 'Drift' }], SITE)
    expect(drift('Nytt bygg – Drift').label).toBe('Nytt bygg – Drift')
  })

  it('keeps every full title while the groups are not read', () => {
    const unread = createGroupLabels(undefined, SITE)
    expect(unread('Nytt bygg – Drift')).toEqual({ label: 'Nytt bygg – Drift' })
    expect(unread('Drift')).toEqual({ label: 'Drift' })
  })
})
