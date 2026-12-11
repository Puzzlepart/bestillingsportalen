/**
 * Parses the `SiteClassifications` value from the "Provisioning Request
 * Settings" list into the classes the order form offers.
 *
 * The value is a comma-separated list, the same format as `ClassificationList`
 * in Entra ID, which `SyncGroupSettings` copies into the setting. One class per
 * line is accepted too, since the Value column is multi-line text. Each class
 * is trimmed and normalized to NFC, so a letter such as "Å" typed as "A" plus
 * a combining ring is stored the same way as the precomposed letter. Empty
 * entries and duplicates are dropped.
 *
 * Anything that is not text (unset, or a 'true'/'false' value the settings
 * reader has turned into a boolean) gives no classes, which hides the field.
 */
export function parseSiteClassifications(value: unknown): string[] {
  if (typeof value !== 'string') return []
  const classes: string[] = []
  for (const part of value.split(/[,\r\n]+/)) {
    const classification = part.normalize('NFC').trim()
    if (classification && !classes.includes(classification)) {
      classes.push(classification)
    }
  }
  return classes
}
