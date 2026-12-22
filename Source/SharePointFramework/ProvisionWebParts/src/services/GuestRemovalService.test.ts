import type { SPFI } from '@pnp/sp'
import { GuestRemovalService } from './GuestRemovalService'
import type { IGuestRow } from './guestRows'

// Just enough of the PnPjs fluent API: select/filter/expand chain, and the
// collection is awaited by calling it.
const fakeSp = (rows: () => unknown[], added: unknown[] = []): SPFI => {
  const items: any = () => Promise.resolve(rows())
  items.select = () => items
  items.filter = () => items
  items.add = (payload: unknown) => Promise.resolve(added.push(payload))
  return { web: { lists: { getByTitle: () => ({ items }) } } } as unknown as SPFI
}

const settings = (removal: string, account: string): Promise<unknown> =>
  new GuestRemovalService(
    fakeSp(() => [
      { Title: 'EnableGuestRemoval', Value: removal },
      { Title: 'EnableGuestAccountDeletion', Value: account }
    ])
  ).getSettings()

describe('GuestRemovalService', () => {
  it('turns account deletion on only when removal is on too', async () => {
    expect(await settings('true', 'true')).toEqual({ enabled: true, accountDeletionEnabled: true })
    expect(await settings('false', 'true')).toEqual({
      enabled: false,
      accountDeletionEnabled: false
    })
  })

  it('is off when the settings cannot be read', async () => {
    const warn = jest.spyOn(console, 'warn').mockImplementation(() => undefined)
    const service = new GuestRemovalService(
      fakeSp(() => {
        throw new Error('404')
      })
    )
    expect(await service.getSettings()).toEqual({ enabled: false, accountDeletionEnabled: false })
    warn.mockRestore()
  })

  it('creates an item without Status, with the group only for SPGroup', async () => {
    const added: any[] = []
    const service = new GuestRemovalService(fakeSp(() => [], added))
    const row = { guestUserId: 'upn', name: 'Kari', email: '' } as IGuestRow
    await service.create(row, 'SPGroup', 'https://x/sites/a', 'A', 'Gjester')
    await service.create(row, 'Site', 'https://x/sites/a', 'A', 'Gjester')
    expect(added[0]).toEqual({
      // The UPN: the runbook refuses a title that is only a name
      Title: 'upn',
      GuestUserId: 'upn',
      GuestName: 'Kari',
      SiteUrl: 'https://x/sites/a',
      SiteTitle: 'A',
      RemovalScope: 'SPGroup',
      SPGroupName: 'Gjester'
    })
    expect(added[1].SPGroupName).toBeUndefined()
    await service.create({ ...row, email: 'kari@firma.no' }, 'Site', 'https://x/sites/a', 'A')
    expect(added[2].Title).toBe('kari@firma.no')
  })

  it('reads who wrote each item first and last', async () => {
    const calls: string[] = []
    const items: any = {
      select: (...fields: string[]) => {
        calls.push(...fields)
        return items
      },
      expand: (...fields: string[]) => {
        calls.push(...fields.map((f) => `expand ${f}`))
        return items
      },
      filter: () => items,
      orderBy: () => items,
      top: () => items,
      async *[Symbol.asyncIterator]() {
        yield []
      }
    }
    const sp = { web: { lists: { getByTitle: () => ({ items }) } } } as unknown as SPFI
    await new GuestRemovalService(sp).getForSite('https://x/sites/a')
    expect(calls).toEqual(
      expect.arrayContaining(['Author/Id', 'Editor/Id', 'expand Author', 'expand Editor'])
    )
  })

  it('reads the id of the current user on the requests site once', async () => {
    let reads = 0
    const sp = {
      web: { currentUser: { select: () => () => Promise.resolve({ Id: ++reads }) } }
    } as unknown as SPFI
    const service = new GuestRemovalService(sp)
    expect(await service.getCurrentUserId()).toBe(1)
    expect(await service.getCurrentUserId()).toBe(1)
  })
})
