import type { SPFI } from '@pnp/sp'
import { GuestRequestService } from './GuestRequestService'

describe('GuestRequestService.getForSite', () => {
  it('reads every page, newest first', async () => {
    const calls: string[] = []
    const selected: string[] = []
    const expanded: string[] = []
    const items: any = {
      select: (...fields: string[]) => {
        selected.push(...fields)
        return items
      },
      expand: (...fields: string[]) => {
        expanded.push(...fields)
        return items
      },
      filter: (filter: string) => {
        calls.push(filter)
        return items
      },
      orderBy: (field: string, ascending: boolean) => {
        calls.push(`${field} ${ascending}`)
        return items
      },
      top: () => items,
      async *[Symbol.asyncIterator]() {
        yield [{ Id: 2 }]
        yield [{ Id: 1 }]
      }
    }
    const sp = { web: { lists: { getByTitle: () => ({ items }) } } } as unknown as SPFI

    const requests = await new GuestRequestService(sp, 'Guest Requests').getForSite("a'b")

    expect(requests.map((r) => r.Id)).toEqual([2, 1])
    expect(calls).toEqual(["SiteUrl eq 'a''b'", 'Created false'])
    // Who wrote the item first and last decides if the guest list can trust it
    expect(selected).toEqual(expect.arrayContaining(['Author/Id', 'Editor/Id']))
    expect(expanded).toEqual(expect.arrayContaining(['Author', 'Editor']))
  })
})

describe('GuestRequestService.retry', () => {
  it('keeps the guest id of the failed request, which is recycled', async () => {
    const added: any[] = []
    const recycled: number[] = []
    const failed = { Id: 5, Title: 'kari@firma.no', Status: 'Failed', GuestId: 'guest-id' }
    const item: any = () => Promise.resolve(failed)
    item.select = () => item
    item.expand = () => item
    item.recycle = () => Promise.resolve(recycled.push(5))
    const items = {
      getById: () => item,
      add: (payload: unknown) => Promise.resolve(added.push(payload))
    }
    const currentUser = { select: () => () => Promise.resolve({ Id: 7 }) }
    const sp = {
      web: { currentUser, lists: { getByTitle: () => ({ items }) } }
    } as unknown as SPFI

    await new GuestRequestService(sp, 'Guest Requests').retry(5)

    expect(added).toHaveLength(1)
    expect(added[0]).toMatchObject({ Status: 'Pending', GuestId: 'guest-id' })
    expect(recycled).toEqual([5])
  })
})
