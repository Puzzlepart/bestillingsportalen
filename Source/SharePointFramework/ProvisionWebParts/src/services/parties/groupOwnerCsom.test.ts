import { buildSetGroupOwnerXml } from './groupOwnerCsom'

describe('buildSetGroupOwnerXml', () => {
  it('sets Owner on the group to the owner group and calls Update', () => {
    const xml = buildSetGroupOwnerXml(14, 3)
    expect(xml).toContain(
      '<SetProperty Id="1" ObjectPathId="5" Name="Owner"><Parameter ObjectPathId="6" /></SetProperty>'
    )
    expect(xml).toContain('<Method Name="Update" Id="2" ObjectPathId="5" />')
    expect(xml).toContain(
      '<Method Id="5" ParentId="7" Name="GetById"><Parameters><Parameter Type="Number">14</Parameter></Parameters></Method>'
    )
    expect(xml).toContain(
      '<Method Id="6" ParentId="7" Name="GetById"><Parameters><Parameter Type="Number">3</Parameter></Parameters></Method>'
    )
  })

  it('writes only whole numbers into the request', () => {
    expect(buildSetGroupOwnerXml(14.7, 3)).toContain('<Parameter Type="Number">14</Parameter>')
  })
})
