/** The longest description Microsoft Graph accepts for a group, a team or a community. */
export const MAX_DESCRIPTION_LENGTH = 1024

/**
 * Whether the description is longer than Microsoft Graph accepts. An empty one
 * is not too long: whether the field may be empty is up to its `required`.
 */
export function isDescriptionTooLong(value: unknown): boolean {
  return typeof value === 'string' && value.length > MAX_DESCRIPTION_LENGTH
}

/**
 * Whether a description over the limit stops the request from being sent.
 * The form shows what is typed at once, but the column, which is what is sent,
 * gets it a moment later, so both have to be within the limit. A hidden field
 * never stops the request: the requester cannot see or fix the text, and
 * ProcessProvisionRequest shortens it.
 *
 * @param field The description field as it is for the selected type
 * @param typed The text shown in the field
 * @param column The text the request is sent with
 */
export function tooLongDescriptionStopsSaving(
  field: { hidden?: boolean } | undefined,
  typed: unknown,
  column: unknown
): boolean {
  if (!field || field.hidden) return false
  return isDescriptionTooLong(typed) || isDescriptionTooLong(column)
}
