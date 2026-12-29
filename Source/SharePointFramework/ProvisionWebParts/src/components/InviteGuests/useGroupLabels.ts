import * as React from 'react'
import type { SiteService } from '../../services/SiteService'
import { createGroupLabels, type GetGroupLabel } from '../../services/parties/groupLabels'

interface IUseGroupLabelsArgs {
  siteService: SiteService
  siteTitle: string
  /** False until the user may see the groups and the first requests are read. */
  enabled: boolean
  /** Read again when this changes: an invitation can have made a new group. */
  requests: unknown
}

/** Until the groups are read, or if they cannot be, the names only lose the prefix. */
export function useGroupLabels({
  siteService,
  siteTitle,
  enabled,
  requests
}: IUseGroupLabelsArgs): GetGroupLabel {
  const [groups, setGroups] = React.useState<{ Title: string; Description?: string }[]>([])
  React.useEffect(() => {
    if (!enabled) return undefined
    let cancelled = false
    siteService
      .getGroupDescriptions()
      .then((read) => {
        if (!cancelled) setGroups(read)
      })
      .catch((error) => {
        // eslint-disable-next-line no-console
        console.warn('(useGroupLabels) Could not read the descriptions of the groups:', error)
      })
    return () => {
      cancelled = true
    }
  }, [siteService, enabled, requests])
  return React.useMemo(() => createGroupLabels(groups, siteTitle), [groups, siteTitle])
}
