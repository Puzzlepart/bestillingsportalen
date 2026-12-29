import * as React from 'react'
import {
  Accordion,
  AccordionHeader,
  AccordionItem,
  AccordionPanel,
  Badge,
  Button,
  Table,
  TableBody,
  TableCell,
  TableHeader,
  TableHeaderCell,
  TableRow,
  useId
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './GuestAccess.module.scss'
import { isAwaitingResult } from './removeChoices'
import { useInviteGuestsContext } from '../context'
import { format } from '../../../utils/format'
import type { GetGroupLabel } from '../../../services/parties/groupLabels'
import type { GuestRemovalStatus, IGuestRemoval } from '../../../models/IGuestRemoval'

const COLOR_BY_STATUS: Record<
  GuestRemovalStatus,
  'informative' | 'success' | 'warning' | 'danger'
> = {
  Pending: 'informative',
  Removed: 'success',
  PartiallyRemoved: 'warning',
  Failed: 'danger'
}

const statusLabel = (status: GuestRemovalStatus): string => {
  switch (status) {
    case 'Pending':
      return strings.GuestAccess.StatusPending
    case 'Removed':
      return strings.GuestAccess.StatusRemoved
    case 'PartiallyRemoved':
      return strings.GuestAccess.StatusPartial
    default:
      return strings.GuestAccess.StatusFailed
  }
}

/** The status and message to show: a removal nobody answered counts as failed. */
export const describeRemoval = (
  removal: IGuestRemoval,
  now: number
): { status: GuestRemovalStatus; label: string; message?: string } => {
  const unanswered = removal.Status === 'Pending' && !isAwaitingResult(removal, now)
  const status = unanswered ? 'Failed' : removal.Status
  return {
    status,
    label: statusLabel(status),
    message: unanswered ? strings.GuestAccess.Unanswered : removal.ResultMessage
  }
}

/**
 * The status in the language of the page, with the result under it. The result of
 * a failed removal can be a technical message in English, so it never stands alone.
 */
export const RemovalResult: React.FC<{ removal: IGuestRemoval; now: number }> = ({
  removal,
  now
}) => {
  const s = strings.GuestAccess
  const [isOpen, setIsOpen] = React.useState(false)
  const messageId = useId('removal-result')
  const { status, label, message } = describeRemoval(removal, now)
  // The result of a removal that failed can be long and technical.
  const canCollapse =
    (status === 'Failed' || status === 'PartiallyRemoved') && message === removal.ResultMessage
  const toggle = isOpen ? s.ShowLess : s.ShowMore
  return (
    <div className={styles.result}>
      <div className={styles.resultStatus}>
        <Badge appearance='tint' color={COLOR_BY_STATUS[status]}>
          {label}
        </Badge>
        {message && canCollapse && (
          <Button
            size='small'
            appearance='transparent'
            aria-expanded={isOpen}
            aria-controls={messageId}
            aria-label={`${toggle}: ${removal.GuestName || removal.Title}`}
            onClick={() => setIsOpen(!isOpen)}>
            {toggle}
          </Button>
        )}
      </div>
      {message && (
        <div id={messageId} className={styles.resultMessage} hidden={canCollapse && !isOpen}>
          {message}
        </div>
      )}
    </div>
  )
}

const scopeLabel = (removal: IGuestRemoval, getGroupLabel: GetGroupLabel): string => {
  switch (removal.RemovalScope) {
    case 'SPGroup':
      return format(
        strings.GuestAccess.GroupTemplate,
        removal.SPGroupName && getGroupLabel(removal.SPGroupName).label
      )
    case 'M365Group':
      return strings.GuestAccess.M365Group
    case 'Account':
      return strings.GuestAccess.WholeOrganization
    default:
      return strings.GuestAccess.WholeSite
  }
}

export const formatDateTime = (iso: string): string =>
  new Date(iso).toLocaleString(undefined, {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit'
  })

/** Every removal asked for on this site. The list is the log. */
export const RemovalHistory: React.FC<{ removals: IGuestRemoval[]; now: number }> = ({
  removals,
  now
}) => {
  const { getGroupLabel } = useInviteGuestsContext()
  if (removals.length === 0) return null
  const s = strings.GuestAccess
  return (
    <Accordion collapsible>
      <AccordionItem value='history'>
        <AccordionHeader as='h4'>{s.HistoryLabel}</AccordionHeader>
        <AccordionPanel className={styles.historyPanel}>
          <Table noNativeElements aria-label={s.HistoryLabel} className={styles.table}>
            <TableHeader className={styles.header}>
              <TableRow>
                <TableHeaderCell>{s.ColumnName}</TableHeaderCell>
                <TableHeaderCell>{s.ColumnScope}</TableHeaderCell>
                <TableHeaderCell>{s.ColumnRemovedBy}</TableHeaderCell>
                <TableHeaderCell>{s.ColumnDate}</TableHeaderCell>
                <TableHeaderCell className={styles.wide}>{s.ColumnResult}</TableHeaderCell>
              </TableRow>
            </TableHeader>
            <TableBody>
              {removals.map((removal) => (
                <TableRow key={removal.Id} className={styles.row}>
                  <TableCell className={styles.nameCell}>
                    {removal.GuestName || removal.Title}
                  </TableCell>
                  <TableCell className={styles.cell} data-label={s.ColumnScope}>
                    <span>{scopeLabel(removal, getGroupLabel)}</span>
                  </TableCell>
                  <TableCell className={styles.cell} data-label={s.ColumnRemovedBy}>
                    <span>{removal.Author?.Title || s.NoValue}</span>
                  </TableCell>
                  <TableCell className={styles.cell} data-label={s.ColumnDate}>
                    <span>{formatDateTime(removal.Created)}</span>
                  </TableCell>
                  <TableCell
                    className={`${styles.cell} ${styles.wide}`}
                    data-label={s.ColumnResult}>
                    <RemovalResult removal={removal} now={now} />
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </AccordionPanel>
      </AccordionItem>
    </Accordion>
  )
}
