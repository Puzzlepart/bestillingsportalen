import * as React from 'react'
import {
  Button,
  Table,
  TableBody,
  TableCell,
  TableHeader,
  TableHeaderCell,
  TableRow
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import { RemovalResult } from './RemovalHistory'
import { canRetry, getRemovalState } from './removeChoices'
import list from '../list.module.scss'
import { useInviteGuestsContext } from '../context'
import { DateText } from '../DateText'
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
    <Table noNativeElements aria-label={s.Header} className={list.table}>
      <TableHeader className={list.header}>
        <TableRow>
          <TableHeaderCell className={list.guest}>{s.ColumnName}</TableHeaderCell>
          {showGuestColumnCompany && <TableHeaderCell>{s.ColumnCompany}</TableHeaderCell>}
          {showGuestColumnAccess && (
            <TableHeaderCell className={list.wide}>{s.ColumnAccess}</TableHeaderCell>
          )}
          {showGuestColumnInvited && (
            <TableHeaderCell className={list.date}>{s.ColumnInvited}</TableHeaderCell>
          )}
          {showGuestColumnInvitedBy && <TableHeaderCell>{s.ColumnInvitedBy}</TableHeaderCell>}
          <TableHeaderCell className={list.actionsCell}>
            <span className={list.visuallyHidden}>{s.ColumnActions}</span>
          </TableHeaderCell>
        </TableRow>
      </TableHeader>
      <TableBody>
        {rows.map((row) => {
          const state = getRemovalState(row, now)
          return (
            <TableRow key={row.key} className={list.row}>
              <TableCell className={`${list.nameCell} ${list.guest}`}>
                <GuestPersona name={row.name} email={row.email} company={row.company} />
              </TableCell>
              {showGuestColumnCompany && (
                <TableCell className={list.cell} data-label={s.ColumnCompany}>
                  <span>{row.company || s.NoValue}</span>
                </TableCell>
              )}
              {showGuestColumnAccess && (
                <TableCell className={`${list.cell} ${list.wide}`} data-label={s.ColumnAccess}>
                  <span>{renderAccess(row, isGroupConnected)}</span>
                </TableCell>
              )}
              {showGuestColumnInvited && (
                <TableCell className={`${list.cell} ${list.date}`} data-label={s.ColumnInvited}>
                  {row.invited ? <DateText iso={row.invited} /> : <span>{s.NoValue}</span>}
                </TableCell>
              )}
              {showGuestColumnInvitedBy && (
                <TableCell className={list.cell} data-label={s.ColumnInvitedBy}>
                  <span>{row.invitedBy || s.NoValue}</span>
                </TableCell>
              )}
              <TableCell className={list.actionsCell}>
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
                <TableCell className={list.resultCell}>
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
