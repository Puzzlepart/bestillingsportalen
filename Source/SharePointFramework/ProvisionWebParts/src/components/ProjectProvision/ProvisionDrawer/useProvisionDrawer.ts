import { useContext, useState, useMemo, useRef } from 'react'
import { useMotion } from '@fluentui/react-motion-preview'
import { useMotionStyles } from './motionStyles'
import { ProjectProvisionContext } from '../context'
import { getGUID } from '@pnp/core'
import { IProvisionRequestItem } from '../../../models/IProvisionRequestItem'
import { useId } from '@fluentui/react-components'
import strings from 'ProvisionWebPartsStrings'
import { getFieldsForType } from '../getFieldsForType'
import { normalizeHubSiteId } from '../../../utils/normalizeHubSiteId'
import { tooLongDescriptionStopsSaving } from '../../../utils/descriptionLength'
import { parseMinimumOwners } from '../../../utils/parseMinimumOwners'
import { resolveRegionalSettings } from '../../../utils/regionalSettings'
import { ISpaceNames, resolveSpaceNames } from '../resolveSpaceNames'
import {
  getRequestGuests,
  IExternalSharingState,
  isExternalSharingRequested,
  markHiddenGuestField
} from '../externalSharing'
import {
  applyProjectPropertiesFromMetadata,
  applyTaxonomyUpdatesAfterAdd
} from '../applyProjectPropertiesFromMetadata'

/**
 * Component logic hook for `ProvisionDrawer`. This hook is responsible for
 * fetching data, sorting, filtering and other logic.
 */
export const useProvisionDrawer = () => {
  const context = useContext(ProjectProvisionContext)
  const levels = [
    {
      key: 'initial',
      title: context.props.level0Header,
      description: context.props.level0Description
    },
    {
      key: 'classification',
      title: context.props.level1Header,
      description: context.props.level1Description
    },
    {
      key: 'metadata',
      title: context.props.level2Header,
      description: context.props.level2Description
    }
  ]
  const [currentLevel, setCurrentLevel] = useState(0)
  const motionStyles = useMotionStyles()

  const toolbarBackIconMotion = useMotion<HTMLButtonElement>(currentLevel > 0)
  const levelMotions = Array.from({ length: levels.length }, (_, i) =>
    useMotion<HTMLDivElement>(i === currentLevel)
  )

  const selectedType = context.column.get('type')
  const classifications: string[] = context.state.classifications ?? []

  const typeDefaults = context.state.types?.find((t) => t.title === selectedType)
  const enableExternalSharing = typeDefaults?.externalSharing
  const externalSharingState: IExternalSharingState = {
    typeAllowsExternalSharing: !!enableExternalSharing,
    externalSharing: !!context.column.get('externalSharing')
  }

  // Without classes to offer (SiteClassifications is empty, or the Classification
  // column is missing) the classification field is hidden. It is marked hidden here,
  // not only in its field config, so a required classification field does not block
  // the save button when it cannot be shown. The same goes for the Gjest(er) field
  // when the form hides it - see markHiddenGuestField.
  const fieldsToUse = markHiddenGuestField(
    (selectedType && context.props.typeFieldConfigurations
      ? getFieldsForType(context.props.fields, context.props.typeFieldConfigurations, selectedType)
      : context.props.fields
    ).map((field) =>
      field.fieldName === 'classification' && classifications.length === 0
        ? { ...field, hidden: true }
        : field
    ),
    externalSharingState
  )

  const currentTypeConfig = context.state.types?.find((t) => t.title === selectedType)
  const currentTemplate = currentTypeConfig?.templateId
    ? context.state.siteTemplates?.find(
        (template) => template.id.toString() === currentTypeConfig.templateId
      )
    : null

  const getField = (fieldName: string) => {
    return fieldsToUse.find((field) => field.fieldName === fieldName)
  }

  const getGlobalSetting = (setting: string) => {
    return context.state.settings?.find((t) => t.title === setting)?.value
  }

  // Language and time zone the order is sent with: DefaultLCID and
  // DefaultTimeZone from the settings (1044 and 4 when they are missing or
  // invalid), or the user's choice when the web part allows it. Parent mode
  // orders use the same values.
  const regional = resolveRegionalSettings(
    context.state.settings,
    { language: context.column.get('language'), timeZone: context.column.get('timeZone') },
    !!context.props.allowRegionalChoice
  )

  /**
   * The value a field is submitted with. `language` and `timeZone` always have
   * one, so a configuration that marks them required never blocks saving.
   */
  const getFieldValue = (fieldName: string) => {
    if (fieldName === 'language') return regional.lcid
    if (fieldName === 'timeZone') return regional.timeZoneId
    return context.column.get(fieldName)
  }

  const enableSensitivityLabels = getGlobalSetting('EnableSensitivityLabels')
  const enableSensitivityLabelsLibrary = getGlobalSetting('EnableSensitivityLabelsLibrary')
  const enableRetentionLabels = getGlobalSetting('EnableRetentionLabels')
  const enableExpirationDate = getGlobalSetting('EnableExpirationDate')
  const enableReadOnlyGroup = getGlobalSetting('EnableReadOnlyGroup')
  const enableInternalChannel = getGlobalSetting('EnableInternalChannel')
  const managedPath = getGlobalSetting('SPOManagedPath')

  const minimumOwners = parseMinimumOwners(getGlobalSetting('MinimumOwners'))

  // `webAbsoluteUrl.split(managedPath)[0]` keeps its trailing slash, so it must
  // not be joined with another '/' — the resulting double slash makes the URL
  // differ from the one the provisioning engine creates.
  const urlPrefix = `${context.props.webAbsoluteUrl
    .split(managedPath)[0]
    .replace(/\/+$/, '')}/${managedPath}/`
  const aliasSuffix = '@' + context.props.pageContext.user.loginName.split('@')[1]

  // A type that points at a specific `DefaultHub` is always hub associated —
  // otherwise the configured hub would be silently dropped on save.
  const joinHub = !!currentTypeConfig?.joinHub || !!currentTypeConfig?.defaultHub

  const usesDifferentHub =
    joinHub &&
    !!context.column.get('hubSite') &&
    normalizeHubSiteId(context.column.get('hubSite')) !==
      normalizeHubSiteId(context.props.pageContext.legacyPageContext.hubSiteId)

  const hubResolveFailed = joinHub && !!context.column.get('hubSiteResolveFailed')

  const spaceTypeInternal = context.state.types?.find(
    (t) => t.title === context.column.get('type')
  )?.type

  const isTeam = spaceTypeInternal === 'Microsoft Teams Team'
  const isViva = spaceTypeInternal === 'Viva Engage Community'

  // The Teams template that goes in `TeamsTemplate` on the request. Until the
  // user picks one, the request gets 'standard', which has no naming convention.
  const becomesTeam = !isViva && (isTeam || !!context.column.get('teamify'))
  const selectedTeamTemplate =
    becomesTeam && context.state.properties.teamTemplate
      ? context.state.teamTemplates?.find((t) => t.title === context.column.get('teamTemplate'))
      : undefined

  // The settings reader turns 'true' into the boolean true. Compare on the
  // text form, so 'True' and 'False' are read as the Logic App's bool() does.
  const useNamingConventions =
    String(getGlobalSetting('UseNamingConventions')).toLowerCase() === 'true'

  /**
   * Names for a title with the naming convention that applies to the selected
   * type and Teams template. The preview and the request both use this.
   */
  const getSpaceNames = (title: string): ISpaceNames =>
    resolveSpaceNames(title ?? '', {
      useNamingConventions,
      global: getGlobalSetting('NamingConvention'),
      type: currentTypeConfig?.namingConvention,
      teamTemplate: selectedTeamTemplate?.namingConvention,
      isVivaEngage: isViva
    })

  const [siteExists, setSiteExists] = useState(false)
  const [requestExists, setRequestExists] = useState(false)
  const [isSaving, setIsSaving] = useState(false)
  const isSavingRef = useRef(false)

  // People entries without an email/principal key cannot be resolved
  // server-side by validateUpdateListItem — catch them before submitting.
  const hasUnresolvedProvisionUsers = () =>
    ['owner', 'member', 'requestedBy'].some((field) => {
      const users = context.column.get(field)
      if (!Array.isArray(users)) return false
      return users.some((user) => !user?.secondaryText && !user?.id)
    })

  const submitProvisionRequest = async (): Promise<boolean | 'conflict' | 'userResolveError'> => {
    const spaceNames = getSpaceNames(context.column.get('name'))
    const alias = spaceNames.alias

    // Re-validate right before submitting — the debounced check while typing
    // can be stale or still in flight when the user clicks save.
    const [existingSite, pendingRequest] = await Promise.all([
      context.props.provisionService.siteExists(`${urlPrefix}${alias}`),
      context.props.provisionService.provisionRequestExists(alias, context.props.provisionUrl)
    ])
    if (existingSite || pendingRequest) {
      setSiteExists(existingSite)
      setRequestExists(pendingRequest)
      return 'conflict'
    }

    if (hasUnresolvedProvisionUsers()) {
      return 'userResolveError'
    }

    // Hub site of the CURRENT site (empty when not hub associated). Replaces
    // PP365's `portalDataService.url`, which pointed at the portfolio hub.
    const currentHubUrl = (await context.props.provisionService.getCurrentHubSite())?.url ?? ''

    const sensitivityLabelId = context.state.sensitivityLabels?.find(
      (t) => t.labelName === context.column.get('sensitivityLabel')
    )?.labelId

    const sensitivityLabelLibraryId = context.state.sensitivityLabelsLibrary?.find(
      (t) => t.labelName === context.column.get('sensitivityLabelLibrary')
    )?.labelId

    // Only a class the form offered, from a field that is shown: a class chosen
    // before switching to a type that hides the field is not sent. Left out of the
    // request when empty, so nothing is written to the Classification column.
    const classificationField = getField('classification')
    const selectedClassification = String(context.column.get('classification') ?? '').trim()
    const classification =
      classificationField &&
      !classificationField.hidden &&
      classifications.includes(selectedClassification)
        ? selectedClassification
        : ''

    const expirationDate =
      context.props.expirationDateMode === 'date'
        ? context.column.get('expirationDate')
        : context.state.properties.expirationDate

    // Determine PnP template URL based on selected type
    const pnpTemplateUrl = currentTemplate?.pnpTemplateUrl || null
    const shouldApplyTemplate = !!currentTemplate && !!pnpTemplateUrl

    const parentSite = context.props.parentMode
      ? {
          SiteId: context.props.pageContext.site.id.toString(),
          Title: context.props.pageContext.web.title,
          SPWebURL: context.props.pageContext.web.absoluteUrl,
          HubSiteUrl: currentHubUrl
        }
      : undefined

    const requestItem: IProvisionRequestItem = {
      Title: context.column.get('name'),
      SpaceDisplayName: spaceNames.spaceDisplayName,
      Description: context.column.get('description'),
      BusinessJustification: context.column.get('justification'),
      AdditionalInfo: context.column.get('additionalInfo'),
      SpaceType: context.column.get('type'),
      SpaceTypeInternal: spaceTypeInternal,
      Teamify: isTeam ? true : isViva ? false : context.column.get('teamify') || false,
      TeamsTemplate:
        context.column.get('teamify') || isTeam
          ? context.state.properties.teamTemplate || 'standard'
          : '',
      OwnersId: context.column.get('owner'),
      MembersId: context.column.get('member'),
      RequestedById: context.column.get('requestedBy'),
      ConfidentialData: context.column.get('isConfidential'),
      Metadata: context.column.get('metadata'),
      Visibility: context.state.properties.privacy || 'Private',
      ExternalSharingRequired: isExternalSharingRequested(externalSharingState),
      Guests: getRequestGuests(getField, externalSharingState, context.column.get('guest')),
      ...(classification ? { Classification: classification } : {}),
      SensitivityLabelName: context.column.get('sensitivityLabel'),
      SensitivityLabelId: sensitivityLabelId,
      SensitivityLabelLibraryName: context.column.get('sensitivityLabelLibrary'),
      SensitivityLabelLibraryId: sensitivityLabelLibraryId,
      RetentionLabelName: context.column.get('retentionLabel'),
      ApplyPnPTemplate: shouldApplyTemplate,
      PnPTemplateURL: {
        Description: pnpTemplateUrl,
        Url: pnpTemplateUrl
      },
      ExpirationDate: expirationDate,
      ReadOnlyGroup: context.column.get('readOnlyGroup'),
      InternalChannel:
        context.props.readOnlyGroupLogic && context.column.get('readOnlyGroup')
          ? context.column.get('internalChannel')
          : false,
      RequestedSource: context.props.requestedSource || strings.Provision.RequestedSource,
      SpaceImage: context.column.get('image')?.split(',')[1],
      SiteURL: {
        Description: `${urlPrefix}${alias}`,
        Url: `${urlPrefix}${alias}`
      },
      SiteAlias: alias,
      MailboxAlias: alias,
      TimeZoneId: regional.timeZoneId,
      LCID: regional.lcid,
      JoinHub: joinHub,
      HubSiteTitle: joinHub ? context.column.get('hubSiteTitle') || '' : '',
      HubSite: joinHub ? context.column.get('hubSite') || '' : '',
      ParentSite: context.props.parentMode ? parentSite?.SPWebURL : '',
      Prefix: spaceNames.prefix,
      Suffix: spaceNames.suffix,
      // Always Submitted, also with EnableAutoApproval: ProcessApprovalRequest approves the
      // request (Status and content approval) on the server. A request the requester sets to
      // Approved is never provisioned (GHSA-hqv3-3828-74v5).
      Status: 'Submitted',
      Stage: 'Submitted',
      RequestKey: getGUID()
    }

    const isParentMode = !!context.props.parentMode
    const targetHubSiteUrl = usesDifferentHub ? context.column.get('hubSiteUrl') : ''
    const hubUrl = targetHubSiteUrl || (isParentMode ? parentSite.HubSiteUrl : currentHubUrl)
    if (hubUrl) {
      const properties: Record<string, any> = {
        Title: context.column.get('name'),
        GtSiteUrl: `${urlPrefix}${alias}`
      }
      if (isParentMode) {
        properties.GtParentProjects = `[{"SiteId":"${parentSite.SiteId}","Title":"${parentSite.Title}","SPWebURL":"${parentSite.SPWebURL}","HubSiteUrl":"${parentSite.HubSiteUrl}"}]`
      }
      const baseKeyCount = Object.keys(properties).length

      const { taxonomyUpdates } = await applyProjectPropertiesFromMetadata(
        properties,
        context.column.get('metadata'),
        hubUrl,
        context.props.provisionService
      )
      const hasMetadata =
        Object.keys(properties).length > baseKeyCount || taxonomyUpdates.length > 0

      if (isParentMode || hasMetadata) {
        const added = (await context.props.provisionService.addProjectData(properties, hubUrl)) as
          | { Id?: number }
          | undefined
        if (added?.Id && taxonomyUpdates.length > 0) {
          await applyTaxonomyUpdatesAfterAdd(
            added.Id,
            hubUrl,
            taxonomyUpdates,
            context.props.provisionService
          )
        }
      }
    }

    return await context.props.provisionService.addProvisionRequests(
      requestItem,
      context.props.provisionUrl
    )
  }

  /**
   * Submits the provision request, guarding against double submits. Without
   * the guard a double click fires two concurrent submits, and the duplicate
   * check in `submitProvisionRequest` can't catch the second one — neither has
   * added its request to the list by the time both run their check, so two
   * requests for the same site end up in the list.
   *
   * The ref is what actually blocks the second click: `isSaving` may not have
   * been committed yet when the two click events arrive back to back.
   */
  const onSave = async (): Promise<boolean | 'conflict' | 'busy' | 'userResolveError'> => {
    if (isSavingRef.current) return 'busy'
    isSavingRef.current = true
    setIsSaving(true)
    try {
      return await submitProvisionRequest()
    } catch (error) {
      // eslint-disable-next-line no-console
      console.warn('(useProvisionDrawer) (onSave) Failed to submit provision request:', error)
      return false
    } finally {
      // require-atomic-updates false positive: the ref is set synchronously
      // before the awaits, exactly to make this guard race-free
      // eslint-disable-next-line require-atomic-updates
      isSavingRef.current = false
      setIsSaving(false)
    }
  }

  const duplicateOwnerMembers = useMemo(() => {
    const owners: any[] = context.column.get('owner') || []
    const members: any[] = context.column.get('member') || []
    if (owners.length === 0 || members.length === 0) return []
    const ownerEmails = new Set(owners.map((u) => u?.secondaryText?.toLowerCase()).filter(Boolean))
    return members.filter((m) => ownerEmails.has(m?.secondaryText?.toLowerCase()))
  }, [context.column])

  const insufficientOwners = useMemo(() => {
    if (minimumOwners <= 1) return false
    const owners: any[] = context.column.get('owner') || []
    return owners.length < minimumOwners
  }, [context.column, minimumOwners])

  const isSaveDisabled = useMemo(() => {
    const requiredFields = fieldsToUse.filter((field) => field.required && !field.hidden)

    const missingRequiredFields = requiredFields.some((field) => {
      const value = getFieldValue(field.fieldName)

      if (value === null || value === undefined) {
        return true
      }

      if (Array.isArray(value)) {
        return value.length === 0
      }

      if (typeof value === 'string') {
        return value.trim().length === 0
      }

      if (typeof value === 'boolean') {
        return false
      }

      return false
    })

    if (context.props.debugMode || (typeof DEBUG !== 'undefined' && DEBUG)) {
      // eslint-disable-next-line no-console
      console.log('sitetype debug menu:', {
        selectedType: selectedType,
        requiredFields: requiredFields.map((f) => ({
          name: f.fieldName,
          required: f.required,
          hidden: f.hidden
        })),
        missingRequiredFields,
        siteExists,
        requestExists,
        isSaveDisabled: missingRequiredFields || siteExists || requestExists,
        currentTypeConfig,
        currentTemplate: currentTemplate
          ? {
              id: currentTemplate.id,
              title: currentTemplate.title,
              pnpTemplateUrl: currentTemplate.pnpTemplateUrl
            }
          : null
      })
    }

    return (
      missingRequiredFields ||
      siteExists ||
      requestExists ||
      duplicateOwnerMembers.length > 0 ||
      insufficientOwners ||
      tooLongDescriptionStopsSaving(
        getField('description'),
        context.state.properties.description,
        context.column.get('description')
      )
    )
  }, [
    fieldsToUse,
    context.column,
    context.state.properties.description,
    siteExists,
    requestExists,
    duplicateOwnerMembers,
    insufficientOwners,
    selectedType,
    context.props.debugMode,
    currentTemplate,
    currentTypeConfig
  ])

  const missingFieldsInfo = useMemo(() => {
    const requiredFields = fieldsToUse.filter((field) => field.required && !field.hidden)

    const missingFields = requiredFields
      .filter((field) => {
        const value = getFieldValue(field.fieldName)

        if (value === null || value === undefined) return true
        if (Array.isArray(value)) return value.length === 0
        if (typeof value === 'string') return value.trim().length === 0
        if (typeof value === 'boolean') return false
        return false
      })
      .map((field) => ({
        fieldName: field.fieldName,
        displayName: field.displayName,
        required: field.required
      }))

    return {
      hasErrors: missingFields.length > 0 || siteExists || requestExists,
      missingFields,
      siteExists,
      requestExists,
      totalRequired: requiredFields.length
    }
  }, [fieldsToUse, context.column, siteExists, requestExists, currentTemplate])

  const fluentProviderId = useId('fp-provision-drawer')

  return {
    levels,
    currentLevel,
    setCurrentLevel,
    toolbarBackIconMotion,
    levelMotions,
    motionStyles,
    context,
    onSave,
    isSaving,
    isSaveDisabled,
    missingFieldsInfo,
    siteExists,
    setSiteExists,
    requestExists,
    setRequestExists,
    duplicateOwnerMembers,
    insufficientOwners,
    minimumOwners,
    getSpaceNames,
    enableSensitivityLabels,
    enableSensitivityLabelsLibrary,
    enableRetentionLabels,
    enableExpirationDate,
    enableReadOnlyGroup,
    enableInternalChannel,
    enableExternalSharing,
    urlPrefix,
    aliasSuffix,
    isTeam,
    joinHub,
    usesDifferentHub,
    hubResolveFailed,
    getField,
    fieldsToUse,
    fluentProviderId
  }
}
