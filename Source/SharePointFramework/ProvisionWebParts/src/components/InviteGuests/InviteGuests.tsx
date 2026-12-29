import * as React from 'react'
import {
  Button,
  FluentProvider,
  IdPrefixProvider,
  MessageBar,
  MessageBarBody,
  Toast,
  ToastBody,
  ToastTitle,
  Toaster,
  useId,
  useToastController,
  webLightTheme
} from '@fluentui/react-components'
import { PersonAdd24Regular } from '@fluentui/react-icons'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './InviteGuests.module.scss'
import { InviteGuestsContext } from './context'
import { useGroupLabels } from './useGroupLabels'
import { useInviteGuests } from './useInviteGuests'
import { getInviteGuestsView, type InviteAccess } from './inviteAccess'
import { GuestAccess } from './GuestAccess'
import { InviteDrawer } from './InviteDrawer'
import { InviteStatus } from './InviteStatus'
import { WebPartTitle } from '../WebPartTitle'
import type { IGuestInput } from '../../models/IGuestRequest'
import type { IInviteGuestsProps } from './types'

export const InviteGuests: React.FC<IInviteGuestsProps> = (props) => {
  const {
    title,
    description,
    displayMode,
    inviteMode,
    perGuestProfileMode,
    perGuestRoleMode,
    defaultM365GroupRole,
    defaultSpGroupAction,
    defaultSpGroupName,
    presetSpGroupName,
    showSpActionNone,
    showSpActionAddToExisting,
    showSpActionCreateNew,
    showSpActionPreset,
    spGroupActionOrder,
    defaultSpPermissionLevel,
    autoSelectVisitorGroup,
    lockM365GroupRole,
    lockSpGroupAction,
    showAccessPreview,
    showStatusSummary,
    showCopyRedeemUrl,
    showRetryButton,
    showColumnM365Role,
    showColumnSPGroupAction,
    showColumnSPGroupName,
    showColumnSPPermissionLevel,
    showColumnRequestedBy,
    showColumnCreated,
    showGuestColumnCompany,
    showGuestColumnAccess,
    showGuestColumnInvited,
    showGuestColumnInvitedBy,
    showM365GroupRoleSection,
    showSPGroupSection,
    hiddenSpGroups,
    allowedSpGroups,
    fixedRoleGroups,
    showGuestAccess,
    service,
    siteService,
    graphService,
    guestAccessService,
    guestRemovalService,
    siteUrl,
    siteTitle
  } = props
  const [drawerOpen, setDrawerOpen] = React.useState(false)
  // ?inviteGroup=<group id> opens the panel with that group chosen, e.g. from
  // the Inviter gjester button in Samarbeidsparter. Used once.
  const [preselectGroupId, setPreselectGroupId] = React.useState<number | undefined>(() => {
    try {
      const id = Number(new URLSearchParams(window.location.search).get('inviteGroup'))
      return Number.isInteger(id) && id > 0 ? id : undefined
    } catch {
      return undefined
    }
  })
  const [access, setAccess] = React.useState<InviteAccess>(undefined)
  const view = getInviteGuestsView(access)
  const canInvite = view === 'invite'
  const state = useInviteGuests({ service, siteUrl, siteTitle })
  const getGroupLabel = useGroupLabels({
    siteService,
    siteTitle,
    enabled: canInvite && !state.loading,
    requests: state.requests
  })

  // Only owners of the site can invite guests: the AddGuestToSite runbook
  // refuses requests from anyone else. See getInviteGuestsView for what others see.
  React.useEffect(() => {
    let cancelled = false
    void (async () => {
      try {
        const level = await siteService.getCurrentUserAccessLevel()
        if (!cancelled) setAccess(level)
      } catch {
        if (!cancelled) setAccess('error')
      }
    })()
    return () => {
      cancelled = true
    }
  }, [siteService])

  React.useEffect(() => {
    if (preselectGroupId !== undefined && canInvite) setDrawerOpen(true)
  }, [preselectGroupId, canInvite])

  const onDrawerOpenChange = React.useCallback((open: boolean) => {
    setDrawerOpen(open)
    if (!open) setPreselectGroupId(undefined)
  }, [])

  const fluentProviderId = useId('fp-bp-guest-invite')
  const fluentProviderToasterId = useId('fp-bp-guest-invite-toaster')
  const toasterId = useId('bp-guest-invite-toaster-')
  const { dispatchToast } = useToastController(toasterId)

  const onInvite = React.useCallback(
    async (guests: IGuestInput[]) => {
      try {
        await state.invite(guests)
        setDrawerOpen(false)
        dispatchToast(
          <Toast appearance='inverted'>
            <ToastTitle>{strings.ToastSuccessTitle}</ToastTitle>
            <ToastBody>{strings.ToastSuccessBody}</ToastBody>
          </Toast>,
          { intent: 'success' }
        )
      } catch (e) {
        dispatchToast(
          <Toast appearance='inverted'>
            <ToastTitle>{strings.ToastErrorTitle}</ToastTitle>
            <ToastBody>{(e as Error).message || strings.ToastErrorBody}</ToastBody>
          </Toast>,
          { intent: 'error' }
        )
      }
    },
    [state, dispatchToast]
  )

  const contextValue = React.useMemo(
    () => ({
      siteUrl,
      siteTitle,
      inviteMode,
      perGuestProfileMode,
      perGuestRoleMode,
      defaultM365GroupRole,
      defaultSpGroupAction,
      defaultSpGroupName,
      presetSpGroupName,
      showSpActionNone,
      showSpActionAddToExisting,
      showSpActionCreateNew,
      showSpActionPreset,
      spGroupActionOrder,
      defaultSpPermissionLevel,
      autoSelectVisitorGroup,
      lockM365GroupRole,
      lockSpGroupAction,
      showAccessPreview,
      showStatusSummary,
      showCopyRedeemUrl,
      showRetryButton,
      showColumnM365Role,
      showColumnSPGroupAction,
      showColumnSPGroupName,
      showColumnSPPermissionLevel,
      showColumnRequestedBy,
      showColumnCreated,
      showGuestColumnCompany,
      showGuestColumnAccess,
      showGuestColumnInvited,
      showGuestColumnInvitedBy,
      showM365GroupRoleSection,
      showSPGroupSection,
      hiddenSpGroups,
      allowedSpGroups,
      fixedRoleGroups,
      service,
      siteService,
      graphService,
      guestAccessService,
      guestRemovalService,
      requests: state.requests,
      getGroupLabel,
      loading: state.loading,
      error: state.error,
      refresh: state.refresh,
      invite: onInvite,
      retry: state.retry
    }),
    [
      siteUrl,
      siteTitle,
      inviteMode,
      perGuestProfileMode,
      perGuestRoleMode,
      defaultM365GroupRole,
      defaultSpGroupAction,
      defaultSpGroupName,
      presetSpGroupName,
      showSpActionNone,
      showSpActionAddToExisting,
      showSpActionCreateNew,
      showSpActionPreset,
      spGroupActionOrder,
      defaultSpPermissionLevel,
      autoSelectVisitorGroup,
      lockM365GroupRole,
      lockSpGroupAction,
      showAccessPreview,
      showStatusSummary,
      showCopyRedeemUrl,
      showRetryButton,
      showColumnM365Role,
      showColumnSPGroupAction,
      showColumnSPGroupName,
      showColumnSPPermissionLevel,
      showColumnRequestedBy,
      showColumnCreated,
      showGuestColumnCompany,
      showGuestColumnAccess,
      showGuestColumnInvited,
      showGuestColumnInvitedBy,
      showM365GroupRoleSection,
      showSPGroupSection,
      hiddenSpGroups,
      allowedSpGroups,
      fixedRoleGroups,
      service,
      siteService,
      graphService,
      guestAccessService,
      guestRemovalService,
      state,
      getGroupLabel,
      onInvite
    ]
  )

  // Render nothing until the access check resolves, and nothing when it fails. This
  // deliberately swallows access-related errors (e.g. a guest 403-ing on the site
  // groups). Users of the site who are not owners see a message instead of the
  // invite UI, so the page is not just empty.
  if (view === 'checking' || view === 'hidden') {
    return null
  }

  if (view === 'notOwner') {
    return (
      <IdPrefixProvider value={fluentProviderId}>
        <FluentProvider theme={webLightTheme}>
          <div className={styles.inviteGuests}>
            <div className={styles.titleRow}>
              <WebPartTitle title={title} description={description} />
            </div>
            <MessageBar intent='info'>
              <MessageBarBody>{strings.InviteNotOwnerMessage}</MessageBarBody>
            </MessageBar>
          </div>
        </FluentProvider>
      </IdPrefixProvider>
    )
  }

  return (
    <IdPrefixProvider value={fluentProviderId}>
      <FluentProvider theme={webLightTheme}>
        <InviteGuestsContext.Provider value={contextValue}>
          <div className={styles.inviteGuests}>
            <div className={styles.titleRow}>
              <WebPartTitle title={title} description={description} />
              <div className={styles.actions}>
                <Button
                  appearance='primary'
                  icon={<PersonAdd24Regular />}
                  iconPosition='before'
                  onClick={() => setDrawerOpen(true)}
                  aria-haspopup='dialog'>
                  {strings.InviteButton}
                </Button>
                {displayMode !== 'inline' && <InviteStatus mode='dialog' />}
              </div>
            </div>

            {state.error && (
              <div className={styles.error} role='alert'>
                {state.error}
              </div>
            )}

            {displayMode === 'inline' && <InviteStatus mode='inline' />}

            {showGuestAccess && <GuestAccess />}

            <InviteDrawer
              open={drawerOpen}
              onOpenChange={onDrawerOpenChange}
              preselectGroupId={preselectGroupId}
            />
          </div>
        </InviteGuestsContext.Provider>
      </FluentProvider>
      <IdPrefixProvider value={fluentProviderToasterId}>
        <FluentProvider theme={webLightTheme}>
          <Toaster toasterId={toasterId} position='bottom-end' />
        </FluentProvider>
      </IdPrefixProvider>
    </IdPrefixProvider>
  )
}

InviteGuests.defaultProps = {
  title: 'Gjesteinvitasjon',
  description: 'Inviter eksterne gjester til området og se status på tidligere invitasjoner.',
  displayMode: 'dialog',
  inviteMode: 'Multi',
  perGuestProfileMode: 'Optional',
  perGuestRoleMode: 'Optional',
  defaultM365GroupRole: 'Member',
  defaultSpGroupAction: 'None',
  defaultSpGroupName: '',
  presetSpGroupName: '',
  showSpActionNone: true,
  showSpActionAddToExisting: true,
  showSpActionCreateNew: true,
  showSpActionPreset: true,
  spGroupActionOrder: '',
  defaultSpPermissionLevel: 'Read',
  autoSelectVisitorGroup: true,
  lockM365GroupRole: false,
  lockSpGroupAction: false,
  showAccessPreview: true,
  showStatusSummary: true,
  showCopyRedeemUrl: true,
  showRetryButton: true,
  showColumnM365Role: true,
  showColumnSPGroupAction: false,
  showColumnSPGroupName: true,
  showColumnSPPermissionLevel: false,
  showColumnRequestedBy: true,
  showColumnCreated: true,
  showGuestColumnCompany: false,
  showGuestColumnAccess: true,
  showGuestColumnInvited: true,
  showGuestColumnInvitedBy: true,
  showM365GroupRoleSection: true,
  showSPGroupSection: true,
  hiddenSpGroups: '',
  allowedSpGroups: '',
  fixedRoleGroups: '',
  showGuestAccess: true
} satisfies Partial<IInviteGuestsProps>
