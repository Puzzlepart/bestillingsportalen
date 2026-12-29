import { toUserIds } from '../utils/userIds'

/**
 * The fields the status list reads from `Provisioning Requests`. The people on a
 * request are read as IDs (`AuthorId`, `RequestedById`), never through a lookup
 * to the user list: `RequestedBy/EMail` failed the whole query with HTTP 500
 * when one person in Requested By had no e-mail address, and the web part then
 * showed an error to every user.
 */
export const PROVISION_REQUEST_FIELDS: string[] = [
  'Id',
  'Title',
  'SpaceDisplayName',
  'SpaceType',
  'SiteURL',
  'Status',
  'StatusReason',
  'Stage',
  'Comments',
  'ApprovedDate',
  'Created',
  'AuthorId',
  'RequestedById'
]

/**
 * Whether a request belongs to the user: the user created it (Author), or it was
 * ordered for the user (one of the people in Requested By).
 *
 * @param item The request as read with `PROVISION_REQUEST_FIELDS`
 * @param userId The current user's ID on the provisioning site
 */
export function isOwnProvisionRequest(
  item: { AuthorId?: unknown; RequestedById?: unknown },
  userId: number | undefined
): boolean {
  if (userId === undefined) return false
  return toUserIds(item.AuthorId).includes(userId) || toUserIds(item.RequestedById).includes(userId)
}

/**
 * The user's own requests, oldest first, in the shape the status list uses.
 *
 * @param items The requests as read with `PROVISION_REQUEST_FIELDS`
 * @param userId The current user's ID on the provisioning site
 */
export function toOwnProvisionRequests(items: any[], userId: number | undefined): any[] {
  return items
    .filter((item) => isOwnProvisionRequest(item, userId))
    .sort((a, b) => (a.Created > b.Created ? 1 : -1))
    .map((item) => ({
      id: item.Id,
      title: item.Title,
      displayName: item.SpaceDisplayName,
      type: item.SpaceType,
      siteUrl: item.SiteURL?.Url,
      status: item.Status,
      statusReason: item.StatusReason,
      stage: item.Stage,
      comments: item.Comments,
      approvedDate: item.ApprovedDate,
      created: item.Created
    }))
}
