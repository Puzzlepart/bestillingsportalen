import { calculateAliasValue } from './calculateAlias'

/**
 * Prefix and suffix text from one of the lists that can hold a naming
 * convention: the `NamingConvention` row in `Provisioning Request Settings`,
 * a type in `Provisioning Types` or a template in `Teams Templates`.
 *
 * The attribute columns (`PrefixUseAttribute`, `PrefixAttribute`,
 * `SuffixUseAttribute`, `SuffixAttribute`) are not used: neither the web part
 * nor `ProcessProvisionRequest` reads the user's profile.
 */
export interface INamingConvention {
  prefixText?: string
  suffixText?: string
}

/** Where the prefix and suffix came from. */
export type NamingConventionLevel = 'teamTemplate' | 'type' | 'global' | 'none'

export interface ISpaceNamingInput {
  /** `UseNamingConventions` in `Provisioning Request Settings`. */
  useNamingConventions: boolean
  /** The `NamingConvention` row in `Provisioning Request Settings`. */
  global?: INamingConvention
  /** Prefix Text and Suffix Text on the selected type in `Provisioning Types`. */
  type?: INamingConvention
  /**
   * Prefix Text and Suffix Text on the Teams template that goes in
   * `TeamsTemplate` on the request. Leave it out when the space does not
   * become a team, or when no template is chosen.
   */
  teamTemplate?: INamingConvention
  /**
   * The selected type is a Viva Engage community. `ProcessProvisionRequest`
   * names the community from `SpaceDisplayName`, whatever
   * `UseNamingConventions` says.
   */
  isVivaEngage?: boolean
}

export interface ISpaceNames {
  /** Where `prefix` and `suffix` came from. */
  level: NamingConventionLevel
  /** Written to `Prefix` on the request. */
  prefix: string
  /** Written to `Suffix` on the request. */
  suffix: string
  /**
   * The name the group, team, site or community gets when
   * `ProcessProvisionRequest` creates it. This is what the form previews.
   */
  displayName: string
  /** Whether `prefix` and `suffix` are part of `displayName`. */
  inDisplayName: boolean
  /** Written to `SpaceDisplayName` on the request: prefix + title + suffix. */
  spaceDisplayName: string
  /** Written to `SiteAlias` and `MailboxAlias`, and the last part of `SiteURL`. */
  alias: string
}

const hasText = (convention?: INamingConvention): boolean =>
  !!(convention?.prefixText || convention?.suffixText)

/**
 * Picks the naming convention for a request and builds the names that go on
 * it. The form preview and the submitted request both use this, so the
 * preview shows what is created.
 *
 * With `UseNamingConventions = true` the first level with Prefix Text or
 * Suffix Text set wins, as a whole (prefix and suffix are not mixed across
 * levels): the Teams template, then the type, then the global row. The display
 * name, alias and URL all get the prefix and suffix.
 *
 * With `UseNamingConventions = false` only the type's prefix and suffix are
 * used, and only in the alias and URL. `ProcessProvisionRequest` names the
 * group, team and site from `Title`, so the display name is the title as
 * entered. Viva Engage communities are the exception: they are named from
 * `SpaceDisplayName` and get the prefix and suffix too. This is the behaviour
 * from before 1.3.0, and it is kept as it is.
 *
 * @param title Title as entered by the user (the request's `Title`)
 * @param input Settings and the conventions on the selected type and template
 */
export function resolveSpaceNames(title: string, input: ISpaceNamingInput): ISpaceNames {
  let level: NamingConventionLevel = 'none'
  let convention: INamingConvention | undefined

  if (input.useNamingConventions) {
    if (hasText(input.teamTemplate)) {
      level = 'teamTemplate'
      convention = input.teamTemplate
    } else if (hasText(input.type)) {
      level = 'type'
      convention = input.type
    } else if (hasText(input.global)) {
      level = 'global'
      convention = input.global
    }
  } else if (hasText(input.type)) {
    level = 'type'
    convention = input.type
  }

  const prefix = convention?.prefixText ?? ''
  const suffix = convention?.suffixText ?? ''
  const spaceDisplayName = `${prefix}${title}${suffix}`
  const inDisplayName = input.useNamingConventions || !!input.isVivaEngage

  return {
    level,
    prefix,
    suffix,
    displayName: inDisplayName ? spaceDisplayName : title,
    inDisplayName,
    spaceDisplayName,
    alias: `${prefix}${calculateAliasValue(title, { prefixText: prefix, suffixText: suffix })}${suffix}`
  }
}
