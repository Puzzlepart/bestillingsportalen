import * as React from 'react'
import {
  MessageBar,
  MessageBarBody,
  Spinner,
  Table,
  TableBody,
  TableCell,
  TableHeader,
  TableHeaderCell,
  TableRow,
  useTableFeatures,
  useTableSort,
  type TableColumnId
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './InviteStatus.module.scss'
import list from '../list.module.scss'
import { Commands } from './Commands'
import { useColumns } from './useColumns'
import { useInviteStatus } from './useInviteStatus'
import type { InviteStatusRow } from './types'

const CLASS_BY_COLUMN: Record<string, string> = {
  guest: list.guest,
  status: list.status,
  spGroupAction: list.wide,
  spGroupName: list.wide,
  created: list.date
}

/** As many as fit where the guests with access are still a table. */
const DEFAULT_COLUMN_COUNT = 7

interface IStatusGridProps {
  /** Called when the button that had focus is gone, after a retry. */
  onFocusLost: () => void
}

export const StatusGrid: React.FC<IStatusGridProps> = ({ onFocusLost }) => {
  const { rows, search, setSearch, onRefresh, onRetry, retryingId, retryFailed, loading } =
    useInviteStatus(onFocusLost)
  const columns = useColumns({ onRetry, retryingId })
  const {
    getRows,
    sort: { getSortDirection, toggleColumnSort, sort }
  } = useTableFeatures<InviteStatusRow>({ columns, items: rows }, [
    useTableSort({ defaultSortState: { sortColumn: 'created', sortDirection: 'descending' } })
  ])
  const cellClass = (columnId: TableColumnId): string => CLASS_BY_COLUMN[columnId] || ''

  return (
    <>
      <Commands
        search={search}
        onSearchChange={setSearch}
        onRefresh={() => {
          void onRefresh()
        }}
        refreshing={loading}
      />
      {retryFailed && (
        <div role='alert'>
          <MessageBar intent='error' layout='multiline'>
            <MessageBarBody>{strings.RetryFailedMessage}</MessageBarBody>
          </MessageBar>
        </div>
      )}
      {rows.length === 0 ? (
        loading ? (
          <Spinner
            size='extra-tiny'
            label={strings.StatusDialogSpinnerLabel}
            className={styles.spinner}
          />
        ) : (
          <div className={styles.message}>
            {search.trim()
              ? strings.StatusDialogNoSearchResultsLabel
              : strings.StatusDialogNoResultsLabel}
          </div>
        )
      ) : (
        <Table
          noNativeElements
          sortable
          aria-label={strings.StatusHeader}
          className={`${list.table} ${columns.length > DEFAULT_COLUMN_COUNT ? list.manyColumns : ''}`}>
          <TableHeader className={list.header}>
            <TableRow>
              {columns.map((column) =>
                column.columnId === 'actions' ? (
                  <TableHeaderCell key='actions' sortable={false} className={list.actionsCell}>
                    <span className={list.visuallyHidden}>{column.renderHeaderCell()}</span>
                  </TableHeaderCell>
                ) : (
                  <TableHeaderCell
                    key={column.columnId}
                    className={cellClass(column.columnId)}
                    sortDirection={getSortDirection(column.columnId)}
                    onClick={(e) => toggleColumnSort(e, column.columnId)}>
                    {column.renderHeaderCell()}
                  </TableHeaderCell>
                )
              )}
            </TableRow>
          </TableHeader>
          <TableBody>
            {sort(getRows()).map(({ item }) => (
              <TableRow key={item.Id} className={list.row}>
                {columns.map((column) => {
                  const { columnId } = column
                  if (columnId === 'guest' || columnId === 'actions') {
                    return (
                      <TableCell
                        key={columnId}
                        className={
                          columnId === 'guest' ? `${list.nameCell} ${list.guest}` : list.actionsCell
                        }>
                        {column.renderCell(item)}
                      </TableCell>
                    )
                  }
                  return (
                    <TableCell
                      key={columnId}
                      className={`${list.cell} ${cellClass(columnId)}`}
                      data-label={column.renderHeaderCell()}>
                      <span>{column.renderCell(item) || strings.GuestAccess.NoValue}</span>
                    </TableCell>
                  )
                })}
              </TableRow>
            ))}
          </TableBody>
        </Table>
      )}
    </>
  )
}
