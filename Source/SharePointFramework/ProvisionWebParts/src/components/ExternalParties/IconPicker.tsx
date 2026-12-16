import * as React from 'react'
import { ToggleButton } from '@fluentui/react-components'
import * as strings from 'ProvisionWebPartsStrings'

import { PARTY_ICONS } from '../../services/parties/partyIcons'
import styles from './ExternalParties.module.scss'

/**
 * Icon for a party: one of the emoji in PARTY_ICONS, or none. An icon outside
 * the list (suggested by the type, or the one the party has) is shown as an
 * extra choice. Use it as the child of a Field.
 */
export const IconPicker: React.FC<{
  value: string
  /** Icons shown in addition to the list, when they are not in it. */
  extra?: (string | undefined)[]
  onChange: (icon: string) => void
}> = ({ value, extra = [], onChange, ...field }) => {
  const added = extra.filter(
    (icon, i) => icon && !PARTY_ICONS.includes(icon) && extra.indexOf(icon) === i
  )
  return (
    // Field passes id and aria-labelledby to its child through the rest props.
    <div {...field} role='group' className={styles.iconPicker}>
      <ToggleButton
        appearance='subtle'
        className={styles.iconNone}
        checked={!value}
        onClick={() => onChange('')}>
        {strings.Parties.IconNone}
      </ToggleButton>
      {[...added, ...PARTY_ICONS].map((icon) => (
        <ToggleButton
          key={icon}
          appearance='subtle'
          className={styles.iconButton}
          checked={value === icon}
          onClick={() => onChange(icon)}>
          {icon}
        </ToggleButton>
      ))}
    </div>
  )
}
