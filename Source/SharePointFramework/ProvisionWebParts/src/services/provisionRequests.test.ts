import {
  isOwnProvisionRequest,
  PROVISION_REQUEST_FIELDS,
  toOwnProvisionRequests
} from './provisionRequests'

// An item from 'Provisioning Requests' as SharePoint REST returns it with
// PROVISION_REQUEST_FIELDS and minimal metadata: person fields as IDs only
const item = (fields: Record<string, unknown>): Record<string, unknown> => ({
  Id: 1,
  Title: 'Prosjekt A',
  SpaceDisplayName: 'Prosjekt A',
  SpaceType: 'Prosjektområde',
  SiteURL: { Url: 'https://contoso.sharepoint.com/sites/prosjekt-a' },
  Status: 'Submitted',
  StatusReason: null,
  Stage: 'Submitted',
  Comments: null,
  ApprovedDate: null,
  Created: '2026-12-01T10:00:00Z',
  AuthorId: 4,
  RequestedById: [],
  ...fields
})

describe('PROVISION_REQUEST_FIELDS', () => {
  it('reads no fields through a lookup to the user list', () => {
    // A projection such as RequestedBy/EMail fails the whole query with HTTP 500
    // when one person in a multi-person field has no value for that field
    expect(PROVISION_REQUEST_FIELDS.filter((field) => field.includes('/'))).toEqual([])
  })

  it('reads the people on the request as IDs', () => {
    expect(PROVISION_REQUEST_FIELDS).toEqual(expect.arrayContaining(['AuthorId', 'RequestedById']))
  })
})

describe('isOwnProvisionRequest', () => {
  it('is true for a request the user created', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: 9 }), 9)).toBe(true)
  })

  it('is true for a request someone else ordered on behalf of the user', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: 4, RequestedById: [9] }), 9)).toBe(true)
  })

  it('is true when the user is one of several people in Requested By', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: 4, RequestedById: [7, 9, 12] }), 9)).toBe(true)
  })

  it('reads Requested By as returned with odata=verbose', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: 4, RequestedById: { results: [9] } }), 9)).toBe(
      true
    )
  })

  it('is false for a request created by and ordered for other users', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: 4, RequestedById: [7, 12] }), 9)).toBe(false)
  })

  it('is false for a request with no people on it', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: null, RequestedById: null }), 9)).toBe(false)
  })

  it('is false when the current user is unknown', () => {
    expect(isOwnProvisionRequest(item({ AuthorId: 4 }), undefined)).toBe(false)
  })
})

describe('toOwnProvisionRequests', () => {
  it("keeps the user's own requests and requests ordered for the user, and leaves out the rest", () => {
    const requests = toOwnProvisionRequests(
      [
        item({ Id: 1, AuthorId: 9, Created: '2026-12-01T10:00:00Z' }),
        item({ Id: 2, AuthorId: 4, RequestedById: [9], Created: '2026-12-02T10:00:00Z' }),
        item({ Id: 3, AuthorId: 4, RequestedById: [7], Created: '2026-12-03T10:00:00Z' }),
        // Ordered by an account without an e-mail address (the case that stopped the web part)
        item({ Id: 4, AuthorId: 7, RequestedById: [7], Created: '2026-12-04T10:00:00Z' })
      ],
      9
    )
    expect(requests.map((request) => request.id)).toEqual([1, 2])
  })

  it('shows a user without an e-mail address the requests the user sent from the web part', () => {
    // The web part leaves Requested By empty unless "Bestilt på vegne av" is filled
    // in, so the user is found as Author only. The old filter compared Author/EMail
    // with pageContext.user.email, which never matched for an account without an
    // e-mail address, and "Se mine bestillinger" stayed empty.
    const requests = toOwnProvisionRequests(
      [
        item({ Id: 1, AuthorId: 9, RequestedById: [], Created: '2026-12-22T09:00:00Z' }),
        item({ Id: 2, AuthorId: 9, RequestedById: null, Created: '2026-12-22T09:05:00Z' }),
        item({ Id: 3, AuthorId: 4, RequestedById: [], Created: '2026-12-22T09:10:00Z' })
      ],
      9
    )
    expect(requests.map((request) => request.id)).toEqual([1, 2])
  })

  it('sorts the requests by creation time, oldest first', () => {
    const requests = toOwnProvisionRequests(
      [
        item({ Id: 1, AuthorId: 9, Created: '2026-12-03T10:00:00Z' }),
        item({ Id: 2, AuthorId: 9, Created: '2026-12-01T10:00:00Z' }),
        item({ Id: 3, AuthorId: 9, Created: '2026-12-02T10:00:00Z' })
      ],
      9
    )
    expect(requests.map((request) => request.id)).toEqual([2, 3, 1])
  })

  it('maps the fields the status panel shows', () => {
    const [request] = toOwnProvisionRequests(
      [
        item({
          Id: 5,
          Title: 'Prosjekt B',
          SpaceDisplayName: 'Prosjekt B (visning)',
          SpaceType: 'Team',
          SiteURL: { Url: 'https://contoso.sharepoint.com/sites/prosjekt-b' },
          Status: 'Space Created',
          StatusReason: 'OK',
          Stage: 'Done',
          Comments: 'Godkjent',
          ApprovedDate: '2026-12-02T08:00:00Z',
          Created: '2026-12-01T10:00:00Z',
          AuthorId: 9
        })
      ],
      9
    )
    expect(request).toEqual({
      id: 5,
      title: 'Prosjekt B',
      displayName: 'Prosjekt B (visning)',
      type: 'Team',
      siteUrl: 'https://contoso.sharepoint.com/sites/prosjekt-b',
      status: 'Space Created',
      statusReason: 'OK',
      stage: 'Done',
      comments: 'Godkjent',
      approvedDate: '2026-12-02T08:00:00Z',
      created: '2026-12-01T10:00:00Z'
    })
  })

  it('maps a request without a site URL', () => {
    const [request] = toOwnProvisionRequests([item({ AuthorId: 9, SiteURL: null })], 9)
    expect(request.siteUrl).toBeUndefined()
  })
})
