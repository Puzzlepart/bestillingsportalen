import * as React from 'react'
import {
  Button,
  Checkbox,
  Dialog,
  DialogActions,
  DialogBody,
  DialogContent,
  DialogSurface,
  DialogTitle,
  Field,
  MessageBar,
  MessageBarBody,
  Radio,
  RadioGroup,
  Spinner
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './GuestAccess.module.scss'
import {
  getDefaultChoice,
  getRemoveChoices,
  isGroupChoice,
  type IRemoveChoice
} from './removeChoices'
import { useInviteGuestsContext } from '../context'
import type { IOtherSite } from './useGuestAccess'
import { format } from '../../../utils/format'
import { getGuestAddress, type IGuestRemovalSettings, type IGuestRow } from '../../../services'

interface IRemoveGuestDialogProps {
  row: IGuestRow
  settings: IGuestRemovalSettings
  /** Set for a retry: the same removal as last time, with nothing to choose. */
  retry?: IRemoveChoice
  getOtherSites: (row: IGuestRow) => Promise<IOtherSite[]>
  onRemove: (row: IGuestRow, choice: IRemoveChoice) => Promise<void>
  onClose: () => void
}

const groupName = (choice: IRemoveChoice, spGroupLabel: string): string =>
  choice.scope === 'M365Group'
    ? strings.GuestAccess.M365GroupInText
    : format(strings.GuestAccess.QuotedTemplate, spGroupLabel)

const joinNames = (names: string[]): string =>
  names.length < 2
    ? names.join('')
    : `${names.slice(0, -1).join(', ')} ${strings.GuestAccess.And} ${names[names.length - 1]}`

const choiceLabel = (
  choice: IRemoveChoice,
  spGroupLabel: string,
  recommendSite: boolean
): string => {
  const s = strings.GuestAccess
  switch (choice.scope) {
    case 'SPGroup':
      return format(s.FromGroup, spGroupLabel)
    case 'M365Group':
      return s.FromM365Group
    case 'Account':
      return s.FromOrganization
    default:
      return recommendSite ? s.FromSiteRecommended : s.FromSite
  }
}

/** Mounted for one guest at a time, so everything starts fresh when it opens. */
export const RemoveGuestDialog: React.FC<IRemoveGuestDialogProps> = ({
  row,
  settings,
  retry,
  getOtherSites,
  onRemove,
  onClose
}) => {
  const s = strings.GuestAccess
  const { getGroupLabel } = useInviteGuestsContext()
  // Only what is shown. The removal itself always gets the full title.
  const labelOf = (c: IRemoveChoice): string =>
    c.spGroupName ? getGroupLabel(c.spGroupName).label : ''
  const known = getRemoveChoices(row, settings)
  const choices = retry ? [retry] : known
  const groups = known.filter(isGroupChoice)
  const [selected, setSelected] = React.useState<number>(() =>
    retry ? 0 : choices.indexOf(getDefaultChoice(choices) as IRemoveChoice)
  )
  const choice: IRemoveChoice | undefined = choices[selected]
  const [understood, setUnderstood] = React.useState(false)
  const [sending, setSending] = React.useState(false)
  const [sendFailed, setSendFailed] = React.useState(false)
  const [otherSites, setOtherSites] = React.useState<IOtherSite[] | 'loading' | 'failed'>('loading')
  // State is too late to stop the second click of a double click.
  const sent = React.useRef(false)

  const canDeleteAccount = choices.some((c) => c.scope === 'Account')
  React.useEffect(() => {
    if (!canDeleteAccount) return undefined
    let cancelled = false
    getOtherSites(row)
      .then((sites) => {
        if (!cancelled) setOtherSites(sites)
      })
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.warn('(RemoveGuestDialog) Could not read the other sites of the guest:', error)
        if (!cancelled) setOtherSites('failed')
      })
    return () => {
      cancelled = true
    }
  }, [canDeleteAccount, getOtherSites, row])

  const isAccount = choice?.scope === 'Account'
  // After an error the item may be there anyway, for example after a timeout, so
  // the owner has to look before sending another one.
  const canSend =
    !!choice && !sending && !sendFailed && (!isAccount || (understood && otherSites !== 'loading'))

  const send = (): void => {
    if (!choice || !canSend || sent.current) return
    sent.current = true
    setSending(true)
    onRemove(row, choice)
      .then(onClose)
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.error('(RemoveGuestDialog) Could not send the removal:', error)
        setSending(false)
        setSendFailed(true)
      })
  }

  const renderConsequence = (): React.ReactNode => {
    if (!choice) return null
    if (choice.scope === 'Site') return <p>{format(s.SiteText, row.name)}</p>
    if (isGroupChoice(choice)) {
      const others = groups.filter(
        (g) => g.scope !== choice.scope || g.spGroupName !== choice.spGroupName
      )
      return (
        <p>
          {format(s.GroupText, row.name, groupName(choice, labelOf(choice)))}
          {others.length > 0 &&
            ` ${format(s.StillInText, row.name, joinNames(others.map((g) => groupName(g, labelOf(g)))))}`}
        </p>
      )
    }
    return (
      <>
        <p>{format(s.AccountText, row.name)}</p>
        {otherSites === 'loading' ? (
          <Spinner size='extra-tiny' label={s.OtherSitesLoading} className={styles.spinner} />
        ) : otherSites === 'failed' ? (
          <MessageBar intent='warning' layout='multiline'>
            <MessageBarBody>{format(s.OtherSitesFailed, row.name)}</MessageBarBody>
          </MessageBar>
        ) : otherSites.length === 0 ? (
          <p>{format(s.OtherSitesNone, row.name)}</p>
        ) : (
          <div>
            <p className={styles.listHeading}>{format(s.OtherSitesHeader, row.name)}</p>
            <ul className={styles.siteList}>
              {otherSites.map((site) => (
                <li key={site.url}>{site.title}</li>
              ))}
            </ul>
          </div>
        )}
        <p>{format(s.AccountOwnerText, row.name)}</p>
      </>
    )
  }

  return (
    <Dialog
      open
      modalType='modal'
      onOpenChange={(_, data) => {
        // While it is being sent, an error would have nowhere to show.
        if (!data.open && !sending) onClose()
      }}>
      <DialogSurface className={styles.dialogSurface}>
        <DialogBody>
          <DialogTitle>{format(retry ? s.RetryDialogTitle : s.DialogTitle, row.name)}</DialogTitle>
          <DialogContent className={styles.dialogContent}>
            {/* The name comes from an item anyone can write. The address is what the
                runbook checks against the account. */}
            <div className={styles.email}>{getGuestAddress(row)}</div>
            {retry ? (
              <p className={styles.listHeading}>{choiceLabel(retry, labelOf(retry), false)}</p>
            ) : (
              <Field label={format(s.ChoiceLabel, row.name)}>
                <RadioGroup
                  value={String(selected)}
                  disabled={sending}
                  onChange={(_, data) => {
                    setSelected(Number(data.value))
                    setUnderstood(false)
                  }}>
                  {choices.map((c, i) => (
                    <Radio
                      key={`${c.scope}-${c.spGroupName || ''}`}
                      value={String(i)}
                      label={choiceLabel(c, labelOf(c), groups.length === 1)}
                    />
                  ))}
                </RadioGroup>
              </Field>
            )}
            <div aria-live='polite' className={styles.consequence}>
              {renderConsequence()}
            </div>
            {isAccount && (
              <Checkbox
                checked={understood}
                disabled={sending}
                onChange={(_, data) => setUnderstood(data.checked === true)}
                label={s.AccountCheckbox}
              />
            )}
            <p>{s.TakesMinutes}</p>
            {sendFailed && (
              <div role='alert'>
                <MessageBar intent='error' layout='multiline'>
                  <MessageBarBody>{s.SendFailed}</MessageBarBody>
                </MessageBar>
              </div>
            )}
          </DialogContent>
          <DialogActions>
            <Button appearance='secondary' disabled={sending} onClick={onClose}>
              {strings.CancelButton}
            </Button>
            {/* Keeps focus while disabled, so an error does not leave it nowhere. */}
            <Button
              appearance='primary'
              disabledFocusable={!canSend}
              icon={sending ? <Spinner size='tiny' /> : undefined}
              onClick={send}>
              {sending ? s.SendingButton : s.RemoveButton}
            </Button>
          </DialogActions>
        </DialogBody>
      </DialogSurface>
    </Dialog>
  )
}
