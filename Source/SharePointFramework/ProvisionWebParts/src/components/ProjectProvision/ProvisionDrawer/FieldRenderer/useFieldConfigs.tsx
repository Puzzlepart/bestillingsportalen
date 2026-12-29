import React, { useContext, useRef } from 'react'
import { Input, Switch, Dropdown, Option, Tag, Tooltip } from '@fluentui/react-components'
import { DatePicker } from '@fluentui/react-datepicker-compat'
import { isDescriptionTooLong, MAX_DESCRIPTION_LENGTH } from '../../../../utils/descriptionLength'
import { format } from '../../../../utils/format'
import strings from 'ProvisionWebPartsStrings'
import { FieldContainer } from '../../../FieldContainer'
import { ProjectProvisionContext } from '../../context'
import { SiteType } from '../SiteType'
import { IFieldConfig } from './types'
import { ISpaceNames } from '../../resolveSpaceNames'
import { isExternalSharingFieldHidden, isGuestFieldHidden } from '../../externalSharing'
import {
  getRegionalTitle,
  IRegionalOption,
  resolveRegionalSettings
} from '../../../../utils/regionalSettings'
import drawerStyles from '../ProvisionDrawer.module.scss'

interface LocalInputHandle {
  value: string
  onChange: (value: string) => void
}

export interface UseFieldConfigsParams {
  siteExists: boolean
  setSiteExists: (exists: boolean) => void
  requestExists: boolean
  setRequestExists: (exists: boolean) => void
  duplicateOwnerMembers: any[]
  insufficientOwners: boolean
  minimumOwners: number
  /** Names for a title with the naming convention that applies (see `resolveSpaceNames`) */
  getSpaceNames: (title: string) => ISpaceNames
  urlPrefix: string
  aliasSuffix: string
  isTeam: boolean
  joinHub: boolean
  usesDifferentHub: boolean
  hubResolveFailed: boolean
  enableSensitivityLabels: any
  enableSensitivityLabelsLibrary: any
  enableRetentionLabels: any
  enableExpirationDate: any
  enableReadOnlyGroup: any
  enableInternalChannel: any
  enableExternalSharing: any
  getField: (fieldName: string) => any
  localInputs: {
    name: LocalInputHandle
    description: LocalInputHandle
    justification: LocalInputHandle
    additionalInfo: LocalInputHandle
  }
}

export function useFieldConfigs(params: UseFieldConfigsParams): Record<string, IFieldConfig> {
  const context = useContext(ProjectProvisionContext)
  const {
    name: nameInput,
    description: descriptionInput,
    justification: justificationInput,
    additionalInfo: additionalInfoInput
  } = params.localInputs

  // The availability check is debounced, and responses can complete out of
  // order — the sequence counter makes sure only the latest check updates state.
  const availabilityCheckTimeout = useRef<ReturnType<typeof setTimeout>>()
  const availabilityCheckSequence = useRef(0)

  // What the request will contain for the current title. The name field shows
  // the prefix and suffix only when they end up in the display name.
  const spaceNames = params.getSpaceNames(context.column.get('name') ?? '')
  const namePrefix = spaceNames.inDisplayName ? spaceNames.prefix : ''
  const nameSuffix = spaceNames.inDisplayName ? spaceNames.suffix : ''

  const configs: Record<string, IFieldConfig> = {}

  configs.type = {
    onRender: (field) => (
      <FieldContainer
        iconName={field.iconName}
        label={field.displayName}
        required={field.required}
        hidden={field.hidden}>
        {context.props.siteTypeRenderMode !== 'dropdown' ? (
          <div style={{ display: 'flex', flexDirection: 'row', gap: '12px', flexWrap: 'wrap' }}>
            {context.state.types?.map((type: any) => (
              <SiteType
                key={type.title}
                title={type.title}
                description={type.description}
                image={type.image?.Url}
              />
            ))}
          </div>
        ) : (
          <Dropdown
            value={context.column.get('type')}
            selectedOptions={[context.column.get('type')]}
            onOptionSelect={(_, data) => context.setColumn('type', data.optionValue)}>
            {context.state.types?.map((type: any) => (
              <Option key={type.title} text={type.title} title={type.description}>
                <Tag
                  className={drawerStyles.siteTag}
                  media={
                    type.image?.Url && (
                      <img
                        className={drawerStyles.siteImage}
                        src={type.image.Url}
                        alt={type.title}
                      />
                    )
                  }
                  appearance='outline'
                  size='medium'>
                  <div className={drawerStyles.siteDropdown}>
                    <span>{type.title}</span>
                    <div className={drawerStyles.description}>{type.description}</div>
                  </div>
                </Tag>
              </Option>
            ))}
          </Dropdown>
        )}
      </FieldContainer>
    )
  }

  configs.name = {
    onRender: (field) => (
      <FieldContainer
        iconName={field.iconName}
        label={field.displayName}
        required={field.required}
        hidden={field.hidden}
        validationState={
          nameInput.value.length
            ? params.siteExists || params.requestExists
              ? 'error'
              : 'success'
            : 'none'
        }
        validationMessage={
          nameInput.value.length
            ? params.siteExists
              ? strings.Provision.SiteNameValidationErrorMessage
              : params.requestExists
                ? strings.Provision.SiteNameRequestExistsErrorMessage
                : strings.Provision.SiteNameValidationSuccessMessage
            : field.description
        }>
        <Input
          value={nameInput.value}
          onChange={(_, data) => {
            const limitedValue = data.value.substring(0, 255)
            nameInput.onChange(limitedValue)
            clearTimeout(availabilityCheckTimeout.current)
            const sequence = ++availabilityCheckSequence.current
            if (!limitedValue) {
              params.setSiteExists(false)
              params.setRequestExists(false)
              return
            }
            availabilityCheckTimeout.current = setTimeout(async () => {
              const alias = params.getSpaceNames(limitedValue).alias
              const [existingSite, pendingRequest] = await Promise.all([
                context.props.provisionService.siteExists(`${params.urlPrefix}${alias}`),
                context.props.provisionService.provisionRequestExists(
                  alias,
                  context.props.provisionUrl
                )
              ])
              if (sequence === availabilityCheckSequence.current) {
                params.setSiteExists(existingSite)
                params.setRequestExists(pendingRequest)
              }
            }, 500)
          }}
          contentBefore={
            namePrefix && (
              <Tooltip
                withArrow
                content={strings.Provision.SiteNamePrefixTooltipText}
                relationship='label'>
                <Tag size='small'>{namePrefix}</Tag>
              </Tooltip>
            )
          }
          contentAfter={
            <>
              {nameSuffix && (
                <Tooltip
                  withArrow
                  content={strings.Provision.SiteNameSuffixTooltipText}
                  relationship='label'>
                  <Tag size='small'>{nameSuffix}</Tag>
                </Tooltip>
              )}
              {nameInput.value.length >= 200 && (
                <span
                  style={{
                    fontSize: '12px',
                    color:
                      nameInput.value.length > 255
                        ? 'var(--colorPaletteRedForeground1)'
                        : 'var(--colorNeutralForeground3)',
                    marginLeft: nameSuffix ? '8px' : '0'
                  }}>
                  {nameInput.value.length}/255
                </span>
              )}
            </>
          }
          placeholder={field.placeholder}
        />
      </FieldContainer>
    )
  }

  const descriptionTooLong = isDescriptionTooLong(descriptionInput.value)
  configs.description = {
    validationState: descriptionTooLong ? 'error' : 'none',
    validationMessage: descriptionTooLong
      ? format(
          strings.Provision.DescriptionTooLongMessage,
          MAX_DESCRIPTION_LENGTH,
          descriptionInput.value.length
        )
      : undefined,
    inputProps: {
      value: descriptionInput.value,
      onChange: (_: any, data: any) => descriptionInput.onChange(data.value)
    }
  }

  configs.justification = {
    inputProps: {
      value: justificationInput.value,
      onChange: (_: any, data: any) => justificationInput.onChange(data.value)
    }
  }

  configs.additionalInfo = {
    inputProps: {
      value: additionalInfoInput.value,
      onChange: (_: any, data: any) => additionalInfoInput.onChange(data.value)
    }
  }

  configs.member = {
    validationState: params.duplicateOwnerMembers.length > 0 ? 'error' : 'none',
    validationMessage:
      params.duplicateOwnerMembers.length > 0
        ? strings.Provision.DuplicateOwnerMemberMessage
        : undefined
  }

  configs.owner = {
    validationState: params.insufficientOwners ? 'error' : 'none',
    validationMessage: params.insufficientOwners
      ? format(strings.Provision.MinimumOwnersMessage, params.minimumOwners)
      : undefined
  }

  configs.alias = {
    onRender: (field) => (
      <FieldContainer iconName={field.iconName} label={field.displayName} hidden={field.hidden}>
        <Tooltip
          withArrow
          content={`${spaceNames.alias}${params.aliasSuffix}`}
          relationship='label'>
          <Input
            disabled
            value={spaceNames.alias}
            contentAfter={<Tag size='small'>{params.aliasSuffix}</Tag>}
          />
        </Tooltip>
      </FieldContainer>
    )
  }

  configs.url = {
    onRender: (field) => (
      <FieldContainer iconName={field.iconName} label={field.displayName} hidden={field.hidden}>
        <Tooltip withArrow content={`${params.urlPrefix}${spaceNames.alias}`} relationship='label'>
          <Input
            disabled
            value={spaceNames.alias}
            contentBefore={<Tag size='small'>{params.urlPrefix}</Tag>}
          />
        </Tooltip>
      </FieldContainer>
    )
  }

  configs.teamify = {
    disabled: params.isTeam,
    inputProps: { checked: context.column.get('teamify') || params.isTeam }
  }

  configs.teamTemplate = {
    hidden:
      !context.props.showTeamTemplateField ||
      !context.column.get('teamify') ||
      params.getField('teamTemplate')?.hidden,
    options: context.state.teamTemplates?.map((t: any) => ({ key: t.title, text: t.title })) ?? []
  }

  configs.isConfidential = {
    onRender: (field) => (
      <FieldContainer
        iconName={field.iconName}
        label={field.displayName}
        description={field.description}
        required={field.required}
        hidden={field.hidden}>
        <Switch
          checked={!!context.column.get('isConfidential')}
          onChange={(_, data) => {
            context.setColumn('isConfidential', data.checked)
            if (data.checked) {
              context.setColumn('privacy', strings.Provision.PrivacyFieldOptionPrivate)
            }
          }}
        />
      </FieldContainer>
    )
  }

  configs.privacy = {
    disabled: !!context.column.get('isConfidential'),
    options: [
      {
        key: strings.Provision.PrivacyFieldOptionPrivate,
        text: strings.Provision.PrivacyFieldOptionPrivate
      },
      {
        key: strings.Provision.PrivacyFieldOptionPublic,
        text: strings.Provision.PrivacyFieldOptionPublic
      }
    ]
  }

  const typeAllowsExternalSharing = !!params.enableExternalSharing
  const externalSharingHidden = isExternalSharingFieldHidden(
    params.getField,
    typeAllowsExternalSharing
  )

  configs.externalSharing = {
    hidden: externalSharingHidden,
    onRender: (field) => (
      <FieldContainer
        iconName={field.iconName}
        label={field.displayName}
        description={field.description}
        required={field.required}
        hidden={externalSharingHidden}>
        <Switch
          checked={!!context.column.get('externalSharing')}
          onChange={(_, data) => {
            context.setColumn('externalSharing', data.checked)
            if (!data.checked) context.setColumn('guest', [])
          }}
        />
      </FieldContainer>
    )
  }

  configs.guest = {
    hidden: isGuestFieldHidden(params.getField, {
      typeAllowsExternalSharing,
      externalSharing: !!context.column.get('externalSharing')
    })
  }

  // The field is already hidden in getField when there are no classes to offer -
  // see useProvisionDrawer
  configs.classification = {
    hidden: params.getField('classification')?.hidden,
    options: (context.state.classifications ?? []).map((classification: string) => ({
      key: classification,
      text: classification
    }))
  }

  configs.sensitivityLabel = {
    hidden: params.getField('sensitivityLabel')?.hidden || !params.enableSensitivityLabels,
    options:
      context.state.sensitivityLabels?.map((l: any) => ({ key: l.title, text: l.title })) ?? []
  }

  configs.sensitivityLabelLibrary = {
    hidden:
      params.getField('sensitivityLabelLibrary')?.hidden || !params.enableSensitivityLabelsLibrary,
    options:
      context.state.sensitivityLabelsLibrary?.map((l: any) => ({ key: l.title, text: l.title })) ??
      []
  }

  configs.retentionLabel = {
    hidden: params.getField('retentionLabel')?.hidden || !params.enableRetentionLabels,
    options: context.state.retentionLabels?.map((l: any) => ({ key: l.title, text: l.title })) ?? []
  }

  configs.expirationDate = {
    hidden: params.getField('expirationDate')?.hidden || !params.enableExpirationDate,
    onRender: (field) => (
      <FieldContainer
        iconName={field.iconName}
        label={field.displayName}
        description={field.description}
        required={field.required}
        hidden={params.getField('expirationDate')?.hidden || !params.enableExpirationDate}>
        {context.props.expirationDateMode === 'date' ? (
          <DatePicker
            value={context.column.get('expirationDate')}
            onSelectDate={(date) => context.setColumn('expirationDate', date)}
            formatDate={(date) => date.toLocaleDateString()}
            placeholder={strings.Placeholder.DatePicker}
            firstDayOfWeek={1}
            showWeekNumbers
            allowTextInput
            showMonthPickerAsOverlay={false}
          />
        ) : (
          <Dropdown
            defaultValue={
              context.props.defaultExpirationDate === '0'
                ? strings.Provision.ExpirationDateNoneOption
                : format(
                    strings.Provision.ExpirationDateMonthOption,
                    context.props.defaultExpirationDate
                  )
            }
            defaultSelectedOptions={[context.props.defaultExpirationDate || '0']}
            onOptionSelect={(_, data) => context.setColumn('expirationDate', data.optionValue)}>
            {context.props.defaultExpirationDate === '0' && (
              <Option value='0' text={strings.Provision.ExpirationDateNoneOption}>
                {strings.Provision.ExpirationDateNoneOption}
              </Option>
            )}
            {[1, 3, 6, 12, 24].map((month) => (
              <Option
                key={month.toString()}
                value={month.toString()}
                text={format(strings.Provision.ExpirationDateMonthOption, month)}>
                {format(strings.Provision.ExpirationDateMonthOption, month)}
              </Option>
            ))}
          </Dropdown>
        )}
      </FieldContainer>
    )
  }

  configs.readOnlyGroup = {
    hidden: params.getField('readOnlyGroup')?.hidden || !params.enableReadOnlyGroup
  }

  configs.internalChannel = {
    hidden:
      params.getField('internalChannel')?.hidden ||
      !params.enableInternalChannel ||
      (context.props.readOnlyGroupLogic && !context.column.get('readOnlyGroup'))
  }

  // The fields show what the order is sent with: the same call builds the
  // request in useProvisionDrawer. They are locked unless the web part lets the
  // user choose (`allowRegionalChoice`), and stay locked when the list to
  // choose from could not be read. Controlled `value`, not `defaultValue`: the
  // settings and lists load asynchronously.
  const allowRegionalChoice = !!context.props.allowRegionalChoice
  const { lcid, timeZoneId } = resolveRegionalSettings(
    context.state.settings,
    { language: context.column.get('language'), timeZone: context.column.get('timeZone') },
    allowRegionalChoice
  )
  const locales = context.state.locales ?? []
  const timeZones = context.state.timeZones ?? []
  const toOptions = (options: IRegionalOption[]) =>
    allowRegionalChoice ? options.map((o) => ({ key: String(o.id), text: o.title })) : []

  configs.language = {
    disabled: !allowRegionalChoice || locales.length === 0,
    description:
      allowRegionalChoice && !params.getField('language')?.description
        ? strings.Provision.LanguageFieldChoiceDescription
        : undefined,
    options: toOptions(locales),
    inputProps: {
      value: getRegionalTitle(locales, lcid) ?? format(strings.Provision.LanguageIdText, lcid),
      selectedOptions: [String(lcid)]
    }
  }

  configs.timeZone = {
    disabled: !allowRegionalChoice || timeZones.length === 0,
    options: toOptions(timeZones),
    inputProps: {
      value:
        getRegionalTitle(timeZones, timeZoneId) ??
        format(strings.Provision.TimeZoneIdText, timeZoneId),
      selectedOptions: [String(timeZoneId)]
    }
  }

  // No `inputProps.defaultValue` here on purpose: the hub is resolved
  // asynchronously and can change while the drawer is open (when the user picks
  // another site type), so the dropdown has to stay controlled by the column map.
  configs.hubSiteTitle = {
    hidden: params.getField('hubSiteTitle')?.hidden || !params.joinHub,
    disabled: true,
    description: params.usesDifferentHub
      ? format(strings.Provision.DefaultHubInfoMessage, context.column.get('hubSiteTitle'))
      : undefined,
    validationState: params.hubResolveFailed ? 'warning' : 'none',
    validationMessage: params.hubResolveFailed
      ? format(strings.Provision.DefaultHubResolveErrorMessage, context.column.get('hubSiteTitle'))
      : undefined
  }

  return configs
}
