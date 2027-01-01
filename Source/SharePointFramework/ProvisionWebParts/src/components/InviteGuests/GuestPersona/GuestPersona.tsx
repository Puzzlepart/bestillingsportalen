import * as React from 'react'
import { Avatar, Popover, PopoverSurface, PopoverTrigger } from '@fluentui/react-components'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './GuestPersona.module.scss'
import { CopyButton } from '../CopyButton'
import { getGuestPerson, type IGuestPersonInput } from './guestPerson'

/** A guest on one line, with a card that opens on hover, click and Enter. */
export const GuestPersona: React.FC<IGuestPersonInput> = (guest) => {
  const { label, initialsName, email, company, description } = getGuestPerson(guest)
  const [open, setOpen] = React.useState(false)
  // Focus moves into the card only when it is opened on purpose: just passing over
  // a guest must not take the focus from where the user is typing.
  const [isPinned, setIsPinned] = React.useState(false)
  const trigger = React.useRef<HTMLButtonElement>(null)
  const color = initialsName ? 'colorful' : 'neutral'
  const address = (guest.email || '').trim()
  const copyButton = address && <CopyButton text={address} label={strings.CopyEmailLabel} />
  return (
    <Popover
      unstable_disableAutoFocus={!isPinned}
      openOnHover
      withArrow
      size='small'
      positioning='above-start'
      open={open}
      onOpenChange={(e, data) => {
        // A tap first counts as hovering, which opens the card. The click that
        // follows must not close it again, only pin it. The next click closes it.
        const isTriggerClick = e.type === 'click' && !!trigger.current?.contains(e.target as Node)
        const isOpen = isTriggerClick ? !isPinned : data.open
        setOpen(isOpen)
        setIsPinned(isOpen && (isTriggerClick || isPinned))
      }}>
      <PopoverTrigger disableButtonEnhancement>
        <button ref={trigger} type='button' className={styles.trigger} aria-label={description}>
          <Avatar aria-hidden size={28} name={initialsName} color={color} />
          <span className={styles.label}>{label}</span>
        </button>
      </PopoverTrigger>
      <PopoverSurface className={styles.card} aria-label={label}>
        <Avatar aria-hidden size={48} name={initialsName} color={color} />
        <div className={styles.details}>
          <div className={styles.name}>
            <span>{label}</span>
            {!email && copyButton}
          </div>
          {email && (
            <div className={styles.detail}>
              <span>{email}</span>
              {copyButton}
            </div>
          )}
          {company && <div className={styles.detail}>{company}</div>}
        </div>
      </PopoverSurface>
    </Popover>
  )
}
