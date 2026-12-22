import * as React from 'react'
import {
  Accordion,
  AccordionHeader,
  AccordionItem,
  AccordionPanel,
  Badge,
  Table,
  TableBody,
  TableCell,
  TableHeader,
  TableHeaderCell,
  TableRow
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './GuestAccess.module.scss'
import { format } from '../../../utils/format'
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

export const removalStatusLabel = (status: GuestRemovalStatus): string => {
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

/**
 * The status in the language of the page, with the result under it. The result of
 * a failed removal can be a technical message in English, so it never stands alone.
 */
export const RemovalResult: React.FC<{ removal: IGuestRemoval }> = ({ removal }) => (
  <div className={styles.result}>
    <Badge appearance='tint' color={COLOR_BY_STATUS[removal.Status]}>
      {removalStatusLabel(removal.Status)}
    </Badge>
    {removal.ResultMessage && <div className={styles.resultMessage}>{removal.ResultMessage}</div>}
  </div>
)

const scopeLabel = (removal: IGuestRemoval): string => {
  switch (removal.RemovalScope) {
    case 'SPGroup':
      return format(strings.GuestAccess.GroupTemplate, removal.SPGroupName)
    case 'M365Group':
      return strings.GuestAccess.M365Group
    case 'Account':
      return strings.GuestAccess.WholeOrganization
    default:
      return strings.GuestAccess.WholeSite
  }
}

const formatDateTime = (iso: string): string =>
  new Date(iso).toLocaleString(undefined, {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit'
  })

/** Every removal asked for on this site. The list is the log. */
export const RemovalHistory: React.FC<{ removals: IGuestRemoval[] }> = ({ removals }) => {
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
                    <span>{scopeLabel(removal)}</span>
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
                    <RemovalResult removal={removal} />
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
