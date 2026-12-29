import * as React from 'react'
import {
  Button,
  Table,
  TableBody,
  TableCell,
  TableHeader,
  TableHeaderCell,
  TableRow,
  Tooltip
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './GuestAccess.module.scss'
import { formatDateTime, RemovalResult } from './RemovalHistory'
import { canRetry, getRemovalState } from './removeChoices'
import { useInviteGuestsContext } from '../context'
import { GroupName } from '../GroupName'
import { GuestPersona } from '../GuestPersona'
import { format } from '../../../utils/format'
import type { IGuestRemovalSettings, IGuestRow } from '../../../services'

interface IGuestTableProps {
  rows: IGuestRow[]
  settings: IGuestRemovalSettings
  now: number
  isGroupConnected: boolean
  onRemove: (row: IGuestRow) => void
  onRetry: (row: IGuestRow) => void
}

const formatDay = (iso: string): string =>
  new Date(iso).toLocaleDateString(undefined, { day: '2-digit', month: '2-digit', year: 'numeric' })

const renderAccess = (row: IGuestRow, isGroupConnected: boolean): React.ReactNode => {
  const s = strings.GuestAccess
  if (row.noKnownAccess) return s.AccessSeeResult
  const access: React.ReactNode[] = row.spGroups.map((title) => (
    <GroupName key={title} title={title} />
  ))
  if (row.inM365Group) access.push(s.M365Group)
  // The web part cannot read who is in the Microsoft 365 group without a new
  // Graph permission, so on such a site the group is a possible explanation too.
  if (access.length === 0) {
    return isGroupConnected ? s.AccessUnknownGroupConnected : s.AccessUnknown
  }
  if (row.hasSharedContent) access.push(s.AccessShared)
  return access.map((item, i) => (
    <React.Fragment key={i}>
      {i > 0 && ', '}
      {item}
    </React.Fragment>
  ))
}

export const GuestTable: React.FC<IGuestTableProps> = ({
  rows,
  settings,
  now,
  isGroupConnected,
  onRemove,
  onRetry
}) => {
  const {
    showGuestColumnCompany,
    showGuestColumnAccess,
    showGuestColumnInvited,
    showGuestColumnInvitedBy
  } = useInviteGuestsContext()
  const s = strings.GuestAccess
  return (
    <Table noNativeElements aria-label={s.Header} className={styles.table}>
      <TableHeader className={styles.header}>
        <TableRow>
          <TableHeaderCell className={styles.guest}>{s.ColumnName}</TableHeaderCell>
          {showGuestColumnCompany && <TableHeaderCell>{s.ColumnCompany}</TableHeaderCell>}
          {showGuestColumnAccess && (
            <TableHeaderCell className={styles.wide}>{s.ColumnAccess}</TableHeaderCell>
          )}
          {showGuestColumnInvited && (
            <TableHeaderCell className={styles.date}>{s.ColumnInvited}</TableHeaderCell>
          )}
          {showGuestColumnInvitedBy && <TableHeaderCell>{s.ColumnInvitedBy}</TableHeaderCell>}
          <TableHeaderCell className={styles.actionsCell}>
            <span className={styles.visuallyHidden}>{s.ColumnActions}</span>
          </TableHeaderCell>
        </TableRow>
      </TableHeader>
      <TableBody>
        {rows.map((row) => {
          const state = getRemovalState(row, now)
          return (
            <TableRow key={row.key} className={styles.row}>
              <TableCell className={`${styles.nameCell} ${styles.guest}`}>
                <GuestPersona name={row.name} email={row.email} company={row.company} />
              </TableCell>
              {showGuestColumnCompany && (
                <TableCell className={styles.cell} data-label={s.ColumnCompany}>
                  <span>{row.company || s.NoValue}</span>
                </TableCell>
              )}
              {showGuestColumnAccess && (
                <TableCell className={`${styles.cell} ${styles.wide}`} data-label={s.ColumnAccess}>
                  <span>{renderAccess(row, isGroupConnected)}</span>
                </TableCell>
              )}
              {showGuestColumnInvited && (
                <TableCell className={`${styles.cell} ${styles.date}`} data-label={s.ColumnInvited}>
                  {row.invited ? (
                    <Tooltip
                      content={formatDateTime(row.invited)}
                      relationship='description'
                      withArrow>
                      <span tabIndex={0}>{formatDay(row.invited)}</span>
                    </Tooltip>
                  ) : (
                    <span>{s.NoValue}</span>
                  )}
                </TableCell>
              )}
              {showGuestColumnInvitedBy && (
                <TableCell className={styles.cell} data-label={s.ColumnInvitedBy}>
                  <span>{row.invitedBy || s.NoValue}</span>
                </TableCell>
              )}
              <TableCell className={styles.actionsCell}>
                {canRetry(row, settings, now) && (
                  <Button
                    size='small'
                    aria-haspopup='dialog'
                    aria-label={format(s.RetryLabel, row.name)}
                    onClick={() => onRetry(row)}>
                    {s.RetryButton}
                  </Button>
                )}
                {/* Still focusable while disabled: the dialog gives focus back to it. */}
                <Button
                  size='small'
                  data-remove-guest={row.key}
                  aria-haspopup='dialog'
                  aria-label={format(s.RemoveLabel, row.name)}
                  disabledFocusable={state === 'pending'}
                  onClick={() => onRemove(row)}>
                  {s.RemoveButton}
                </Button>
              </TableCell>
              {state !== 'none' && row.latestRemoval && (
                <TableCell className={styles.resultCell}>
                  <RemovalResult removal={row.latestRemoval} now={now} />
                </TableCell>
              )}
            </TableRow>
          )
        })}
      </TableBody>
    </Table>
  )
}
