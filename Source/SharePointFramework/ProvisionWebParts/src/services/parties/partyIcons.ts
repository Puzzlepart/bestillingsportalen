/**
 * Icons a party can have. They are emoji, because the SharePoint quick launch
 * shows text only: an emoji in the link title is the one kind of icon that
 * shows there. The first group is by trade, the second by colour.
 */
export const PARTY_ICONS: string[] = [
  '🏗️',
  '📐',
  '🔧',
  '⚡',
  '💧',
  '🔥',
  '🧱',
  '🚚',
  '🚧',
  '🌳',
  '🏢',
  '🛡️',
  '⚖️',
  '📊',
  '💼',
  '🖥️',
  '🧪',
  '📦',
  '🟥',
  '🟧',
  '🟨',
  '🟩',
  '🟦',
  '🟪',
  '⬛'
]

const ICON_MAX_LENGTH = 16

/**
 * Returns the icon when it can be stored in the party marker: short, without
 * whitespace and full stops. Anything else gives undefined.
 */
export const normalizePartyIcon = (value: unknown): string | undefined => {
  if (typeof value !== 'string') return undefined
  const icon = value.trim()
  if (!icon || icon.length > ICON_MAX_LENGTH || /[\s.]/.test(icon)) return undefined
  return icon
}

/** Puts the icon in front of a title, e.g. "🚚 Leverandør – Leverandør A". */
export const withPartyIcon = (icon: string | undefined, title: string): string =>
  icon ? `${icon} ${title}` : title

/** Removes the icon from the front of a title. Other titles are returned as they are. */
export const withoutPartyIcon = (icon: string | undefined, title: string): string =>
  icon && title.startsWith(icon) ? title.substring(icon.length).trim() : title
