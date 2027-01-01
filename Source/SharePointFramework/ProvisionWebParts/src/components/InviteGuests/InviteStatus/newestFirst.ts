import type { InviteStatusRow } from './types'

/**
 * The order before the user sorts. The grid cannot do it when «Sendt» is hidden,
 * and invitations that were just sent are not in order.
 */
export const newestFirst = (rows: InviteStatusRow[]): InviteStatusRow[] =>
  [...rows].sort((a, b) => Date.parse(b.Created) - Date.parse(a.Created) || b.Id - a.Id)
