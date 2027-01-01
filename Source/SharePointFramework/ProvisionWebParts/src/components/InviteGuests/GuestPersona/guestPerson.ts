export interface IGuestPersonInput {
  name?: string
  email?: string
  company?: string
}

export interface IGuestPerson {
  /** What the row shows: the name, or the address when there is no name. */
  label: string
  /** Set only when the name is a real one, so initials say something. */
  initialsName?: string
  /** Set only when the label does not already show it. */
  email?: string
  company?: string
  /** Everything the card shows, for screen readers. */
  description: string
}

/**
 * How to show a guest. An account without a name of its own gets the address, or
 * the part before the '@', as its name, and such a name is not a real one.
 */
export const getGuestPerson = (guest: IGuestPersonInput): IGuestPerson => {
  const name = (guest.name || '').trim()
  const email = (guest.email || '').trim()
  const company = (guest.company || '').trim() || undefined
  const lowerName = name.toLowerCase()
  const lowerEmail = email.toLowerCase()
  const label = name || email
  const otherEmail = email && lowerEmail !== label.toLowerCase() ? email : undefined
  const isRealName = !!name && name.indexOf('@') === -1 && lowerName !== lowerEmail.split('@')[0]
  return {
    label,
    initialsName: isRealName ? name : undefined,
    email: otherEmail,
    company,
    description: [label, otherEmail, company].filter(Boolean).join(', ')
  }
}
