/**
 * Gives switches that are on by default a value of their own. A page saved before a
 * switch existed has none, and the property pane then shows it as off while the web
 * part treats it as on, so the first click seems to do nothing.
 */
export const setDefaultOn = <T extends object, K extends keyof T>(
  properties: T,
  names: readonly K[]
): void => {
  for (const name of names) {
    if (properties[name] === undefined || properties[name] === null) {
      properties[name] = true as T[K]
    }
  }
}
