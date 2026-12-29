import { useEffect } from 'react'
import { IProjectProvisionProps, IProjectProvisionState } from './types'
import { parseSiteClassifications } from '../../utils/parseSiteClassifications'
import { isVisibleToUser } from '../../utils/userIds'

/**
 * The classes the order form offers: the `SiteClassifications` setting, but only
 * when the 'Provisioning Requests' list has the Classification column to store the
 * choice in. The column is only looked up when there are classes to offer.
 */
async function getClassifications(
  props: IProjectProvisionProps,
  settings: any[]
): Promise<string[]> {
  const classifications = parseSiteClassifications(
    settings?.find((setting) => setting.title === 'SiteClassifications')?.value
  )
  if (classifications.length === 0) return []
  const hasColumn = await props.provisionService.provisionRequestFieldExists(
    props.provisionUrl,
    'Classification'
  )
  return hasColumn ? classifications : []
}

/**
 * Component data fetch hook for `ProjectProvision`. This hook is responsible for
 * fetching data and setting state.
 *
 * @param props Props
 * @param refetch Timestamp for refetch. Changes to this variable refetches the data in `useEffect`
 * @param setState Set state callback
 */
export function useProjectProvisionDataFetch(
  props: IProjectProvisionProps,
  refetch: number,
  setState: (newState: Partial<IProjectProvisionState>) => void
) {
  useEffect(() => {
    Promise.all([
      props.provisionService.getProvisionSiteAccess(props.provisionUrl),
      props.provisionService.isProvisionSiteAdmin(props.provisionUrl)
    ])
      .then(([access, isAdmin]) => {
        if (access !== 'granted') {
          setState({
            accessDenied: access === 'denied',
            siteNotFound: access === 'notFound',
            loading: false,
            isRefetching: false
          })
          return
        }

        Promise.all([
          props.provisionService.getProvisionRequestSettings(props.provisionUrl),
          props.provisionService.getProvisionTypes(props.provisionUrl),
          props.provisionService.getSiteTemplates(props.provisionUrl),
          props.provisionService.getTeamTemplates(props.provisionUrl),
          props.provisionService.getSensitivityLabels(props.provisionUrl),
          props.provisionService.getRetentionLabels(props.provisionUrl),
          props.provisionService.getLocales(props.provisionUrl),
          props.provisionService.getTimeZones(props.provisionUrl),
          // The people fields hold IDs from the provisioning site's user list, so the
          // user is matched by that ID, not by e-mail address
          props.provisionService.getCurrentUserId(props.provisionUrl).then(async (userId) => ({
            userId,
            requests: await props.provisionService.fetchProvisionRequests(
              userId,
              props.provisionUrl
            )
          }))
        ])
          .then(
            async ([
              settings,
              types,
              siteTemplates,
              teamTemplates,
              sensitivityLabels,
              retentionLabels,
              locales,
              timeZones,
              { userId, requests }
            ]) => {
              const classifications = await getClassifications(props, settings)
              setState({
                settings,
                types: types.filter(
                  (type) =>
                    !props.excludedTypes?.includes(type.title) &&
                    isVisibleToUser(type.visibleTo, userId)
                ),
                siteTemplates,
                teamTemplates,
                sensitivityLabels: sensitivityLabels.filter((label) => !label.isLibrary),
                sensitivityLabelsLibrary: sensitivityLabels.filter((label) => label.isLibrary),
                retentionLabels,
                locales,
                timeZones,
                classifications,
                requests,
                isProvisionSiteAdmin: isAdmin,
                loading: false,
                isRefetching: false
              })
            }
          )
          .catch((error) => {
            setState({
              error,
              loading: false,
              isRefetching: false
            })
          })
      })
      .catch(() => {
        setState({
          accessDenied: true,
          loading: false,
          isRefetching: false
        })
      })
  }, [refetch])
}
