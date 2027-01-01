import * as React from 'react'
import { InfoLabel, useId } from '@fluentui/react-components'
import { ChevronDown20Regular, ChevronRight20Regular } from '@fluentui/react-icons'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './Section.module.scss'
import { format } from '../../../utils/format'

interface ISectionProps {
  title: string
  info: string
  /** Shown after the title. Left out when it is not known. */
  count?: number
  /** What the owner should notice while the section is closed. */
  badges?: React.ReactNode
  /** Shown whether the section is open or not. */
  messages?: React.ReactNode
  defaultOpen?: boolean
  sectionRef?: React.Ref<HTMLElement>
  toggleRef?: React.Ref<HTMLButtonElement>
  children: React.ReactNode
}

/** A list in the web part that opens and closes from its heading. */
export const Section: React.FC<ISectionProps> = ({
  title,
  info,
  count,
  badges,
  messages,
  defaultOpen = false,
  sectionRef,
  toggleRef,
  children
}) => {
  const [open, setOpen] = React.useState(defaultOpen)
  const panelId = useId('guest-section')
  return (
    <section className={styles.container} ref={sectionRef}>
      <div className={styles.headingRow}>
        <h3 className={styles.heading}>
          <button
            type='button'
            className={styles.toggle}
            ref={toggleRef}
            aria-expanded={open}
            aria-controls={open ? panelId : undefined}
            onClick={() => setOpen(!open)}>
            {open ? <ChevronDown20Regular /> : <ChevronRight20Regular />}
            {title}
            {count !== undefined && ` (${count})`}
          </button>
        </h3>
        <InfoLabel
          info={info}
          infoButton={{ 'aria-label': format(strings.WebPartTitleInfoLabelTitle, title) }}
        />
        <div className={styles.badges}>{badges}</div>
      </div>
      {messages}
      {open && (
        <div id={panelId} className={styles.panel}>
          {children}
        </div>
      )}
    </section>
  )
}
