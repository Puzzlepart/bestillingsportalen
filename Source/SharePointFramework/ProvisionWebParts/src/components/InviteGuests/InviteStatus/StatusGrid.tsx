import * as React from 'react'
import {
  DataGrid,
  DataGridBody,
  DataGridCell,
  DataGridHeader,
  DataGridHeaderCell,
  DataGridRow,
  Spinner,
  type DataGridProps,
  type TableColumnId
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './InviteStatus.module.scss'
import { useInviteGuestsContext } from '../context'
import { Commands } from './Commands'
import { useColumns } from './useColumns'
import { useInviteStatus } from './useInviteStatus'
import type { InviteStatusRow } from './types'

const CLASS_BY_COLUMN: Record<string, string> = {
  guest: styles.guest,
  status: styles.status,
  spGroupAction: styles.wide,
  spGroupName: styles.wide,
  created: styles.date,
  redeemUrl: styles.copy
}
const cellClass = (columnId: TableColumnId): string => CLASS_BY_COLUMN[columnId] || ''

export const StatusGrid: React.FC = () => {
  const { columns, getColumnLabel, defaultSortState, getCellFocusMode } = useColumns()
  const { showRetryButton } = useInviteGuestsContext()
  const {
    rows,
    search,
    setSearch,
    selectedId,
    setSelectedId,
    retryEnabled,
    onRefresh,
    onRetry,
    loading
  } = useInviteStatus()

  const onSelectionChange: DataGridProps['onSelectionChange'] = (_e, data) => {
    const next = Array.from(data.selectedItems)[0]
    setSelectedId(typeof next === 'number' ? next : undefined)
  }

  const selectedItems = React.useMemo<Set<number>>(
    () => (selectedId !== undefined ? new Set([selectedId]) : new Set()),
    [selectedId]
  )

  return (
    <>
      <div className={styles.description}>{strings.StatusDialogDescription}</div>
      {loading ? (
        <Spinner
          size='extra-tiny'
          label={strings.StatusDialogSpinnerLabel}
          className={styles.gridSpinner}
        />
      ) : (
        <Commands
          search={search}
          onSearchChange={setSearch}
          onRefresh={() => {
            void onRefresh()
          }}
          onRetry={() => {
            void onRetry()
          }}
          retryEnabled={retryEnabled}
          refreshing={loading}
          showRetryButton={showRetryButton}
        />
      )}
      <div className={styles.gridContainer}>
        <DataGrid
          items={rows}
          columns={columns}
          defaultSortState={defaultSortState}
          sortable
          className={styles.grid}
          selectionMode='single'
          selectedItems={selectedItems}
          onSelectionChange={onSelectionChange}
          getRowId={(item: InviteStatusRow) => item.Id}>
          <DataGridHeader className={styles.header}>
            <DataGridRow>
              {({ renderHeaderCell, columnId }) => (
                <DataGridHeaderCell className={cellClass(columnId)}>
                  {renderHeaderCell()}
                </DataGridHeaderCell>
              )}
            </DataGridRow>
          </DataGridHeader>
          {rows.length === 0 ? (
            <div className={styles.message}>
              {search.trim()
                ? strings.StatusDialogNoSearchResultsLabel
                : strings.StatusDialogNoResultsLabel}
            </div>
          ) : (
            <DataGridBody<InviteStatusRow>>
              {({ item, rowId }) => (
                <DataGridRow<InviteStatusRow> key={rowId} className={styles.row}>
                  {({ renderCell, columnId }) => (
                    <DataGridCell
                      focusMode={getCellFocusMode(columnId)}
                      className={`${styles.cell} ${cellClass(columnId)}`}
                      data-label={getColumnLabel(columnId)}>
                      {renderCell(item)}
                    </DataGridCell>
                  )}
                </DataGridRow>
              )}
            </DataGridBody>
          )}
        </DataGrid>
      </div>
    </>
  )
}
