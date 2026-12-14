import { isAdministrativeRole, type IRoleBinding } from './SiteService'

// BasePermissions as SharePoint REST returns them for the standard levels.
const role = (Name: string, RoleTypeKind: number, Low: string, High = '0'): IRoleBinding => ({
  Name,
  RoleTypeKind,
  BasePermissions: { High, Low }
})

describe('isAdministrativeRole', () => {
  it('treats Full Control as administrative, whatever its name', () => {
    expect(isAdministrativeRole(role('Full kontroll', 5, '4294967295', '2147483647'))).toBe(true)
  })

  it('does not treat Read, Contribute, Edit or Limited Access as administrative', () => {
    expect(isAdministrativeRole(role('Lese', 2, '138612833', '176'))).toBe(false)
    expect(isAdministrativeRole(role('Bidra', 3, '1011028719', '432'))).toBe(false)
    expect(isAdministrativeRole(role('Redigering', 6, '1011030767', '432'))).toBe(false)
    expect(isAdministrativeRole(role('Begrenset tilgang', 1, '134287360', '0'))).toBe(false)
  })

  it('treats a custom level with Manage Permissions, Manage Web, Manage Subwebs or Create Groups as administrative', () => {
    expect(isAdministrativeRole(role('Tilgangsstyrer', 0, String(0x02000000 | 1)))).toBe(true)
    expect(isAdministrativeRole(role('Nettstedsadmin', 0, String(0x40000000)))).toBe(true)
    expect(isAdministrativeRole(role('Underområder', 0, String(0x00800000)))).toBe(true)
    expect(isAdministrativeRole(role('Gruppeoppretter', 0, String(0x01000000)))).toBe(true)
  })

  it('accepts numbers as well as strings, and a missing mask', () => {
    expect(
      isAdministrativeRole({
        Name: 'x',
        RoleTypeKind: 0,
        BasePermissions: { High: 0, Low: 0x02000000 }
      })
    ).toBe(true)
    expect(isAdministrativeRole({ Name: 'x', RoleTypeKind: 2 })).toBe(false)
  })
})
