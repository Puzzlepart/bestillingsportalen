import { resolveTeamsTemplate } from './resolveTeamsTemplate'

const templates = [
  { title: 'Standard', templateId: 'standard', adminCenterTemplate: false },
  { title: 'Company-wide', templateId: 'SmallBusinessOrgWide', adminCenterTemplate: true },
  {
    title: 'Prosjektmal',
    templateId: '0f7e4c2a-1d3b-4e5f-8a9b-0c1d2e3f4a5b',
    adminCenterTemplate: false
  }
]

describe('resolveTeamsTemplate', () => {
  it('marks a template from the Teams admin center', () => {
    expect(resolveTeamsTemplate('SmallBusinessOrgWide', templates, true)).toEqual({
      TeamsTemplate: 'SmallBusinessOrgWide',
      AdminCenterTemplate: true
    })
  })

  it('leaves a team to clone unmarked', () => {
    expect(resolveTeamsTemplate('0f7e4c2a-1d3b-4e5f-8a9b-0c1d2e3f4a5b', templates, true)).toEqual({
      TeamsTemplate: '0f7e4c2a-1d3b-4e5f-8a9b-0c1d2e3f4a5b',
      AdminCenterTemplate: false
    })
  })

  it('uses Standard when no template is chosen', () => {
    expect(resolveTeamsTemplate(undefined, templates, true)).toEqual({
      TeamsTemplate: 'standard',
      AdminCenterTemplate: false
    })
    expect(resolveTeamsTemplate('', templates, true)).toEqual({
      TeamsTemplate: 'standard',
      AdminCenterTemplate: false
    })
  })

  it('sends no template when the request creates no team', () => {
    expect(resolveTeamsTemplate('SmallBusinessOrgWide', templates, false)).toEqual({
      TeamsTemplate: '',
      AdminCenterTemplate: false
    })
  })

  it('leaves an unknown template unmarked, as before', () => {
    expect(resolveTeamsTemplate('SmallBusinessOrgWide', undefined, true)).toEqual({
      TeamsTemplate: 'SmallBusinessOrgWide',
      AdminCenterTemplate: false
    })
  })
})
