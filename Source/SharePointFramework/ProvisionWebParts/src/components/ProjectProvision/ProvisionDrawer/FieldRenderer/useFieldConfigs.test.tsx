// The localized strings are a webpack module that Jest cannot resolve. Here
// every string is its own name. The mock comes before the imports, since Heft
// does not move it there.
jest.mock(
  'ProvisionWebPartsStrings',
  () => {
    const names = new Proxy({}, { get: (_, name) => String(name) })
    return { Provision: names, Placeholder: names }
  },
  { virtual: true }
)

import React from 'react'
import ReactDOM from 'react-dom'
import { IProjectProvisionContext, ProjectProvisionContext } from '../../context'
import { ISpaceNames } from '../../resolveSpaceNames'
import { IFieldConfig } from './types'
import { useFieldConfigs, UseFieldConfigsParams } from './useFieldConfigs'

/** Fields whose visibility also depends on a setting or on another field. */
const CONDITIONAL_FIELDS = [
  'teamTemplate',
  'externalSharing',
  'guest',
  'classification',
  'sensitivityLabel',
  'sensitivityLabelLibrary',
  'retentionLabel',
  'expirationDate',
  'readOnlyGroup',
  'internalChannel',
  'hubSiteTitle'
]

const input = { value: '', onChange: () => undefined }

/**
 * Parameters where every condition is met: a field with conditional
 * visibility shows unless it is hidden under Konfigurer felter.
 *
 * @param hiddenFields Fields hidden under Konfigurer felter
 */
const createParams = (hiddenFields: string[] = []): UseFieldConfigsParams => ({
  siteExists: false,
  setSiteExists: () => undefined,
  requestExists: false,
  setRequestExists: () => undefined,
  duplicateOwnerMembers: [],
  insufficientOwners: false,
  minimumOwners: 1,
  getSpaceNames: () =>
    ({ prefix: '', suffix: '', alias: '', inDisplayName: false }) as unknown as ISpaceNames,
  urlPrefix: 'https://contoso.sharepoint.com/sites/',
  aliasSuffix: '@contoso.com',
  isTeam: false,
  joinHub: true,
  usesDifferentHub: false,
  hubResolveFailed: false,
  enableSensitivityLabels: true,
  enableSensitivityLabelsLibrary: true,
  enableRetentionLabels: true,
  enableExpirationDate: true,
  enableReadOnlyGroup: true,
  enableInternalChannel: true,
  enableExternalSharing: true,
  getField: (fieldName: string) => ({ fieldName, hidden: hiddenFields.includes(fieldName) }),
  localInputs: { name: input, description: input, justification: input, additionalInfo: input }
})

/**
 * The form as the requester has filled it in: the space becomes a team, and
 * external sharing is on unless `externalSharing` says otherwise.
 */
const createContext = ({ externalSharing = true } = {}): IProjectProvisionContext =>
  ({
    props: { showTeamTemplateField: true },
    state: {},
    column: new Map<string, any>([
      ['name', ''],
      ['teamify', true],
      ['externalSharing', externalSharing],
      ['guest', []]
    ]),
    setColumn: () => undefined,
    setState: () => undefined,
    reset: () => undefined
  }) as unknown as IProjectProvisionContext

/** Runs the hook in a rendered component and returns the field configs. */
const renderConfigs = (
  params: UseFieldConfigsParams,
  context: IProjectProvisionContext = createContext()
): Record<string, IFieldConfig> => {
  let configs: Record<string, IFieldConfig> = {}
  const Probe = () => {
    configs = useFieldConfigs(params)
    return null
  }
  const container = document.createElement('div')
  ReactDOM.render(
    <ProjectProvisionContext.Provider value={context}>
      <Probe />
    </ProjectProvisionContext.Provider>,
    container
  )
  ReactDOM.unmountComponentAtNode(container)
  return configs
}

/**
 * Fields whose config sets `hidden`. `FieldRenderer` uses `config.hidden` in
 * place of the field's own `hidden` from Konfigurer felter, so the config has
 * to take that into account.
 */
const getConditionalFields = (configs: Record<string, IFieldConfig>) =>
  Object.keys(configs).filter((fieldName) => 'hidden' in configs[fieldName])

describe('useFieldConfigs', () => {
  it('finds the fields with conditional visibility', () => {
    expect(getConditionalFields(renderConfigs(createParams()))).toEqual(
      expect.arrayContaining(CONDITIONAL_FIELDS)
    )
  })

  it('shows the fields with conditional visibility when their conditions are met', () => {
    const configs = renderConfigs(createParams())
    const hiddenAnyway = getConditionalFields(configs).filter((name) => configs[name].hidden)
    expect(hiddenAnyway).toEqual([])
  })

  it('hides each field that is hidden under Konfigurer felter, also when its conditions are met', () => {
    const fields = getConditionalFields(renderConfigs(createParams()))
    const shownAnyway = fields.filter((name) => !renderConfigs(createParams([name]))[name].hidden)
    expect(shownAnyway).toEqual([])
  })

  describe('description', () => {
    const renderDescription = (value: string) => {
      const params = createParams()
      params.localInputs.description = { ...input, value }
      return renderConfigs(params).description
    }

    it('has no error at 1024 characters', () => {
      expect(renderDescription('a'.repeat(1024)).validationState).toBe('none')
    })

    it('has an error over 1024 characters', () => {
      const config = renderDescription('a'.repeat(1025))
      expect(config.validationState).toBe('error')
      expect(config.validationMessage).toBe('DescriptionTooLongMessage')
    })
  })

  describe('guest', () => {
    it('stays hidden when it is hidden under Konfigurer felter and external sharing is on', () => {
      expect(renderConfigs(createParams(['guest'])).guest.hidden).toBe(true)
    })

    it('shows when external sharing is on', () => {
      expect(renderConfigs(createParams()).guest.hidden).toBe(false)
    })

    it('is hidden until the requester turns on external sharing', () => {
      const context = createContext({ externalSharing: false })
      expect(renderConfigs(createParams(), context).guest.hidden).toBe(true)
    })

    it('is hidden when the field for external sharing is hidden', () => {
      expect(renderConfigs(createParams(['externalSharing'])).guest.hidden).toBe(true)
    })

    it('is hidden for a type with External Sharing = No, also when external sharing is on', () => {
      const params = { ...createParams(), enableExternalSharing: false }
      const configs = renderConfigs(params)
      expect(configs.externalSharing.hidden).toBe(true)
      expect(configs.guest.hidden).toBe(true)
    })
  })
})
