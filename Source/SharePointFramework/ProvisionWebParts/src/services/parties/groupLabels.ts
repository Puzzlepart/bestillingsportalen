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
 * in `groups`, for example a deleted one, only loses the prefix. A group that would
 * look like another one keeps its full title, so the owner never removes a guest
 * from the wrong one. That cannot be known without `groups`, so then every group
 * keeps its full title.
 */
export const createGroupLabels = (
  groups: { Title: string; Description?: string }[] | undefined,
  siteTitle: string
): GetGroupLabel => {
  if (!groups) return (title) => ({ label: title })
  const prefix = siteTitle ? resolveGroupPrefix(DEFAULT_GROUP_PREFIX, siteTitle) : ''
  const shortName = (title: string): string => stripGroupPrefix(title, prefix)
  const descriptions = new Map<string, string | undefined>()
  const titlesByShortName = new Map<string, string[]>()
  for (const group of groups) {
    const title = group.Title.toLowerCase()
    const short = shortName(title)
    descriptions.set(title, group.Description)
    titlesByShortName.set(short, [...(titlesByShortName.get(short) || []), title])
  }
  return (title) => {
    const key = title.toLowerCase()
    const description = descriptions.get(key)
    const isAmbiguous = (titlesByShortName.get(shortName(key)) || []).some((t) => t !== key)
    return {
      label: withPartyIcon(parsePartyIcon(description), isAmbiguous ? title : shortName(title)),
      partyType: parsePartyType(description)
    }
  }
}
