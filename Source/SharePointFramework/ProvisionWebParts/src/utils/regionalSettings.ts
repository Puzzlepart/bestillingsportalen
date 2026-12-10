/**
 * Language (LCID) and time zone for new orders.
 *
 * The defaults come from the `DefaultLCID` and `DefaultTimeZone` rows in
 * `Provisioning Request Settings`. When a row is missing or its value is not
 * a positive whole number, the web part uses Norwegian (1044) and
 * (UTC+01:00) Amsterdam, Berlin, ... (4), the values it always sent before
 * the settings were read.
 */

/** Language the web part sends when `DefaultLCID` is missing or invalid. */
export const FALLBACK_LCID = 1044

/** Time zone the web part sends when `DefaultTimeZone` is missing or invalid. */
export const FALLBACK_TIME_ZONE_ID = 4

/** Upper bound for an ID: the Logic App and SharePoint handle them as 32-bit integers. */
const MAX_ID = 2147483647

/** An entry from the `Locales` or `Time Zones` list. */
export interface IRegionalOption {
  id: number
  title: string
}

/** Language and time zone an order is sent with. */
export interface IRegionalSettings {
  lcid: number
  timeZoneId: number
}

/**
 * Reads an LCID or time zone ID. Accepts a positive whole number, or a text
 * that holds only one (surrounding spaces are ignored). Returns `undefined`
 * for anything else.
 */
export function parseRegionalId(value: unknown): number | undefined {
  let parsed: number
  if (typeof value === 'number') {
    parsed = value
  } else if (typeof value === 'string' && /^\d+$/.test(value.trim())) {
    parsed = parseInt(value.trim(), 10)
  } else {
    return undefined
  }
  return Number.isInteger(parsed) && parsed > 0 && parsed <= MAX_ID ? parsed : undefined
}

/**
 * The defaults from `Provisioning Request Settings`, with 1044 and 4 when a
 * row is missing or invalid.
 *
 * @param settings Settings as `ProvisionService.getProvisionRequestSettings` returns them
 */
export function getRegionalDefaults(
  settings: { title: string; value?: unknown }[] | undefined
): IRegionalSettings {
  const setting = (title: string) => settings?.find((s) => s.title === title)?.value
  return {
    lcid: parseRegionalId(setting('DefaultLCID')) ?? FALLBACK_LCID,
    timeZoneId: parseRegionalId(setting('DefaultTimeZone')) ?? FALLBACK_TIME_ZONE_ID
  }
}

/**
 * The language and time zone an order is sent with. The user's choice is used
 * only when choosing is turned on and the choice is a valid ID; otherwise the
 * defaults from the settings are used.
 *
 * @param settings Settings as `ProvisionService.getProvisionRequestSettings` returns them
 * @param chosen The `language` and `timeZone` values from the form
 * @param allowChoice Whether the web part lets the user choose (`allowRegionalChoice`)
 */
export function resolveRegionalSettings(
  settings: { title: string; value?: unknown }[] | undefined,
  chosen: { language?: unknown; timeZone?: unknown },
  allowChoice: boolean
): IRegionalSettings {
  const defaults = getRegionalDefaults(settings)
  if (!allowChoice) return defaults
  return {
    lcid: parseRegionalId(chosen.language) ?? defaults.lcid,
    timeZoneId: parseRegionalId(chosen.timeZone) ?? defaults.timeZoneId
  }
}

/**
 * Turns list items into options: drops items without a valid ID or a title,
 * and keeps only the first item for each ID.
 *
 * @param items Items from `Locales` or `Time Zones`
 * @param idField `LCID` or `TimeZoneId`
 */
export function toRegionalOptions(
  items: Record<string, any>[] | undefined,
  idField: string
): IRegionalOption[] {
  const seen = new Set<number>()
  const options: IRegionalOption[] = []
  for (const item of items ?? []) {
    const id = parseRegionalId(item?.[idField])
    const title = typeof item?.Title === 'string' ? item.Title.trim() : ''
    if (id === undefined || !title || seen.has(id)) continue
    seen.add(id)
    options.push({ id, title })
  }
  return options
}

/**
 * The name of a language or time zone, from the `Locales` or `Time Zones`
 * list. `undefined` when the list does not have the ID.
 */
export function getRegionalTitle(
  options: IRegionalOption[] | undefined,
  id: number
): string | undefined {
  return options?.find((option) => option.id === id)?.title
}
