import { setDefaultOn } from './defaultOn'

describe('setDefaultOn', () => {
  it('turns on what has no value, and keeps what is chosen', () => {
    const properties: { a?: boolean; b?: boolean; c?: boolean; other?: boolean } = {
      b: false,
      c: true
    }
    setDefaultOn(properties, ['a', 'b', 'c'])
    expect(properties).toEqual({ a: true, b: false, c: true })
  })
})
