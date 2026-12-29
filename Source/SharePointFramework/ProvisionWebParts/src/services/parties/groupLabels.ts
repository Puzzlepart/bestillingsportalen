import { DEFAULT_GROUP_PREFIX, resolveGroupPrefix, stripGroupPrefix } from './partyConfig'
import { withPartyIcon } from './partyIcons'
import { parsePartyIcon, parsePartyType } from './partyMarker'

export interface IGroupLabel {
  /** The short name, with the icon in front for a party that has one. */
  label: string
  /** The type of party, for groups made with Samarbeidsparter. */
  partyType?: string
}

export type GetGroupLabel = (title: string) => IGroupLabel

/**
 * How to show the groups of a site, by title: without «<site title> – », and with
 * the icon of a party. The same names as in the group picker. A group that is not
 * in `groups`, for example a deleted one, only loses the prefix. Two groups that
 * would look the same keep their full titles, so the owner never removes a guest
 * from the wrong one.
 */
export const createGroupLabels = (
  groups: { Title: string; Description?: string }[],
  siteTitle: string
): GetGroupLabel => {
  const prefix = siteTitle ? resolveGroupPrefix(DEFAULT_GROUP_PREFIX, siteTitle) : ''
  const shortName = (title: string): string => stripGroupPrefix(title, prefix)
  const byTitle = new Map<string, { Title: string; Description?: string }>()
  const uses = new Map<string, number>()
  for (const group of groups) {
    byTitle.set(group.Title.toLowerCase(), group)
    const key = shortName(group.Title).toLowerCase()
    uses.set(key, (uses.get(key) || 0) + 1)
  }
  return (title) => {
    const description = byTitle.get(title.toLowerCase())?.Description
    const short = shortName(title)
    const name = (uses.get(short.toLowerCase()) || 0) > 1 ? title : short
    return {
      label: withPartyIcon(parsePartyIcon(description), name),
      partyType: parsePartyType(description)
    }
  }
}
