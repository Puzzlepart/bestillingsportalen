import { Slot } from '@fluentui/react-components'
import { FluentIconName } from '../../icons'
import { IProvisionInstance } from '../../services/provisionInstances'
import { IRegionalOption } from '../../utils/regionalSettings'
import { IBaseComponentProps } from '../types'

/**
 * Default title of the SharePoint site group used to gate access to the
 * web part when `requireProvisionAccess` is enabled. Previously resolved
 * from PP365's shared `.resx` resources
 * (`Security_SiteGroup_ProvisionPortal_Title`). English installs of PP365
 * named the group "Provision portal" — override with the
 * `provisionAccessGroupTitle` web part property in that case.
 */
export const DEFAULT_PROVISION_ACCESS_GROUP = 'Bestillingsportalen'

export interface ITypeFieldConfiguration {
  typeName: string
  displayName?: string
  fieldConfigurations?: Record<string, IFieldDisplayNameConfiguration>
  hiddenFields?: string
  requiredFields?: string
}

export interface IFieldDisplayNameConfiguration {
  displayName?: string
  description?: string
  placeholder?: string
}

export interface IProjectProvisionProps extends IBaseComponentProps {
  // General
  buttonLabel?: string
  autoOwner?: boolean
  renderMode?: 'button' | 'inline'
  parentMode?: boolean

  // Visuals
  drawerSize?: 'medium' | 'full'
  siteTypeRenderMode?: string
  expirationDateMode?: string

  // Titles and descriptions
  level0Header?: string
  level0Description?: string
  level1Header?: string
  level1Description?: string
  level2Header?: string
  level2Description?: string
  footerDescription?: string

  // Hide/show
  hideStatusMenu?: boolean
  hideSettingsMenu?: boolean

  // Field logic
  defaultExpirationDate?: string
  readOnlyGroupLogic?: boolean
  showTeamTemplateField?: boolean
  /** Lets the user choose language and time zone from `Locales` and `Time Zones` */
  allowRegionalChoice?: boolean

  // Advanced
  provisionUrl: string
  requireProvisionAccess?: boolean
  provisionAccessGroupTitle?: string
  hasProjectProvisionAccess?: boolean
  isTeamsContext?: boolean
  /** Written to `Requested Source` on new requests: the Teams tab/app or the site page the order came from */
  requestedSource?: string
  /** Instances from the tenant registry the current user has access to (Teams only) */
  provisionInstances?: IProvisionInstance[]
  /** Switches the active instance (Teams only, when more than one is accessible) */
  onSwitchInstance?: (url: string) => void
  fields?: IProvisionField[]
  typeFieldConfigurations?: ITypeFieldConfiguration[]
  excludedTypes?: string[]
  debugMode?: boolean

  // Other
  disabled?: boolean
  icon?: Slot<'span'>
  appearance?: 'secondary' | 'primary' | 'outline' | 'subtle' | 'transparent'
  size?: 'small' | 'medium' | 'large'
}

export interface IProjectProvisionState {
  loading: boolean
  error?: Error
  accessDenied?: boolean
  siteNotFound?: boolean
  showProvisionDrawer: boolean
  showProvisionStatus: boolean
  showProvisionSettings: boolean
  showProvisionConfirmation?: boolean
  isProvisionSiteAdmin?: boolean
  settings: any[]
  types?: Record<string, any>
  siteTemplates?: Record<string, any>
  teamTemplates?: Record<string, any>
  sensitivityLabels?: Record<string, any>
  sensitivityLabelsLibrary?: Record<string, any>
  retentionLabels?: Record<string, any>
  /** Languages from the `Locales` list (empty when it could not be read) */
  locales?: IRegionalOption[]
  /** Time zones from the `Time Zones` list (empty when it could not be read) */
  timeZones?: IRegionalOption[]
  /**
   * Classes the order form offers, from the `SiteClassifications` setting. Empty
   * when the setting is empty, or when the 'Provisioning Requests' list lacks the
   * Classification column - the field is hidden then.
   */
  classifications?: string[]
  requests?: any[]
  properties: Record<string, any>
  refetch?: number
  isRefetching?: boolean
  searchTerm?: string
}

export interface IProvisionField {
  order: number
  fieldName: string
  displayName: string
  description?: string
  placeholder?: string
  dataType?: string
  iconName?: FluentIconName
  disabled?: boolean
  required?: boolean
  hidden?: boolean
  level?: number
}
