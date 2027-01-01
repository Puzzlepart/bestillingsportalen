import type { IGuestRequest } from '../../../models/IGuestRequest'

/** The name given in the invitation, or '' when only the address is known. */
export const getInvitedName = (request: Pick<IGuestRequest, 'FirstName' | 'LastName'>): string =>
  [request.FirstName, request.LastName].filter(Boolean).join(' ').trim()
