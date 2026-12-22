import type { IGuestRemoval } from '../models/IGuestRemoval'
import type { IGuestRequest } from '../models/IGuestRequest'
import { buildGuestRows as buildRowsAt, findOtherSites, type IGuestRow } from './guestRows'
import type { IGuestSiteUser } from './GuestAccessService'

const SITE = 'https://contoso.sharepoint.com/sites/alfa'
const OTHER = 'https://contoso.sharepoint.com/sites/beta'
const UPN = 'kari_firma.no#ext#@contoso.onmicrosoft.com'
const GUEST_ID = '11111111-2222-3333-4444-555555555555'

const user = (over: Partial<IGuestSiteUser> = {}): IGuestSiteUser => ({
  loginName: `i:0#.f|membership|${UPN}`,
  title: 'Kari Nilsen',
  email: 'kari@firma.no',
  groups: [],
  ...over
})

const NOW = Date.parse('2026-06-15T10:00:00Z')
const buildGuestRows = (
  users: IGuestSiteUser[],
  requests: IGuestRequest[],
  removals: IGuestRemoval[]
): IGuestRow[] => buildRowsAt(users, requests, removals, NOW)

let nextId = 1
const request = (over: Partial<IGuestRequest> = {}): IGuestRequest => ({
  Id: nextId++,
  Title: 'kari@firma.no',
  SiteUrl: SITE,
  SiteTitle: 'Alfa',
  Status: 'Invited',
  GuestId: GUEST_ID,
  Created: '2026-03-01T10:00:00Z',
  Modified: '2026-03-01T10:00:00Z',
  ...over
})

const removal = (over: Partial<IGuestRemoval> = {}): IGuestRemoval => ({
  Id: nextId++,
  Title: 'kari@firma.no',
  GuestUserId: UPN,
  SiteUrl: SITE,
  RemovalScope: 'Site',
  Status: 'Removed',
  Created: '2026-04-01T10:00:00Z',
  ...over
})

describe('buildGuestRows', () => {
  it('includes users with #ext# in the login name and leaves out internal users', () => {
    const rows = buildGuestRows(
      [
        user({ loginName: 'i:0#.f|membership|Kari_firma.no#EXT#@contoso.onmicrosoft.com' }),
        user({ loginName: 'i:0#.f|membership|ola@contoso.com', email: 'ola@contoso.com' })
      ],
      [],
      []
    )
    expect(rows).toHaveLength(1)
    expect(rows[0].guestUserId).toBe('Kari_firma.no#EXT#@contoso.onmicrosoft.com')
    expect(rows[0].name).toBe('Kari Nilsen')
    expect(rows[0].email).toBe('kari@firma.no')
  })

  it('keeps a guest with no groups, sharing links or invitation', () => {
    const [row] = buildGuestRows([user()], [], [])
    expect(row.spGroups).toEqual([])
    expect(row.inM365Group).toBe(false)
    expect(row.hasSharedContent).toBe(false)
  })

  it('takes company, invited and invited by from the newest Invited request', () => {
    const [row] = buildGuestRows(
      [user()],
      [
        request({ Company: 'Gammel AS', Created: '2026-01-01T10:00:00Z' }),
        request({
          Company: 'Firma AS',
          Created: '2026-03-12T10:00:00Z',
          RequestedBy: { Id: 1, Title: 'Ola Hansen' }
        }),
        request({ Company: 'Feil AS', Status: 'Failed', Created: '2026-05-01T10:00:00Z' })
      ],
      []
    )
    expect(row.company).toBe('Firma AS')
    expect(row.invited).toBe('2026-03-12T10:00:00Z')
    expect(row.invitedBy).toBe('Ola Hansen')
  })

  it('makes one row when the e-mail differs only in case', () => {
    const rows = buildGuestRows([user()], [request({ Title: 'Kari@Firma.NO' })], [])
    expect(rows).toHaveLength(1)
  })

  it('shows a guest known only from Guest Requests, with GuestId as guestUserId', () => {
    const rows = buildGuestRows(
      [],
      [
        request({ FirstName: 'Kari', LastName: 'Nilsen' }),
        request({ Title: 'KARI@firma.no', Created: '2026-01-01T10:00:00Z', GuestId: undefined })
      ],
      []
    )
    expect(rows).toHaveLength(1)
    expect(rows[0].guestUserId).toBe(GUEST_ID)
    expect(rows[0].name).toBe('Kari Nilsen')
    expect(rows[0].email).toBe('kari@firma.no')
  })

  it('leaves out a guest from Guest Requests without GuestId, who cannot be removed', () => {
    expect(buildGuestRows([], [request({ GuestId: '' })], [])).toEqual([])
  })

  it('does not show a guest from Guest Requests whose invitation failed', () => {
    expect(buildGuestRows([], [request({ Status: 'Failed' })], [])).toEqual([])
  })

  it.each(['Site', 'Account'] as const)(
    'hides a guest with a newer Removed %s removal, in either id form',
    (RemovalScope) => {
      expect(
        buildGuestRows(
          [],
          [request()],
          [removal({ RemovalScope, Title: 'Kari Nilsen', GuestUserId: GUEST_ID })]
        )
      ).toEqual([])
      expect(
        buildGuestRows([], [request()], [removal({ RemovalScope, Title: 'KARI@FIRMA.NO' })])
      ).toEqual([])
    }
  )

  it('shows a guest invited again, without the old removal', () => {
    const [row] = buildGuestRows([], [request({ Created: '2026-05-01T10:00:00Z' })], [removal()])
    expect(row.guestUserId).toBe(GUEST_ID)
    expect(row.latestRemoval).toBeUndefined()
  })

  it('shows a guest who is on the site despite a Removed removal, without that removal', () => {
    const [row] = buildGuestRows(
      [user()],
      [],
      [removal(), removal({ Status: 'Failed', Created: '2026-03-20T10:00:00Z' })]
    )
    expect(row.latestRemoval).toBeUndefined()
  })

  it('gives the newest removal that is newer than the newest invitation', () => {
    const failed = removal({ Status: 'Failed', Created: '2026-04-02T10:00:00Z' })
    const [row] = buildGuestRows(
      [user()],
      [request()],
      [removal({ Status: 'Failed', Created: '2026-02-01T10:00:00Z' }), failed]
    )
    expect(row.latestRemoval).toEqual(failed)
  })

  it('does not hide a guest after an SPGroup removal', () => {
    const rows = buildGuestRows(
      [],
      [request()],
      [removal({ RemovalScope: 'SPGroup', SPGroupName: 'Gjester' })]
    )
    expect(rows).toHaveLength(1)
    expect(rows[0].latestRemoval?.RemovalScope).toBe('SPGroup')
  })

  it('reads sharing links as shared content and keeps system groups out of spGroups', () => {
    const [row] = buildGuestRows(
      [
        user({
          groups: [
            'Prosjekt Besøkende',
            'SharingLinks.abc.Flexible.def',
            'Limited Access System Group For List 1',
            'Leverandører'
          ]
        })
      ],
      [],
      []
    )
    expect(row.hasSharedContent).toBe(true)
    expect(row.spGroups).toEqual(['Leverandører', 'Prosjekt Besøkende'])
  })

  it('sets inM365Group from M365GroupRole Member', () => {
    expect(
      buildGuestRows([user()], [request({ M365GroupRole: 'Member' })], [])[0].inM365Group
    ).toBe(true)
    expect(buildGuestRows([user()], [request({ M365GroupRole: 'None' })], [])[0].inM365Group).toBe(
      false
    )
  })

  it('does not claim the M365 group after a newer Removed M365Group removal', () => {
    const invitation = request({ M365GroupRole: 'Member' })
    const m365 = removal({ RemovalScope: 'M365Group' })
    expect(buildGuestRows([user()], [invitation], [m365])[0].inM365Group).toBe(false)
    expect(buildGuestRows([], [invitation], [m365])[0].inM365Group).toBe(false)
    expect(
      buildGuestRows([user()], [invitation], [{ ...m365, Status: 'Failed' }])[0].inM365Group
    ).toBe(true)
  })

  it('claims only the access of invitations newer than a site removal', () => {
    const [row] = buildGuestRows(
      [],
      [
        request({ M365GroupRole: 'Member', SPGroupAction: 'AddToExisting', SPGroupName: 'Gamle' }),
        request({
          M365GroupRole: 'None',
          SPGroupAction: 'AddToExisting',
          SPGroupName: 'Nye',
          Created: '2026-05-01T10:00:00Z'
        })
      ],
      [removal()]
    )
    expect(row.inM365Group).toBe(false)
    expect(row.spGroups).toEqual(['Nye'])
  })

  it('claims invited SharePoint groups only for guests not on the site, until removed', () => {
    const requests = [
      request({ SPGroupAction: 'CreateNew', SPGroupName: 'Leverandører' }),
      request({ SPGroupAction: 'AddToExisting', SPGroupName: 'Besøkende' })
    ]
    const removed = removal({ RemovalScope: 'SPGroup', SPGroupName: 'leverandører' })
    expect(buildGuestRows([], requests, [removed])[0].spGroups).toEqual(['Besøkende'])
    expect(buildGuestRows([user()], requests, [])[0].spGroups).toEqual([])
  })
})

describe('a guest on the site whose e-mail is not the invited address', () => {
  const noEmail = user({ email: '' })
  // The site row is saved with the UPN, the invitation has the object id.
  const invitation = request()
  const elsewhere = request({ SiteUrl: OTHER, SiteTitle: 'Beta' })

  it.each(['', 'kari.nilsen@firma.no'])("makes one row when the site e-mail is '%s'", (email) => {
    const rows = buildGuestRows([user({ email })], [invitation], [])
    expect(rows).toHaveLength(1)
    expect(rows[0].guestUserId).toBe(UPN)
    expect(rows[0].email).toBe('kari@firma.no')
    expect(rows[0].invited).toBe(invitation.Created)
  })

  it.each(['Kari Nilsen', 'kari.nilsen@firma.no'])(
    "shows no row after a Removed Site removal saved as '%s'",
    (Title) => {
      expect(buildGuestRows([], [invitation], [removal({ Title })])).toEqual([])
    }
  )

  it('matches a removal saved with the invited address and another id', () => {
    const failed = removal({ Status: 'Failed', GuestUserId: 'other' })
    expect(buildGuestRows([noEmail], [], [failed])[0].latestRemoval).toEqual(failed)
  })

  it('gets the invited address from the UPN without an invitation to this site', () => {
    const [row] = buildGuestRows(
      [user({ email: '', loginName: 'i:0#.f|membership|per_o_berg_firma.no#ext#@contoso.com' })],
      [],
      []
    )
    expect(row.email).toBe('per_o_berg@firma.no')
  })

  it('lets the address in the UPN win over another site e-mail without an invitation here', () => {
    const [row] = buildGuestRows([user({ email: 'kari.nilsen@firma.no' })], [], [])
    expect(row.email).toBe('kari@firma.no')
  })

  it('finds the other sites', () => {
    const [row] = buildGuestRows([noEmail], [], [])
    expect(findOtherSites(row, SITE, [elsewhere], [])).toEqual([{ title: 'Beta', url: OTHER }])
    expect(findOtherSites({ ...row, email: '' }, SITE, [elsewhere], [])).toHaveLength(1)
  })

  it('does not match an address that only ends like the UPN', () => {
    const [row] = buildGuestRows([noEmail], [], [])
    expect(
      findOtherSites(row, SITE, [request({ SiteUrl: OTHER, Title: 'i@firma.no', GuestId: '' })], [])
    ).toEqual([])
  })
})

describe('a guest known only from a removal', () => {
  const refused = (over: Partial<IGuestRemoval> = {}): IGuestRemoval =>
    removal({
      GuestName: 'Kari Nilsen',
      RemovalScope: 'Account',
      Status: 'PartiallyRemoved',
      ResultMessage: 'Kontoen er ikke slettet, fordi du ikke eier alt. Kontakt administrator.',
      Created: '2026-06-10T10:00:00Z',
      ...over
    })

  it('keeps a row when the account was not deleted, without claiming access', () => {
    const result = refused()
    expect(buildGuestRows([], [], [result])).toEqual([
      {
        key: UPN,
        guestUserId: UPN,
        name: 'Kari Nilsen',
        email: 'kari@firma.no',
        spGroups: [],
        inM365Group: false,
        hasSharedContent: false,
        noKnownAccess: true,
        latestRemoval: result
      }
    ])
  })

  it('keeps a row while the removal is pending and when it failed', () => {
    for (const Status of ['Pending', 'Failed'] as const) {
      expect(buildGuestRows([], [], [refused({ Status })])).toHaveLength(1)
    }
  })

  it('has one row for several removals, with the newest', () => {
    const newest = refused({ Status: 'Failed', Created: '2026-06-12T10:00:00Z' })
    const rows = buildGuestRows([], [], [refused(), newest])
    expect(rows).toHaveLength(1)
    expect(rows[0].latestRemoval).toEqual(newest)
  })

  it('has no row after 30 days', () => {
    expect(buildGuestRows([], [], [refused({ Created: '2026-05-16T10:00:01Z' })])).toHaveLength(1)
    expect(buildGuestRows([], [], [refused({ Created: '2026-05-16T09:59:59Z' })])).toEqual([])
  })

  it('has no row when a newer removal is done', () => {
    const done = refused({ Status: 'Removed', Created: '2026-06-12T10:00:00Z' })
    expect(buildGuestRows([], [], [refused(), done])).toEqual([])
  })

  it('has no row when the invitation is newer than the removal', () => {
    const later = request({ GuestId: '', Created: '2026-06-12T10:00:00Z' })
    expect(buildGuestRows([], [later], [refused()])).toEqual([])
  })

  it('has no extra row when the guest is on the site or invited here', () => {
    expect(buildGuestRows([user()], [], [refused()])).toHaveLength(1)
    expect(buildGuestRows([], [request()], [refused()])).toHaveLength(1)
  })

  it('takes the address from the UPN when the title is a name', () => {
    const [row] = buildGuestRows([], [], [refused({ Title: 'Kari Nilsen', GuestName: undefined })])
    expect(row.name).toBe('Kari Nilsen')
    expect(row.email).toBe('kari@firma.no')
  })
})

describe('findOtherSites', () => {
  const [row] = buildGuestRows([user()], [], [])

  it('leaves out this site, whatever its casing and trailing slash', () => {
    expect(findOtherSites(row, `${SITE.toUpperCase()}/`, [request()], [])).toEqual([])
  })

  it('gives each other site once, with the newest title', () => {
    expect(
      findOtherSites(
        row,
        SITE,
        [
          request({ SiteUrl: OTHER, SiteTitle: 'Gammelt navn', Created: '2026-01-01T10:00:00Z' }),
          request({ SiteUrl: `${OTHER.toUpperCase()}/`, SiteTitle: 'Beta' }),
          request({ SiteUrl: `${OTHER}-2`, SiteTitle: 'Feilet', Status: 'Failed' })
        ],
        []
      )
    ).toEqual([{ title: 'Beta', url: OTHER.toUpperCase() }])
  })

  it('leaves out sites the guest was removed from afterwards', () => {
    const requests = [request({ SiteUrl: OTHER })]
    expect(findOtherSites(row, SITE, requests, [removal({ SiteUrl: `${OTHER}/` })])).toEqual([])
    expect(
      findOtherSites(row, SITE, requests, [
        removal({ SiteUrl: OTHER, Created: '2026-02-01T10:00:00Z' })
      ])
    ).toHaveLength(1)
    expect(
      findOtherSites(row, SITE, requests, [removal({ SiteUrl: OTHER, RemovalScope: 'SPGroup' })])
    ).toHaveLength(1)
  })

  it('leaves out every earlier site after the account was deleted', () => {
    expect(
      findOtherSites(
        row,
        SITE,
        [request({ SiteUrl: OTHER })],
        [removal({ RemovalScope: 'Account' })]
      )
    ).toEqual([])
  })
})
