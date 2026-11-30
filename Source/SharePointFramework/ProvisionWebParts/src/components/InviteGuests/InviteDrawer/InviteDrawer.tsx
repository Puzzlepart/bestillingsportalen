import * as React from 'react'
import {
  Button,
  CounterBadge,
  DrawerBody,
  DrawerFooter,
  DrawerHeader,
  DrawerHeaderTitle,
  OverlayDrawer,
  Popover,
  PopoverSurface,
  PopoverTrigger,
  Spinner,
  Switch
} from '@fluentui/react-components'
import { Dismiss24Regular, Options24Regular } from '@fluentui/react-icons'

import * as strings from 'ProvisionWebPartsStrings'
import styles from './InviteDrawer.module.scss'
import { AccessPreviewPanel } from './AccessPreviewPanel'
import { GuestPicker } from './GuestPicker'
import { GuestProfileForm } from './GuestProfileForm'
import { GuestTabList } from './GuestTabList'
import { M365GroupRoleSection } from './M365GroupRoleSection'
import { SPGroupSection } from './SPGroupSection'
import { useInviteDrawer } from './useInviteDrawer'
import { useInviteGuestsContext } from '../context'
import type { IInviteDrawerProps } from './types'

export const InviteDrawer: React.FC<IInviteDrawerProps> = ({
  open,
  onOpenChange,
  preselectGroupId
}) => {
  const {
    inviteMode,
    perGuestProfileMode,
    perGuestRoleMode,
    defaultM365GroupRole,
    showAccessPreview,
    showM365GroupRoleSection,
    showSPGroupSection,
    lockM365GroupRole,
    lockSpGroupAction,
    presetSpGroupName
  } = useInviteGuestsContext()
  const {
    guests,
    addGuest,
    removeGuest,
    updateGuest,
    activeGuestEmail,
    setActiveGuestEmail,
    activeGuest,
    siteGroups,
    groupSections,
    loadingContext,
    isGroupConnected,
    spActionOptions,
    perGuestProfile,
    setUserPerGuestProfile,
    perGuestRole,
    setUserPerGuestRole,
    sharedM365GroupRole,
    setSharedM365GroupRole,
    sharedSpGroupAction,
    sharedSpGroupName,
    sharedSpPermissionLevel,
    sharedSpGroupNameValidationMessage,
    activeGuestSpGroupNameValidationMessage,
    setSharedSpGroupAction,
    setSharedSpGroupName,
    setSharedSpPermissionLevel,
    submitting,
    submitDisabled,
    submit,
    cancel
  } = useInviteDrawer({ open, onOpenChange, preselectGroupId })

  const guestEmails = React.useMemo(() => guests.map((g) => g.email), [guests])

  // Undefined when the group is not among the loaded site groups (still
  // loading, or filtered out by the admin's group terms) — then the access
  // preview says nothing about it rather than guessing.
  const groupHasSiteAccess = React.useCallback(
    (groupName: string | undefined): boolean | undefined => {
      const group = groupName ? siteGroups.find((g) => g.Title === groupName) : undefined
      return group ? !!group.PermissionLevel : undefined
    },
    [siteGroups]
  )
  // With the guest role the M365 group already grants access (guest → group →
  // the site's member group), so the SP section is a pure add-on; without it,
  // an SP group is the only way the invite grants access to this site.
  const spSectionDescription = (role: 'None' | 'Member'): string =>
    role === 'Member'
      ? strings.SPGroupSectionDescriptionWithGuestRole
      : strings.SPGroupSectionDescriptionNoRole
  // The 'None' action still lands the guest in the standard member group when
  // the role is Gjest (via the M365 group), so its label says "only the
  // standard group" there and "do not add" only when no role is chosen.
  const spNoneLabel = (role: 'None' | 'Member'): string =>
    role === 'Member' ? strings.SPGroupActionNoneWithGuestRoleLabel : strings.SPGroupActionNoneLabel
  const showTabList =
    inviteMode === 'Multi' && guests.length >= 2 && (perGuestProfile || perGuestRole)
  const showToggleRow = perGuestProfileMode === 'Optional' || perGuestRoleMode === 'Optional'
  const activeToggleCount = (perGuestProfile ? 1 : 0) + (perGuestRole ? 1 : 0)

  return (
    <OverlayDrawer
      position='end'
      size='medium'
      open={open}
      onOpenChange={(_, data) => onOpenChange(data.open)}>
      <DrawerHeader>
        <DrawerHeaderTitle
          action={
            <div className={styles.headerActions}>
              {showToggleRow && (
                <Popover>
                  <PopoverTrigger>
                    <Button
                      appearance='subtle'
                      icon={<Options24Regular />}
                      aria-label={strings.ViewSettingsLabel}>
                      {activeToggleCount > 0 && (
                        <CounterBadge
                          count={activeToggleCount}
                          size='small'
                          appearance='filled'
                          color='brand'
                        />
                      )}
                    </Button>
                  </PopoverTrigger>
                  <PopoverSurface>
                    <div className={styles.popoverBody}>
                      {perGuestProfileMode === 'Optional' && (
                        <Switch
                          label={strings.PerGuestProfileLabel}
                          checked={perGuestProfile}
                          onChange={(_, d) => setUserPerGuestProfile(d.checked)}
                          disabled={submitting}
                        />
                      )}
                      {perGuestRoleMode === 'Optional' && (
                        <Switch
                          label={strings.PerGuestRoleLabel}
                          checked={perGuestRole}
                          onChange={(_, d) => setUserPerGuestRole(d.checked)}
                          disabled={submitting}
                        />
                      )}
                    </div>
                  </PopoverSurface>
                </Popover>
              )}
              <Button
                appearance='subtle'
                aria-label={strings.CancelButton}
                icon={<Dismiss24Regular />}
                onClick={cancel}
              />
            </div>
          }>
          {strings.InviteDrawerHeader}
        </DrawerHeaderTitle>
      </DrawerHeader>

      <DrawerBody>
        <div className={styles.body}>
          <p className={styles.description}>{strings.InviteDrawerDescription}</p>

          <GuestPicker
            mode={inviteMode}
            guests={guestEmails}
            onAdd={addGuest}
            onRemove={removeGuest}
            disabled={submitting}
          />

          {showTabList && (
            <GuestTabList
              guests={guests}
              activeEmail={activeGuestEmail}
              onSelect={setActiveGuestEmail}
            />
          )}

          {activeGuest && perGuestProfile && (
            <GuestProfileForm
              guest={activeGuest}
              onChange={(partial) => updateGuest(activeGuest.email, partial)}
              disabled={submitting}
            />
          )}

          {activeGuest && perGuestRole && (
            <>
              {showM365GroupRoleSection && (
                <M365GroupRoleSection
                  role={activeGuest.m365GroupRole ?? defaultM365GroupRole}
                  onChange={(r) => updateGuest(activeGuest.email, { m365GroupRole: r })}
                  disabled={submitting}
                  locked={lockM365GroupRole}
                />
              )}
              {showSPGroupSection && (
                <SPGroupSection
                  description={spSectionDescription(
                    activeGuest.m365GroupRole ?? defaultM365GroupRole
                  )}
                  noneLabel={spNoneLabel(activeGuest.m365GroupRole ?? defaultM365GroupRole)}
                  action={activeGuest.spGroupAction ?? spActionOptions[0]}
                  groupName={activeGuest.spGroupName}
                  permissionLevel={activeGuest.spPermissionLevel}
                  siteGroups={siteGroups}
                  groupSections={groupSections}
                  loading={loadingContext}
                  disabled={submitting}
                  locked={lockSpGroupAction}
                  presetGroupName={presetSpGroupName}
                  actionOptions={spActionOptions}
                  nameValidationMessage={activeGuestSpGroupNameValidationMessage}
                  onActionChange={(a) =>
                    updateGuest(activeGuest.email, {
                      spGroupAction: a,
                      spGroupName: a === 'Preset' ? presetSpGroupName : undefined
                    })
                  }
                  onGroupNameChange={(n) => updateGuest(activeGuest.email, { spGroupName: n })}
                  onPermissionLevelChange={(l) =>
                    updateGuest(activeGuest.email, { spPermissionLevel: l })
                  }
                />
              )}
              {showAccessPreview && (
                <AccessPreviewPanel
                  role={activeGuest.m365GroupRole ?? defaultM365GroupRole}
                  spGroupAction={activeGuest.spGroupAction ?? 'None'}
                  spGroupName={activeGuest.spGroupName}
                  spPermissionLevel={activeGuest.spPermissionLevel}
                  isGroupConnected={isGroupConnected}
                  spGroupHasSiteAccess={groupHasSiteAccess(activeGuest.spGroupName)}
                />
              )}
            </>
          )}

          {!perGuestRole && (
            <>
              {showM365GroupRoleSection && (
                <M365GroupRoleSection
                  role={sharedM365GroupRole}
                  onChange={setSharedM365GroupRole}
                  disabled={submitting}
                  locked={lockM365GroupRole}
                />
              )}
              {showSPGroupSection && (
                <SPGroupSection
                  description={spSectionDescription(sharedM365GroupRole)}
                  noneLabel={spNoneLabel(sharedM365GroupRole)}
                  action={sharedSpGroupAction}
                  groupName={sharedSpGroupName}
                  permissionLevel={sharedSpPermissionLevel}
                  siteGroups={siteGroups}
                  groupSections={groupSections}
                  loading={loadingContext}
                  disabled={submitting}
                  locked={lockSpGroupAction}
                  presetGroupName={presetSpGroupName}
                  actionOptions={spActionOptions}
                  nameValidationMessage={sharedSpGroupNameValidationMessage}
                  onActionChange={setSharedSpGroupAction}
                  onGroupNameChange={setSharedSpGroupName}
                  onPermissionLevelChange={setSharedSpPermissionLevel}
                />
              )}
              {showAccessPreview && (
                <AccessPreviewPanel
                  role={sharedM365GroupRole}
                  spGroupAction={sharedSpGroupAction}
                  spGroupName={sharedSpGroupName}
                  spPermissionLevel={sharedSpPermissionLevel}
                  isGroupConnected={isGroupConnected}
                  spGroupHasSiteAccess={groupHasSiteAccess(sharedSpGroupName)}
                />
              )}
            </>
          )}
        </div>
      </DrawerBody>

      <DrawerFooter>
        <div className={styles.footer}>
          <Button appearance='secondary' onClick={cancel} disabled={submitting}>
            {strings.CancelButton}
          </Button>
          <Button
            appearance='primary'
            onClick={() => {
              void submit()
            }}
            disabled={submitDisabled}
            icon={submitting ? <Spinner size='tiny' /> : undefined}>
            {strings.SendInvitationsButton}
          </Button>
        </div>
      </DrawerFooter>
    </OverlayDrawer>
  )
}
