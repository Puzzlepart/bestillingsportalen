import * as React from 'react'
import {
  Button,
  Checkbox,
  Field,
  Input,
  MessageBar,
  MessageBarBody,
  Radio,
  RadioGroup
} from '@fluentui/react-components'
import { Checkmark16Regular } from '@fluentui/react-icons'
import * as strings from 'ProvisionWebPartsStrings'

import {
  buildAccessOperations,
  buildNewPartyOperations,
  defineNewParty,
  guestInvitationLink,
  type INewPartyContext,
  type IOperation,
  type LibraryCodeError,
  type PartyNameError,
  planAccessChanges,
  suggestLibraryCode,
  validateLibraryCode,
  validatePartyName,
  withoutLibraries
} from '../../services/parties'
import { format } from '../../utils/format'
import { AccessPreview } from './AccessPreview'
import { AccessTree, type AccessMap } from './AccessTree'
import { useExternalPartiesContext } from './context'
import { IconPicker } from './IconPicker'
import { OperationProgress } from './OperationProgress'
import { roleText } from './operationText'
import { DrawerShell } from './PartyDrawers'
import { useOperationRun } from './useOperationRun'
import styles from './ExternalParties.module.scss'

type Step = 1 | 2 | 3

const NAME_ERRORS: Record<PartyNameError | 'InUse', string> = {
  Required: strings.Parties.NameRequired,
  TooLong: strings.Parties.NameTooLong,
  InvalidCharacters: strings.Parties.NameInvalid,
  InUse: strings.Parties.NameInUse
}

const CODE_ERRORS: Record<LibraryCodeError | 'InUse', string> = {
  Required: strings.Parties.CodeRequired,
  Invalid: strings.Parties.CodeInvalid,
  InUse: strings.Parties.CodeInUse
}

/** No party id yet. Used to plan access for a group that does not exist. */
const NEW_PARTY_ID = -1

const Stepper: React.FC<{ step: Step }> = ({ step }) => {
  const steps = [strings.Parties.StepPart, strings.Parties.StepAccess, strings.Parties.StepStatus]
  return (
    <ol className={styles.stepper} aria-label={strings.Parties.StepsLabel}>
      {steps.map((label, i) => {
        const n = (i + 1) as Step
        const state = n < step ? 'done' : n === step ? 'current' : 'next'
        return (
          <li key={label} className={styles.stepperItem} data-state={state}>
            <span className={styles.stepperDot} aria-hidden='true'>
              {state === 'done' ? <Checkmark16Regular /> : n}
            </span>
            <span aria-current={state === 'current' ? 'step' : undefined}>{label}</span>
          </li>
        )
      })}
    </ol>
  )
}

const SummaryRow: React.FC<{ label: string }> = ({ label, children }) => (
  <>
    <dt>{label}</dt>
    <dd>{children}</dd>
  </>
)

/**
 * «Ny part» in three steps: the party (name, type, own library), access to
 * libraries and folders, and status while it is created. Nothing is created
 * before the owner confirms in step 2. Every step can run again, so a new
 * attempt with the same name and code continues where the last one stopped.
 */
export const NewPartWizard: React.FC = () => {
  const { data, config, refresh, services, markNeedsRefresh } = useExternalPartiesContext()
  const { site, snapshot, externalProjectManager: epl } = data
  const types = config.partTypes
  const [step, setStep] = React.useState<Step>(1)
  const [name, setName] = React.useState('')
  const [typeKey, setTypeKey] = React.useState(types[0]?.key)
  // undefined follows the type's ownLibraryDefault until the owner ticks or unticks it.
  const [ownLibraryChoice, setOwnLibrary] = React.useState<boolean>()
  const [code, setCode] = React.useState<string>()
  // undefined follows the icon the type suggests. An empty string is «no icon».
  const [icon, setIcon] = React.useState<string>()
  const [showErrors, setShowErrors] = React.useState(false)
  const [desired, setDesired] = React.useState<AccessMap>({})
  const { run, start } = useOperationRun()
  const operations = React.useRef<IOperation[]>()
  const newPartyContext = React.useRef<INewPartyContext>()

  const type = types.find((t) => t.key === typeKey) || types[0]
  const effectiveCode = code ?? suggestLibraryCode(name)
  // Without icons, new parties get none: not the one the type suggests either.
  const effectiveIcon = config.allowIcons ? (icon ?? type?.icon ?? '') : ''
  const define = React.useCallback(
    (withLibrary: boolean) =>
      defineNewParty(
        { name, type, ownLibrary: withLibrary, code: effectiveCode, icon: effectiveIcon },
        site.title,
        site.serverRelativeUrl,
        config.groupPrefix
      ),
    [name, type, effectiveCode, effectiveIcon, site, config.groupPrefix]
  )
  // The definition with a library gives the group title and the library URL the
  // party would have, whether or not the box is ticked.
  const withLibrary = React.useMemo(() => define(true), [define])

  // A party with the same group and type is one a run did not finish, or one that
  // is complete. «Opprett part» then continues: every step checks what is in place.
  const existingParty = data.parties.find(
    (p) => p.title.toLowerCase() === withLibrary.groupTitle.toLowerCase()
  )
  const resume =
    !!existingParty &&
    !existingParty.isExternalProjectManager &&
    existingParty.type.toLowerCase() === (type?.label || '').toLowerCase()
  // When continuing a party that has its own library, the box starts ticked even
  // if the type does not tick it, so the library step is not skipped.
  const resumeHasLibrary =
    resume &&
    (!!data.rows.find((r) => r.party.id === existingParty.id)?.ownLibrary ||
      snapshot.targets.some(
        (t) => t.key.toLowerCase() === withLibrary.library?.serverRelativeUrl.toLowerCase()
      ))
  const ownLibrary = ownLibraryChoice ?? (resumeHasLibrary || type?.ownLibraryDefault !== false)
  const definition = React.useMemo(
    () => (ownLibrary ? withLibrary : define(false)),
    [ownLibrary, withLibrary, define]
  )
  const nameKey = validatePartyName(name)
  const nameError = nameKey ?? (existingParty && !resume ? 'InUse' : undefined)
  const libraryUrl = definition.library?.serverRelativeUrl.toLowerCase()
  const codeKey = ownLibrary ? validateLibraryCode(effectiveCode) : undefined
  // When continuing, the library can be the one the stopped run created. The
  // first step stops the run if it is not a party's library.
  const codeError =
    codeKey ??
    (ownLibrary && !resume && snapshot.targets.some((t) => t.key.toLowerCase() === libraryUrl)
      ? 'InUse'
      : undefined)
  const valid = !nameError && !codeError

  // The party's own library is the fixed first row in step 2. Kept out of the
  // tree, so a library a stopped run created is not offered a second time.
  // The type's readLibraries get Read in their own step, and are kept out of
  // the tree too, so that access is not taken away by mistake.
  const treeSnapshot = React.useMemo(() => {
    const visible = withoutLibraries(snapshot, type?.readLibraries)
    return libraryUrl
      ? {
          ...visible,
          targets: visible.targets.filter(
            (t) => t.key.toLowerCase() !== libraryUrl && t.parentKey?.toLowerCase() !== libraryUrl
          )
        }
      : visible
  }, [snapshot, libraryUrl, type])

  const plan = React.useMemo(
    () =>
      planAccessChanges({
        snapshot: treeSnapshot,
        partyId: NEW_PARTY_ID,
        externalProjectManagerId: epl?.id,
        desired
      }),
    [treeSnapshot, epl, desired]
  )

  const next = (): void => {
    setShowErrors(true)
    if (valid) setStep(2)
  }

  /** Reads the access again after a run. After a failure it is read when the panel closes. */
  const runAndRefresh = async (): Promise<void> => {
    if (await start(operations.current, services.logger)) await refresh()
    else markNeedsRefresh()
  }
  const create = async (): Promise<void> => {
    const eplRef = epl ? { id: epl.id, title: epl.title, name: epl.name } : undefined
    const context: INewPartyContext = {}
    newPartyContext.current = context
    const party = {
      get id(): number {
        return context.groupId
      },
      title: definition.groupTitle
    }
    operations.current = [
      ...buildNewPartyOperations(
        services.writer,
        definition,
        {
          externalProjectManager: eplRef,
          navigationHeading: config.navigationHeading,
          hasOwnerGroup: !!site.ownerGroupId,
          readLibraries: type?.readLibraries
        },
        context
      ),
      ...buildAccessOperations(services.writer, plan, party, eplRef)
    ]
    setStep(3)
    await runAndRefresh()
  }
  const retry = async (): Promise<void> => {
    if (operations.current) await runAndRefresh()
  }

  // Opens Inviter gjester with the new party's group chosen.
  const guestUrl =
    data.guestInvitationUrl &&
    guestInvitationLink(data.guestInvitationUrl, newPartyContext.current?.groupId)
  const ownLibraryAccess = definition.library
    ? format(
        strings.Parties.SummaryOwnLibraryAccess,
        definition.name,
        roleText(definition.library.role)
      )
    : undefined

  let body: React.ReactNode
  let footer: React.ReactNode
  if (step === 1) {
    body = (
      <>
        <Field
          label={strings.Parties.NameLabel}
          hint={strings.Parties.NameHint}
          required
          validationMessage={showErrors && nameError ? NAME_ERRORS[nameError] : undefined}>
          <Input value={name} maxLength={60} onChange={(_, d) => setName(d.value)} />
        </Field>
        {resume && !nameKey && (
          <MessageBar intent='info'>
            <MessageBarBody>{strings.Parties.ResumeHint}</MessageBarBody>
          </MessageBar>
        )}
        <Field label={strings.Parties.TypeLabel}>
          <RadioGroup
            layout='horizontal'
            value={type?.key}
            onChange={(_, d) => setTypeKey(d.value)}>
            {types.map((t) => (
              <Radio key={t.key} value={t.key} label={t.label} />
            ))}
          </RadioGroup>
        </Field>
        {config.allowIcons && (
          <Field label={strings.Parties.IconLabel} hint={strings.Parties.IconHint}>
            <IconPicker value={effectiveIcon} extra={[type?.icon]} onChange={setIcon} />
          </Field>
        )}
        <Field hint={strings.Parties.OwnLibraryHint}>
          <Checkbox
            checked={ownLibrary}
            label={strings.Parties.OwnLibraryLabel}
            onChange={(_, d) => setOwnLibrary(!!d.checked)}
          />
        </Field>
        {ownLibrary && (
          <Field
            label={strings.Parties.CodeLabel}
            hint={strings.Parties.CodeHint}
            required
            validationMessage={showErrors && codeError ? CODE_ERRORS[codeError] : undefined}>
            <Input value={effectiveCode} maxLength={20} onChange={(_, d) => setCode(d.value)} />
          </Field>
        )}

        <section className={styles.summaryBox} aria-label={strings.Parties.SummaryTitle}>
          <h3 className={styles.sectionTitle}>{strings.Parties.SummaryTitle}</h3>
          <dl className={styles.summaryList}>
            <SummaryRow label={strings.Parties.SummaryGroup}>{definition.groupTitle}</SummaryRow>
            {type?.readLibraries?.length > 0 && (
              <SummaryRow label={strings.Parties.SummaryReadAccess}>
                {format(strings.Parties.SummaryReadAccessText, type.readLibraries.join(', '))}
              </SummaryRow>
            )}
            {definition.library && (
              <>
                <SummaryRow label={strings.Parties.SummaryLibrary}>
                  {definition.library.title}
                  <span className={styles.secondary}>{definition.library.serverRelativeUrl}</span>
                </SummaryRow>
                {definition.library.folders.length > 0 && (
                  <SummaryRow label={strings.Parties.SummaryFolders}>
                    {definition.library.folders.join(', ')}
                  </SummaryRow>
                )}
                <SummaryRow label={strings.Parties.SummaryAccess}>{ownLibraryAccess}</SummaryRow>
                {config.navigationHeading && (
                  <SummaryRow label={strings.Parties.SummaryMenu}>
                    {format(strings.Parties.SummaryMenuText, config.navigationHeading)}
                    {definition.icon && (
                      <span className={styles.secondary}>{definition.library.navigationTitle}</span>
                    )}
                  </SummaryRow>
                )}
              </>
            )}
          </dl>
          <p className={styles.hint}>{strings.Parties.NothingCreatedYet}</p>
        </section>
      </>
    )
    footer = (
      <Button appearance='primary' onClick={next}>
        {strings.Parties.NextGrant}
      </Button>
    )
  } else if (step === 2) {
    body = (
      <>
        <div>
          <h3 className={styles.sectionTitle}>
            {format(strings.Parties.AccessStepTitle, definition.name)}
          </h3>
          <p className={styles.hint}>{strings.Parties.AccessStepHint}</p>
        </div>
        <AccessTree
          allowSiteAccess={config.allowSiteAccess}
          roles={config.roles}
          snapshot={treeSnapshot}
          current={{}}
          value={desired}
          onChange={setDesired}
          leading={
            definition.library && (
              <div className={styles.treeRow}>
                <Checkbox
                  checked
                  disabled
                  label={format(strings.Parties.OwnLibraryRow, definition.library.title)}
                />
                <span className={styles.treeToday}>{roleText(definition.library.role)}</span>
              </div>
            )
          }
        />
        <AccessPreview
          title={strings.Parties.PreviewTitle}
          changes={plan.changes}
          empty={strings.Parties.SummaryNoAccess}
        />
        {plan.rejected.length > 0 && (
          <MessageBar intent='warning'>
            <MessageBarBody>
              {format(strings.Parties.Rejected, plan.rejected.join(', '))}
            </MessageBarBody>
          </MessageBar>
        )}
      </>
    )
    footer = (
      <>
        <Button
          appearance='primary'
          onClick={() => {
            void create()
          }}>
          {strings.Parties.CreateParty}
        </Button>
        <Button onClick={() => setStep(1)}>{strings.Parties.Back}</Button>
      </>
    )
  } else {
    body = (
      <>
        {run?.status === 'ok' && (
          <MessageBar intent='success'>
            <MessageBarBody>
              {format(strings.Parties.CreatedMessage, definition.name)}
            </MessageBarBody>
          </MessageBar>
        )}
        {run?.status === 'failed' && (
          <MessageBar intent='error'>
            <MessageBarBody>{strings.Parties.FailedMessage}</MessageBarBody>
          </MessageBar>
        )}
        {run && <OperationProgress states={run.states} label={strings.Parties.StepStatus} />}
        {run?.status !== 'ok' && <p className={styles.hint}>{strings.Parties.ProgressHint}</p>}
      </>
    )
    if (run?.status === 'failed') {
      footer = (
        <Button
          appearance='primary'
          onClick={() => {
            void retry()
          }}>
          {strings.Parties.TryAgain}
        </Button>
      )
    } else if (run?.status === 'ok' && guestUrl) {
      footer = (
        // Full page load: SharePoint's page router would otherwise swap the page
        // in place, and Inviter gjester can then miss ?inviteGroup.
        <Button appearance='primary' as='a' href={guestUrl} data-interception='off'>
          {strings.Parties.InviteGuestsLink}
        </Button>
      )
    }
  }

  return (
    <DrawerShell
      title={
        step === 3
          ? format(strings.Parties.CreatingTitle, definition.name)
          : strings.Parties.NewPartTitle
      }
      footer={footer}
      focusKey={`${step}-${run?.status || ''}`}
      closeLabel={
        step === 3 && run?.status === 'ok'
          ? strings.Parties.Done
          : step === 3
            ? strings.Parties.Close
            : strings.Parties.Cancel
      }>
      <Stepper step={step} />
      {body}
    </DrawerShell>
  )
}
