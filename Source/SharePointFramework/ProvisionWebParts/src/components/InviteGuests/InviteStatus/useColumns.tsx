import * as React from 'react'
import {
  createTableColumn,
  type DataGridProps,
  type TableColumnDefinition,
  type TableColumnId
} from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import { useInviteGuestsContext } from '../context'
import { CopyButton } from '../CopyButton'
import { GroupName } from '../GroupName'
import { GuestPersona } from '../GuestPersona'
import { getInvitedName } from './invitedName'
import { StatusBadge } from './StatusBadge'
import type {
  M365GroupRoleStored,
  SPGroupAction,
  SPPermissionLevelStored
} from '../../../models/IGuestRequest'
import type { InviteStatusRow } from './types'

const formatDate = (iso: string): string => {
  if (!iso) return ''
  const d = new Date(iso)
  return d.toLocaleString()
}

// Takes the STORED type: rows created before the guest-role lock can still
// hold 'Member'/'Owner', and the grid must keep rendering them truthfully.
const m365RoleLabel = (role: M365GroupRoleStored | undefined): string => {
  switch (role) {
    case 'Visitor':
      return strings.M365GroupRoleVisitorLabel
    case 'Member':
      return strings.M365GroupRoleMemberLabel
    case 'Owner':
      return strings.M365GroupRoleOwnerLabel
    case 'None':
      return strings.M365GroupRoleNoneLabel
    default:
      return ''
  }
}

const spActionLabel = (action: SPGroupAction | undefined): string => {
  switch (action) {
    case 'AddToExisting':
      return strings.SPGroupActionExistingLabel
    case 'CreateNew':
      return strings.SPGroupActionNewLabel
    case 'None':
      return strings.SPGroupActionNoneLabel
    default:
      return ''
  }
}

const spPermissionLabel = (level: SPPermissionLevelStored | undefined): string => {
  switch (level) {
    case 'Read':
      return strings.SPPermissionRead
    case 'Contribute':
      return strings.SPPermissionContribute
    case 'Edit':
      return strings.SPPermissionEdit
    case 'Full Control':
      return strings.SPPermissionFullControl
    default:
      return ''
  }
}

export interface IUseColumnsResult {
  columns: TableColumnDefinition<InviteStatusRow>[]
  /** The heading of a column, for the narrow layout where the header row is hidden. */
  getColumnLabel: (columnId: TableColumnId) => string | undefined
  defaultSortState: DataGridProps['defaultSortState']
  getCellFocusMode: (columnId: TableColumnId) => 'none' | 'group' | 'cell' | undefined
}

export function useColumns(): IUseColumnsResult {
  const {
    showCopyRedeemUrl,
    showColumnM365Role,
    showColumnSPGroupAction,
    showColumnSPGroupName,
    showColumnSPPermissionLevel,
    showColumnRequestedBy,
    showColumnCreated,
    getGroupLabel
  } = useInviteGuestsContext()

  return React.useMemo<IUseColumnsResult>(() => {
    const cols: TableColumnDefinition<InviteStatusRow>[] = [
      createTableColumn<InviteStatusRow>({
        columnId: 'guest',
        compare: (a, b) =>
          (getInvitedName(a) || a.Title).localeCompare(getInvitedName(b) || b.Title),
        renderHeaderCell: () => strings.ColumnGuest,
        renderCell: (item) => (
          <GuestPersona name={getInvitedName(item)} email={item.Title} company={item.Company} />
        )
      }),
      createTableColumn<InviteStatusRow>({
        columnId: 'status',
        compare: (a, b) => a.Status.localeCompare(b.Status),
        renderHeaderCell: () => strings.ColumnStatus,
        renderCell: (item) => <StatusBadge status={item.Status} errorMessage={item.ErrorMessage} />
      })
    ]

    if (showColumnM365Role) {
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'm365Role',
          compare: (a, b) =>
            m365RoleLabel(a.M365GroupRole).localeCompare(m365RoleLabel(b.M365GroupRole)),
          renderHeaderCell: () => strings.ColumnM365GroupRole,
          renderCell: (item) => m365RoleLabel(item.M365GroupRole)
        })
      )
    }

    if (showColumnSPGroupAction) {
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'spGroupAction',
          compare: (a, b) =>
            spActionLabel(a.SPGroupAction).localeCompare(spActionLabel(b.SPGroupAction)),
          renderHeaderCell: () => strings.ColumnSPGroupAction,
          renderCell: (item) => spActionLabel(item.SPGroupAction)
        })
      )
    }

    if (showColumnSPGroupName) {
      const groupLabel = (item: InviteStatusRow): string =>
        item.SPGroupName ? getGroupLabel(item.SPGroupName).label : ''
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'spGroupName',
          compare: (a, b) => groupLabel(a).localeCompare(groupLabel(b)),
          renderHeaderCell: () => strings.ColumnSPGroupName,
          renderCell: (item) => (item.SPGroupName ? <GroupName title={item.SPGroupName} /> : '')
        })
      )
    }

    if (showColumnSPPermissionLevel) {
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'spPermissionLevel',
          compare: (a, b) =>
            spPermissionLabel(a.SPPermissionLevel).localeCompare(
              spPermissionLabel(b.SPPermissionLevel)
            ),
          renderHeaderCell: () => strings.ColumnSPPermissionLevel,
          renderCell: (item) => spPermissionLabel(item.SPPermissionLevel)
        })
      )
    }

    if (showColumnRequestedBy) {
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'requestedBy',
          compare: (a, b) => (a.RequestedBy?.Title ?? '').localeCompare(b.RequestedBy?.Title ?? ''),
          renderHeaderCell: () => strings.ColumnRequestedBy,
          renderCell: (item) => item.RequestedBy?.Title ?? ''
        })
      )
    }

    if (showColumnCreated) {
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'created',
          compare: (a, b) => new Date(a.Created).getTime() - new Date(b.Created).getTime(),
          renderHeaderCell: () => strings.ColumnCreated,
          renderCell: (item) => formatDate(item.Created)
        })
      )
    }

    if (showCopyRedeemUrl) {
      cols.push(
        createTableColumn<InviteStatusRow>({
          columnId: 'redeemUrl',
          renderHeaderCell: () => '',
          renderCell: (item) =>
            item.Status === 'Invited' && item.InviteRedeemUrl ? (
              <CopyButton text={item.InviteRedeemUrl} label={strings.CopyRedeemUrlLabel} />
            ) : null
        })
      )
    }

    const labels: Record<string, string> = {
      m365Role: strings.ColumnM365GroupRole,
      spGroupAction: strings.ColumnSPGroupAction,
      spGroupName: strings.ColumnSPGroupName,
      spPermissionLevel: strings.ColumnSPPermissionLevel,
      requestedBy: strings.ColumnRequestedBy,
      created: strings.ColumnCreated
    }
    const getColumnLabel = (columnId: TableColumnId): string | undefined => labels[columnId]

    const defaultSortState: DataGridProps['defaultSortState'] = {
      sortColumn: 'created',
      sortDirection: 'descending'
    }

    const getCellFocusMode = (columnId: TableColumnId): 'none' | 'group' | 'cell' | undefined => {
      if (columnId === 'redeemUrl' || columnId === 'guest') return 'group'
      return 'none'
    }

    return { columns: cols, getColumnLabel, defaultSortState, getCellFocusMode }
  }, [
    showCopyRedeemUrl,
    showColumnM365Role,
    showColumnSPGroupAction,
    showColumnSPGroupName,
    showColumnSPPermissionLevel,
    showColumnRequestedBy,
    showColumnCreated,
    getGroupLabel
  ])
}
