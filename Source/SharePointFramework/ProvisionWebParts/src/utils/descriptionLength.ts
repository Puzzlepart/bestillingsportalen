/** The longest description Microsoft Graph accepts for a group, a team or a community. */
export const MAX_DESCRIPTION_LENGTH = 1024

/**
 * Whether the description is longer than Microsoft Graph accepts. An empty one
 * is not too long: whether the field may be empty is up to its `required`.
 */
export function isDescriptionTooLong(value: unknown): boolean {
  return typeof value === 'string' && value.length > MAX_DESCRIPTION_LENGTH
}
