// Every string is its own name, since Jest cannot resolve the localized strings.
jest.mock(
  'ProvisionWebPartsStrings',
  () => new Proxy({}, { get: (_, name) => (name === '__esModule' ? false : String(name)) }),
  { virtual: true }
)

import React from 'react'
import ReactDOM from 'react-dom'
import { act } from 'react-dom/test-utils'
import { GuestPersona } from './GuestPersona'

describe('GuestPersona', () => {
  let container: HTMLDivElement
  const trigger = (): HTMLButtonElement => container.querySelector('button') as HTMLButtonElement
  const isOpen = (): boolean => trigger().getAttribute('aria-expanded') === 'true'
  const send = (type: string): void => {
    act(() => {
      trigger().dispatchEvent(new MouseEvent(type, { bubbles: true, cancelable: true }))
    })
  }

  beforeEach(() => {
    container = document.createElement('div')
    document.body.appendChild(container)
    act(() => {
      ReactDOM.render(<GuestPersona name='Kari Nordmann' email='kari@firma.no' />, container)
    })
  })

  afterEach(() => {
    act(() => {
      ReactDOM.unmountComponentAtNode(container)
    })
    container.remove()
  })

  it('opens on a click and closes on the next one', () => {
    expect(isOpen()).toBe(false)
    send('click')
    expect(isOpen()).toBe(true)
    send('click')
    expect(isOpen()).toBe(false)
  })

  it('stays open on the click that follows hovering, as on a tap', () => {
    send('mouseover')
    expect(isOpen()).toBe(true)
    send('click')
    expect(isOpen()).toBe(true)
    send('click')
    expect(isOpen()).toBe(false)
  })
})
