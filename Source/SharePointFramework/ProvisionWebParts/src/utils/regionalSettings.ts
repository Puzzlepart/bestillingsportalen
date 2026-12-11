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

/**
 * A valid ID as text: 1-9 digits without a leading zero. `ProcessProvisionRequest`
 * reads the same rows with the same rule, and `Test-Installation.ps1` too, so
 * all three fall back to 1044 and 4 for the same values. Nine digits keep the
 * value well inside a 32-bit integer.
 */
const VALID_ID = /^[1-9]\d{0,8}$/

/** The largest ID `VALID_ID` lets through. */
const MAX_ID = 999999999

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
 * Reads an LCID or time zone ID. Accepts a positive whole number up to
 * 999999999, or a text of 1-9 digits without a leading zero (surrounding
 * spaces are ignored). Returns `undefined` for anything else.
 */
export function parseRegionalId(value: unknown): number | undefined {
  if (typeof value === 'number') {
    return Number.isInteger(value) && value > 0 && value <= MAX_ID ? value : undefined
  }
  if (typeof value === 'string' && VALID_ID.test(value.trim())) {
    return parseInt(value.trim(), 10)
  }
  return undefined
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
