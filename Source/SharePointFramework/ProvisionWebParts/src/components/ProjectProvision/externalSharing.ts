import { IProvisionField } from './types'

/** Looks up a field in the form, as `getField` in `useProvisionDrawer` does. */
export type GetField = (fieldName: string) => Pick<IProvisionField, 'hidden'> | undefined

/** External sharing in the form, for the selected site type. */
export interface IExternalSharingState {
  /** `External Sharing` on the selected type in Provisioning Types */
  typeAllowsExternalSharing: boolean
  /**
   * The value of «Tillat eksterne gjester» (`externalSharing`) in the form.
   * When the requester selects a type, it is set to `EnableExternalSharingByDefault`.
   */
  externalSharing: boolean
}

/**
 * Whether the request asks for external sharing (`ExternalSharingRequired`).
 * Never for a type with External Sharing = No, also when
 * `EnableExternalSharingByDefault` is true. For other types it is the value in
 * the form, also when «Tillat eksterne gjester» is hidden under Konfigurer
 * felter: then the requester gets the default.
 *
 * @param state External sharing in the form
 */
export function isExternalSharingRequested(state: IExternalSharingState): boolean {
  return !!state.typeAllowsExternalSharing && !!state.externalSharing
}

/**
 * Whether «Tillat eksterne gjester» (`externalSharing`) is hidden in the form:
 * when it is hidden under Konfigurer felter or for the site type, or when the
 * type has External Sharing = No.
 *
 * @param getField Looks up a field in the form
 * @param typeAllowsExternalSharing `External Sharing` on the selected type
 */
export function isExternalSharingFieldHidden(
  getField: GetField,
  typeAllowsExternalSharing: boolean
): boolean {
  return !!getField('externalSharing')?.hidden || !typeAllowsExternalSharing
}

/**
 * Whether the Gjest(er) field (`guest`) is hidden in the form. It is hidden when
 * the form does not have it, when it is hidden under Konfigurer felter or for
 * the site type, when «Tillat eksterne gjester» is hidden, and until the
 * requester turns on external sharing. The form and the request use this same
 * check.
 *
 * @param getField Looks up a field in the form
 * @param state External sharing in the form
 */
export function isGuestFieldHidden(getField: GetField, state: IExternalSharingState): boolean {
  const guestField = getField('guest')
  return (
    !guestField ||
    !!guestField.hidden ||
    isExternalSharingFieldHidden(getField, state.typeAllowsExternalSharing) ||
    !state.externalSharing
  )
}

/**
 * The guests the request is sent with, separated by semicolons. When the
 * Gjest(er) field is hidden, the request has no guests. Guests chosen before the
 * field was hidden, for example under another site type, are not sent.
 *
 * @param getField Looks up a field in the form
 * @param state External sharing in the form
 * @param guests The guests in the form
 */
export function getRequestGuests(
  getField: GetField,
  state: IExternalSharingState,
  guests: string[] | undefined
): string | undefined {
  return isGuestFieldHidden(getField, state) ? '' : guests?.join(';')
}

/**
 * The fields in the form, with the Gjest(er) field marked hidden when the form
 * hides it. A required Gjest(er) field then does not block saving while it is
 * hidden, for example until the requester turns on external sharing.
 *
 * @param fields The fields in the form
 * @param state External sharing in the form
 */
export function markHiddenGuestField<T extends IProvisionField>(
  fields: T[],
  state: IExternalSharingState
): T[] {
  const getField: GetField = (fieldName) => fields.find((f) => f.fieldName === fieldName)
  if (!isGuestFieldHidden(getField, state)) return fields
  return fields.map((field) =>
    field.fieldName === 'guest' && !field.hidden ? { ...field, hidden: true } : field
  )
}
