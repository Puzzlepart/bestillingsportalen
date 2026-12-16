/**
 * Parties are recognised by a marker at the start of the SharePoint group
 * description: "Samarbeidspart: <type>." The same marker is used by the
 * PowerShell prototype (New-Samarbeidspart.ps1), so groups created by either
 * are found by both.
 */
export const PARTY_MARKER_PREFIX = 'Samarbeidspart: '

const ICON_LABEL = 'Ikon: '

/**
 * Builds the group description for a new party, e.g.
 * "Samarbeidspart: Leverandør. Ikon: 🚚. Opprettet med Samarbeidsparter."
 */
export const buildPartyDescription = (typeLabel: string, extra?: string, icon?: string): string =>
  `${PARTY_MARKER_PREFIX}${typeLabel}.${icon ? ` ${ICON_LABEL}${icon}.` : ''}${extra ? ` ${extra}` : ''}`

/**
 * Returns the party type label from a group description, or undefined when
 * the description does not carry the party marker.
 */
export const parsePartyType = (description: string | undefined): string | undefined => {
  if (!description || !description.startsWith(PARTY_MARKER_PREFIX)) return undefined
  const rest = description.substring(PARTY_MARKER_PREFIX.length)
  const type = rest.split('.')[0].trim()
  return type || undefined
}

/** Returns the party's icon from a group description, or undefined when it has none. */
export const parsePartyIcon = (description: string | undefined): string | undefined => {
  if (!description || !description.startsWith(PARTY_MARKER_PREFIX)) return undefined
  const match = /\.\s*Ikon:\s*([^\s.]+)\./.exec(description)
  return match ? match[1] : undefined
}

/**
 * Returns the description with the icon set, changed or (without an icon)
 * removed. A description without the party marker is returned as it is.
 */
export const setPartyIcon = (description: string | undefined, icon?: string): string => {
  const value = description || ''
  if (!value.startsWith(PARTY_MARKER_PREFIX)) return value
  const without = value.replace(/\.\s*Ikon:\s*[^\s.]+\./, '.')
  if (!icon) return without
  const end = without.indexOf('.')
  if (end < 0) return `${without}. ${ICON_LABEL}${icon}.`
  return `${without.substring(0, end + 1)} ${ICON_LABEL}${icon}.${without.substring(end + 1)}`
}
