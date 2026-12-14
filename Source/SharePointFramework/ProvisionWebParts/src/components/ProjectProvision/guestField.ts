import { IProvisionField } from './types'

/** Looks up a field in the form, as `getField` in `useProvisionDrawer` does. */
export type GetField = (fieldName: string) => Pick<IProvisionField, 'hidden'> | undefined

/**
 * Whether the Gjester field (`guest`) is hidden in the form. It is hidden when
 * the form does not have it, when it or the field for external sharing is
 * hidden under Konfigurer felter or for the site type, and until the requester
 * turns on external sharing. The form and the request use this same check.
 *
 * @param getField Looks up a field in the form
 * @param externalSharing Whether the requester has turned on external sharing
 */
export function isGuestFieldHidden(getField: GetField, externalSharing: boolean): boolean {
  const guestField = getField('guest')
  return (
    !guestField || !!guestField.hidden || !!getField('externalSharing')?.hidden || !externalSharing
  )
}

/**
 * The guests the request is sent with, separated by semicolons. When the
 * Gjester field is hidden, the request has no guests. Guests chosen before the
 * field was hidden, for example under another site type, are not sent.
 *
 * @param getField Looks up a field in the form
 * @param externalSharing Whether the requester has turned on external sharing
 * @param guests The guests in the form
 */
export function getRequestGuests(
  getField: GetField,
  externalSharing: boolean,
  guests: string[] | undefined
): string | undefined {
  return isGuestFieldHidden(getField, externalSharing) ? '' : guests?.join(';')
}
