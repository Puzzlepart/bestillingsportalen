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

const accessLabel = (row: IGuestRow, isGroupConnected: boolean): string => {
  const s = strings.GuestAccess
  if (row.noKnownAccess) return s.AccessSeeResult
  const access = [...row.spGroups]
  if (row.inM365Group) access.push(s.M365Group)
  // The web part cannot read who is in the Microsoft 365 group without a new
  // Graph permission, so on such a site the group is a possible explanation too.
  if (access.length === 0) {
    return isGroupConnected ? s.AccessUnknownGroupConnected : s.AccessUnknown
  }
  if (row.hasSharedContent) access.push(s.AccessShared)
  return access.join(', ')
}

export const GuestTable: React.FC<IGuestTableProps> = ({
  rows,
  settings,
  now,
  isGroupConnected,
  onRemove,
  onRetry
}) => {
  const s = strings.GuestAccess
  return (
    <Table noNativeElements aria-label={s.Header} className={styles.table}>
      <TableHeader className={styles.header}>
        <TableRow>
          <TableHeaderCell>{s.ColumnName}</TableHeaderCell>
          <TableHeaderCell>{s.ColumnCompany}</TableHeaderCell>
          <TableHeaderCell className={styles.wide}>{s.ColumnAccess}</TableHeaderCell>
          <TableHeaderCell>{s.ColumnInvited}</TableHeaderCell>
          <TableHeaderCell>{s.ColumnInvitedBy}</TableHeaderCell>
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
              <TableCell className={styles.nameCell}>
                <div>{row.name}</div>
                {row.email && row.email !== row.name && (
                  <div className={styles.email}>{row.email}</div>
                )}
              </TableCell>
              <TableCell className={styles.cell} data-label={s.ColumnCompany}>
                <span>{row.company || s.NoValue}</span>
              </TableCell>
              <TableCell className={`${styles.cell} ${styles.wide}`} data-label={s.ColumnAccess}>
                <span>{accessLabel(row, isGroupConnected)}</span>
              </TableCell>
              <TableCell className={styles.cell} data-label={s.ColumnInvited}>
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
              <TableCell className={styles.cell} data-label={s.ColumnInvitedBy}>
                <span>{row.invitedBy || s.NoValue}</span>
              </TableCell>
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
