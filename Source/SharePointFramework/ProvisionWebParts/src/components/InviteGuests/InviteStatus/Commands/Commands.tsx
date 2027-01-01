import * as React from 'react'
import { SearchBox, Toolbar, ToolbarButton, ToolbarDivider } from '@fluentui/react-components'
import { ArrowClockwise24Regular } from '@fluentui/react-icons'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './Commands.module.scss'

interface ICommandsProps {
  search: string
  onSearchChange: (value: string) => void
  onRefresh: () => void
  refreshing: boolean
}

export const Commands: React.FC<ICommandsProps> = ({
  search,
  onSearchChange,
  onRefresh,
  refreshing
}) => {
  return (
    <Toolbar aria-label={strings.StatusHeader} className={styles.toolbar}>
      <ToolbarButton
        appearance='subtle'
        icon={<ArrowClockwise24Regular />}
        onClick={onRefresh}
        disabledFocusable={refreshing}>
        {strings.RefreshButton}
      </ToolbarButton>
      <ToolbarDivider />
      <SearchBox
        placeholder={strings.StatusSearchPlaceholder}
        value={search}
        onChange={(_, data) => onSearchChange(data.value)}
        className={styles.searchBox}
      />
    </Toolbar>
  )
}
