import * as React from 'react'
import {
  Badge,
  MessageBar,
  MessageBarBody,
  MessageBarTitle,
  Spinner
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './GuestAccess.module.scss'
import { GuestTable } from './GuestTable'
import { describeRemoval, RemovalHistory } from './RemovalHistory'
import { RemoveGuestDialog } from './RemoveGuestDialog'
import { countFailedRemovals, type IRemoveChoice } from './removeChoices'
import { useGuestAccess } from './useGuestAccess'
import list from '../list.module.scss'
import { Section } from '../Section'
import { format } from '../../../utils/format'
import type { IGuestRemoval } from '../../../models/IGuestRemoval'
import type { IGuestRow } from '../../../services'

const guestName = (removal: IGuestRemoval): string => removal.GuestName || removal.Title

/**
 * «Gjester med tilgang», closed until the owner opens it. Renders nothing unless
 * guest removal is on and can be read.
 */
export const GuestAccess: React.FC = () => {
  const {
    settings,
    isGroupConnected,
    rows,
    removals,
    readAt,
    requestsFailed,
    loadFailed,
    sentFor,
    finished,
    remove,
    getOtherSites
  } = useGuestAccess()
  const [dialog, setDialog] = React.useState<{ row: IGuestRow; retry?: IRemoveChoice }>()
  const section = React.useRef<HTMLElement>(null)
  const toggle = React.useRef<HTMLButtonElement>(null)
  // The button that had focus, and the guest it is for.
  const lastFocus = React.useRef<{ button: HTMLElement; key: string } | undefined>(undefined)

  // Gives focus back when the dialog closes, and when the row that had focus is
  // gone because the guest is removed. The retry button is gone after a retry, so
  // then it goes to the remove button of the guest, or to the button in the heading.
  React.useEffect(() => {
    const last = lastFocus.current
    if (dialog || !last) return
    const active = document.activeElement
    if (active && active !== document.body) return
    const removeButton = Array.from(
      section.current?.querySelectorAll<HTMLElement>('[data-remove-guest]') || []
    ).find((b) => b.dataset.removeGuest === last.key)
    const target = last.button.isConnected ? last.button : removeButton || toggle.current
    target?.focus()
  }, [dialog, rows])

  const openDialog = (row: IGuestRow, retry?: IRemoveChoice): void => {
    lastFocus.current = { button: document.activeElement as HTMLElement, key: row.key }
    setDialog({ row, retry })
  }

  if (!settings) return null

  const s = strings.GuestAccess
  const unread = loadFailed || requestsFailed
  const failedCount = countFailedRemovals(rows || [], readAt)
  const warning = !rows || rows.length === 0 ? s.LoadFailed : s.RefreshFailed
  return (
    <>
      <Section
        title={s.Header}
        info={s.Description}
        // A number is only right when everything could be read.
        count={rows && !unread ? rows.length : undefined}
        badges={
          failedCount > 0 && (
            <Badge appearance='tint' color='danger'>
              {format(s.FailedCount, failedCount)}
            </Badge>
          )
        }
        sectionRef={section}
        toggleRef={toggle}
        messages={
          <div aria-live='polite' className={styles.messages}>
            {sentFor && <span className={list.visuallyHidden}>{format(s.SentText, sentFor)}</span>}
            {finished.map((removal) =>
              removal.Status === 'Removed' ? (
                <MessageBar key={removal.Id} intent='success' layout='multiline'>
                  <MessageBarBody>
                    <MessageBarTitle>{guestName(removal)}</MessageBarTitle>
                    {removal.ResultMessage || s.StatusRemoved}
                  </MessageBarBody>
                </MessageBar>
              ) : (
                // The row shows these; here they are only read out.
                <span key={removal.Id} className={list.visuallyHidden}>
                  {`${guestName(removal)}: ${describeRemoval(removal, readAt).label}. ${describeRemoval(removal, readAt).message || ''}`}
                </span>
              )
            )}
          </div>
        }>
        {unread && (
          <MessageBar intent='warning' layout='multiline'>
            <MessageBarBody>{warning}</MessageBarBody>
          </MessageBar>
        )}
        {rows ? (
          rows.length === 0 ? (
            // Nobody found is only true when everything could be read.
            !unread && (
              <div className={styles.message}>
                {s.Empty}
                {isGroupConnected && ` ${s.TeamsHint}`}
              </div>
            )
          ) : (
            <GuestTable
              rows={rows}
              settings={settings}
              now={readAt}
              isGroupConnected={isGroupConnected}
              onRemove={(row) => openDialog(row)}
              onRetry={(row) =>
                row.latestRemoval &&
                openDialog(row, {
                  scope: row.latestRemoval.RemovalScope,
                  spGroupName: row.latestRemoval.SPGroupName
                })
              }
            />
          )
        ) : (
          !loadFailed && <Spinner size='extra-tiny' label={s.Loading} className={styles.spinner} />
        )}
        {isGroupConnected && rows && rows.length > 0 && (
          <div className={styles.description}>{s.TeamsHint}</div>
        )}
        <RemovalHistory removals={removals} now={readAt} />
      </Section>
      {dialog && (
        <RemoveGuestDialog
          row={dialog.row}
          retry={dialog.retry}
          settings={settings}
          getOtherSites={getOtherSites}
          onRemove={remove}
          onClose={() => setDialog(undefined)}
        />
      )}
    </>
  )
}
