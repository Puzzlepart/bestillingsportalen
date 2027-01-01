import { newestFirst } from './newestFirst'
import type { InviteStatusRow } from './types'

const row = (Id: number, Created: string): InviteStatusRow => ({ Id, Created }) as InviteStatusRow

describe('newestFirst', () => {
  it('sorts by when the invitation was sent, then by id, and leaves the input alone', () => {
    const rows = [
      row(3, '2026-12-29T10:00:00Z'),
      row(4, '2026-12-29T10:00:00Z'),
      row(5, '2026-12-29T10:00:01Z'),
      row(2, '2026-12-28T10:00:00Z')
    ]
    expect(newestFirst(rows).map((r) => r.Id)).toEqual([5, 4, 3, 2])
    expect(rows.map((r) => r.Id)).toEqual([3, 4, 5, 2])
  })
})
