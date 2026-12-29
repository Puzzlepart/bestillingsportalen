// The localized strings are a webpack module that Jest cannot resolve. Here
// every string is its own name. The mock comes before the imports, since Heft
// does not move it there.
jest.mock(
  'ProvisionWebPartsStrings',
  () => {
    const names = new Proxy({}, { get: (_, name) => String(name) })
    return { Provision: names }
  },
  { virtual: true }
)

import { FluentProvider, Tooltip, webLightTheme } from '@fluentui/react-components'
import React from 'react'
import ReactDOM from 'react-dom'
import { IProjectProvisionContext, ProjectProvisionContext } from '../context'
import { IRequestItem, Status } from './types'
import { useColumns } from './useColumns'

/** The content of the tooltip on the status, or undefined without a tooltip. */
const renderStatusReason = (status: Status, statusReason?: string): string | undefined => {
  let cell: React.ReactElement
  const Probe = () => {
    const column = useColumns(undefined).find((c) => c.columnId === 'status')
    cell = column.renderCell({ status, statusReason } as IRequestItem) as React.ReactElement
    return null
  }
  const container = document.createElement('div')
  ReactDOM.render(
    <FluentProvider theme={webLightTheme}>
      <ProjectProvisionContext.Provider value={{} as unknown as IProjectProvisionContext}>
        <Probe />
      </ProjectProvisionContext.Provider>
    </FluentProvider>,
    container
  )
  ReactDOM.unmountComponentAtNode(container)
  const content = cell.props.children as React.ReactElement
  return content.type === Tooltip ? content.props.content : undefined
}

describe('status column', () => {
  it('shows why the space was not created', () => {
    expect(renderStatusReason(Status.SpaceCreationFailed, 'reason')).toBe('reason')
  })

  it('shows which guests were not invited when the space was created', () => {
    expect(renderStatusReason(Status.SpaceCreated, 'reason')).toBe('reason')
  })

  it('has no tooltip when the space was created without remarks', () => {
    expect(renderStatusReason(Status.SpaceCreated, '')).toBeUndefined()
  })

  it('has no tooltip for a request that is being processed again', () => {
    expect(renderStatusReason(Status.SpaceCreation, 'an earlier reason')).toBeUndefined()
  })
})
