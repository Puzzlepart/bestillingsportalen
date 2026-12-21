import type { IAccessTarget } from '../../models/IExternalParties'
import {
  DEFAULT_PART_TYPES,
  guestInvitationLink,
  isProtectedLibrary,
  parsePartTypes,
  parseRoles,
  resolvePartiesConfig,
  resolveGroupPrefix,
  splitList,
  stripGroupPrefix,
  toServerRelativeUrl,
  withoutLibraries
} from './partyConfig'

describe('splitList', () => {
  it('splits on comma, semicolon and newline and trims', () => {
    expect(splitList('Interne dokumenter; Kontrakter,\n Arkiv ')).toEqual([
      'Interne dokumenter',
      'Kontrakter',
      'Arkiv'
    ])
  })

  it('returns an empty list for empty input', () => {
    expect(splitList('')).toEqual([])
    expect(splitList(undefined)).toEqual([])
  })
})

describe('parsePartTypes', () => {
  it('falls back to the defaults for empty or invalid JSON', () => {
    expect(parsePartTypes(undefined)).toBe(DEFAULT_PART_TYPES)
    expect(parsePartTypes('')).toBe(DEFAULT_PART_TYPES)
    expect(parsePartTypes('{not json')).toBe(DEFAULT_PART_TYPES)
    expect(parsePartTypes('[{"label":"Uten nøkkel"}]')).toBe(DEFAULT_PART_TYPES)
  })

  it('accepts a list or an object with partTypes, and fills in missing values', () => {
    const fromList = parsePartTypes('[{"key":"rad","label":"Rådgiver","ownLibraryRole":"Reader"}]')
    expect(fromList).toEqual([
      {
        key: 'rad',
        label: 'Rådgiver',
        libraryTitle: '{name} (Rådgiver)',
        libraryUrl: '{code}',
        folders: [],
        ownLibraryRole: 'Reader',
        ownLibraryDefault: true,
        readLibraries: []
      }
    ])
    const fromObject = parsePartTypes('{"partTypes":[{"key":"a","label":"A","ownLibraryRole":7}]}')
    // A value that is not text falls back to Contributor. Any text is a role name.
    expect(fromObject[0].ownLibraryRole).toBe('Contributor')
  })

  it('ticks «Opprett eget bibliotek» unless the type says false', () => {
    const types = parsePartTypes(
      '[{"key":"a","label":"A"},{"key":"b","label":"B","ownLibraryDefault":true},' +
        '{"key":"c","label":"C","ownLibraryDefault":false},{"key":"d","label":"D","ownLibraryDefault":"false"}]'
    )
    expect(types.map((t) => t.ownLibraryDefault)).toEqual([true, true, false, true])
  })

  it('reads readLibraries as a list or an array, and ignores anything else', () => {
    const types = parsePartTypes(
      '[{"key":"a","label":"A","readLibraries":"SitePages"},' +
        '{"key":"b","label":"B","readLibraries":" SitePages ; Delte dokumenter ,"},' +
        '{"key":"c","label":"C","readLibraries":["SitePages", 3, " "]},' +
        '{"key":"d","label":"D","readLibraries":true},{"key":"e","label":"E"}]'
    )
    expect(types.map((t) => t.readLibraries)).toEqual([
      ['SitePages'],
      ['SitePages', 'Delte dokumenter'],
      ['SitePages'],
      [],
      []
    ])
  })

  it('reads the icon a type suggests, and drops one that cannot be stored', () => {
    const types = parsePartTypes(
      '[{"key":"lev","label":"Leverandør","icon":"🚚"},{"key":"kon","label":"Konsulent","icon":"x. y"}]'
    )
    expect(types[0].icon).toBe('🚚')
    expect(types[1].icon).toBeUndefined()
  })
})

describe('roles', () => {
  it('defaults to Contributor and Reader when empty', () => {
    expect(parseRoles(undefined)).toEqual(['Contributor', 'Reader'])
    expect(parseRoles(' ; ')).toEqual(['Contributor', 'Reader'])
    expect(resolvePartiesConfig({}).roles).toEqual(['Contributor', 'Reader'])
  })

  it('reads built-in keys and role names on semicolon or newline, without duplicates', () => {
    expect(parseRoles('Ekstern Bidra; reader\nEkstern bidra')).toEqual(['Ekstern Bidra', 'Reader'])
    expect(parseRoles('Bidra, med kommentar;Contributor')).toEqual([
      'Bidra, med kommentar',
      'Contributor'
    ])
    expect(resolvePartiesConfig({ roles: 'Ekstern Bidra;Reader' }).roles).toEqual([
      'Ekstern Bidra',
      'Reader'
    ])
  })

  it('accepts a role name as ownLibraryRole and falls back to Contributor when empty', () => {
    const [named, empty, builtin] = parsePartTypes(
      JSON.stringify([
        { key: 'k', label: 'Konsulent', ownLibraryRole: ' Ekstern Bidra ' },
        { key: 'l', label: 'Leverandør', ownLibraryRole: '' },
        { key: 'i', label: 'Intern', ownLibraryRole: 'reader' }
      ])
    )
    expect(named.ownLibraryRole).toBe('Ekstern Bidra')
    expect(empty.ownLibraryRole).toBe('Contributor')
    expect(builtin.ownLibraryRole).toBe('Reader')
  })
})

describe('group prefix', () => {
  it('replaces {sitename} with the site title', () => {
    expect(resolveGroupPrefix('{sitename} – ', 'Kaiprosjekt')).toBe('Kaiprosjekt – ')
    expect(resolveGroupPrefix(undefined, 'Kaiprosjekt')).toBe('Kaiprosjekt – ')
  })

  it('strips the prefix case-insensitively and leaves other titles alone', () => {
    expect(stripGroupPrefix('Kaiprosjekt – Leverandør A', 'kaiprosjekt – ')).toBe('Leverandør A')
    expect(stripGroupPrefix('Annet prosjekt – X', 'Kaiprosjekt – ')).toBe('Annet prosjekt – X')
  })
})

describe('toServerRelativeUrl', () => {
  it('joins site-relative paths and keeps server-relative paths', () => {
    expect(toServerRelativeUrl('/sites/kai', 'Lists/ActivityLog')).toBe(
      '/sites/kai/Lists/ActivityLog'
    )
    expect(toServerRelativeUrl('/sites/kai/', '/Lists/ActivityLog')).toBe('/Lists/ActivityLog')
    expect(toServerRelativeUrl('/sites/kai', '')).toBe('/sites/kai')
  })
})

describe('isProtectedLibrary', () => {
  it('matches title or URL name case-insensitively', () => {
    expect(
      isProtectedLibrary('Interne dokumenter', '/sites/kai/Interne dokumenter', [
        'interne dokumenter'
      ])
    ).toBe(true)
    expect(
      isProtectedLibrary('Interne', '/sites/kai/InterneDokumenter', ['InterneDokumenter'])
    ).toBe(true)
    expect(
      isProtectedLibrary('Dokumenter', '/sites/kai/Shared Documents', ['Interne dokumenter'])
    ).toBe(false)
  })

  it('decodes encoded URL names', () => {
    expect(isProtectedLibrary('X', '/sites/kai/Interne%20dokumenter', ['Interne dokumenter'])).toBe(
      true
    )
  })
})

describe('resolvePartiesConfig', () => {
  it('has neutral defaults, so the web part works on any site', () => {
    const c = resolvePartiesConfig({})
    expect(c.externalProjectManager).toBe('')
    expect(c.protectedLibraries).toEqual([])
    expect(c.guestInvitationUrl).toBe('')
    expect(c.navigationHeading).toBe('Samarbeidsparter')
    expect(c.allowSiteAccess).toBe(true)
    expect(c.allowIcons).toBe(true)
    expect(c.groupPrefix).toBe('{sitename} – ')
    expect(c.partTypes.map((t) => t.label)).toEqual(['Konsulent', 'Leverandør', 'Intern'])
    expect(c.partTypes.every((t) => t.folders.length === 0)).toBe(true)
  })

  it('uses the values a template sets, and an empty value turns a feature off', () => {
    const c = resolvePartiesConfig({
      externalProjectManager: ' Ekstern prosjektleder ',
      protectedLibraries: 'Interne dokumenter',
      navigationHeading: '',
      guestInvitationUrl: 'SitePages/Inviter-gjester.aspx',
      librariesFilter: '  ',
      activityLogUrl: '',
      allowSiteAccess: false,
      allowIcons: false
    })
    expect(c.externalProjectManager).toBe('Ekstern prosjektleder')
    expect(c.protectedLibraries).toEqual(['Interne dokumenter'])
    expect(c.navigationHeading).toBe('')
    expect(c.allowSiteAccess).toBe(false)
    expect(c.allowIcons).toBe(false)
    expect(c.guestInvitationUrl).toBe('SitePages/Inviter-gjester.aspx')
    // Required values fall back to the default when empty.
    expect(c.librariesFilter).toContain('BaseTemplate eq 101')
    expect(c.activityLogUrl).toBe('Lists/ActivityLog')
  })
})

describe('guestInvitationLink', () => {
  it('adds the group to the guest invitation page link', () => {
    expect(guestInvitationLink('/sites/k/SitePages/Inviter-gjester.aspx', 12)).toBe(
      '/sites/k/SitePages/Inviter-gjester.aspx?inviteGroup=12'
    )
    expect(guestInvitationLink('/sites/k/SitePages/Inviter.aspx?a=1#top', 7)).toBe(
      '/sites/k/SitePages/Inviter.aspx?a=1&inviteGroup=7#top'
    )
    expect(guestInvitationLink('/sites/k/SitePages/Inviter.aspx', undefined)).toBe(
      '/sites/k/SitePages/Inviter.aspx'
    )
  })
})

describe('withoutLibraries', () => {
  const target = (key: string, title: string, kind: 'library' | 'folder', parentKey?: string) =>
    ({
      key,
      title,
      kind,
      parentKey,
      listId: key,
      listUrl: key,
      hasUniqueRoleAssignments: false,
      isProtected: false
    }) as IAccessTarget
  const snapshot = {
    targets: [
      target('/sites/k/Shared Documents', 'Dokumenter', 'library'),
      target(
        '/sites/k/Shared Documents/A',
        'Dokumenter / A',
        'folder',
        '/sites/k/Shared Documents'
      ),
      target('/sites/k/Delt', 'Delt', 'library')
    ],
    assignments: {},
    webAssignments: []
  }

  it('removes the libraries by title or URL name, with their folders', () => {
    expect(withoutLibraries(snapshot, ['Dokumenter']).targets.map((t) => t.key)).toEqual([
      '/sites/k/Delt'
    ])
    expect(withoutLibraries(snapshot, ['Shared Documents']).targets.map((t) => t.key)).toEqual([
      '/sites/k/Delt'
    ])
  })

  it('returns the snapshot as it is when nothing matches', () => {
    expect(withoutLibraries(snapshot, [])).toBe(snapshot)
    expect(withoutLibraries(snapshot, undefined)).toBe(snapshot)
    expect(withoutLibraries(snapshot, ['SitePages'])).toBe(snapshot)
  })
})
