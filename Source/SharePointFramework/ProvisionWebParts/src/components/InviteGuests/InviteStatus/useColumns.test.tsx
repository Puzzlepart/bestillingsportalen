// Every string is its own name, since Jest cannot resolve the localized strings.
jest.mock(
  'ProvisionWebPartsStrings',
  () => new Proxy({}, { get: (_, name) => (name === '__esModule' ? false : String(name)) }),
  { virtual: true }
)

import React from 'react'
import ReactDOM from 'react-dom'
import { InviteGuestsContext } from '../context'
import type { IInviteGuestsContext } from '../types'
import { useColumns } from './useColumns'

const getColumnIds = (settings: Partial<IInviteGuestsContext>): unknown[] => {
  let ids: unknown[] = []
  const Probe = (): null => {
    ids = useColumns({ onRetry: () => undefined, retryingId: undefined }).map((c) => c.columnId)
    return null
  }
  const container = document.createElement('div')
  ReactDOM.render(
    <InviteGuestsContext.Provider value={settings as IInviteGuestsContext}>
      <Probe />
    </InviteGuestsContext.Provider>,
    container
  )
  ReactDOM.unmountComponentAtNode(container)
  return ids
}

describe('useColumns', () => {
  it('has one column for the actions, when there are any', () => {
    expect(getColumnIds({ showRetryButton: true })).toEqual(['guest', 'status', 'actions'])
    expect(getColumnIds({ showCopyRedeemUrl: true, showRetryButton: true })).toEqual([
      'guest',
      'status',
      'actions'
    ])
  })

  it('always shows the guest and the status', () => {
    expect(getColumnIds({})).toEqual(['guest', 'status'])
  })

  it('shows who asked and when only when they are turned on', () => {
    expect(getColumnIds({ showColumnRequestedBy: true })).toEqual([
      'guest',
      'status',
      'requestedBy'
    ])
    expect(getColumnIds({ showColumnCreated: true })).toEqual(['guest', 'status', 'created'])
  })
})
