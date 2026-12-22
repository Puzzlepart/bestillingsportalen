/**
 * The user IDs in a person field's `<Field>Id` value, as SharePoint REST returns
 * it: a number for a single person field, an array for a multi-person field
 * (`{ results: [...] }` with odata=verbose), and null or nothing when empty.
 *
 * Reading the IDs needs no `$expand` of the field. A projection such as
 * `RequestedBy/EMail` on a multi-person field fails the whole query with HTTP 500
 * when one person in it has no value for the projected field (an account
 * without an e-mail address, for example).
 */
export function toUserIds(value: unknown): number[] {
  const values = Array.isArray(value)
    ? value
    : Array.isArray((value as { results?: unknown })?.results)
      ? (value as { results: unknown[] }).results
      : [value]
  return values
    .map((id) => (typeof id === 'number' ? id : typeof id === 'string' ? Number(id) : NaN))
    .filter((id) => Number.isInteger(id) && id > 0)
}

/**
 * Whether a type in `Provisioning Types` is shown to the user: to everyone when
 * Visible To is empty, otherwise only to the users in it. Groups in Visible To
 * do not make a type visible to their members.
 *
 * @param visibleTo The user IDs in Visible To, as `toUserIds` reads them
 * @param userId The current user's ID on the provisioning site
 */
export function isVisibleToUser(
  visibleTo: number[] | undefined,
  userId: number | undefined
): boolean {
  if (!visibleTo || visibleTo.length === 0) return true
  return userId !== undefined && visibleTo.includes(userId)
}
