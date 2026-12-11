/**
 * A Teams template as `ProvisionService.getTeamTemplates` returns it.
 */
export interface ITeamTemplateOption {
  title?: string
  templateId?: string
  description?: string
  adminCenterTemplate?: boolean
}

/**
 * The Teams template fields of a provisioning request.
 *
 * `ProcessProvisionRequest` creates the team from a template when `TeamsTemplate`
 * is `standard` or `AdminCenterTemplate` is true. Any other `TeamsTemplate` is taken
 * to be the group id of a team to clone. A template from the Teams admin center must
 * therefore carry `AdminCenterTemplate`, or the request goes to the clone call and
 * fails.
 *
 * @param templateId The chosen template's `TemplateId`. Empty means Standard.
 * @param templates The rows of the "Teams Templates" list.
 * @param createsTeam Whether the request creates a team at all.
 */
export function resolveTeamsTemplate(
  templateId: string | undefined,
  templates: ITeamTemplateOption[] | undefined,
  createsTeam: boolean
): { TeamsTemplate: string; AdminCenterTemplate: boolean } {
  if (!createsTeam) {
    return { TeamsTemplate: '', AdminCenterTemplate: false }
  }
  const id = templateId || 'standard'
  if (id === 'standard') {
    return { TeamsTemplate: id, AdminCenterTemplate: false }
  }
  const template = (templates ?? []).find((t) => t.templateId === id)
  return { TeamsTemplate: id, AdminCenterTemplate: template?.adminCenterTemplate === true }
}
