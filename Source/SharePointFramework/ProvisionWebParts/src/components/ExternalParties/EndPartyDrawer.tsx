import * as React from 'react'
import { Button, Checkbox, MessageBar, MessageBarBody, Text } from '@fluentui/react-components'
import * as strings from 'ProvisionWebPartsStrings'

import { buildEndPartyOperations, type IOperation, planEndParty } from '../../services/parties'
import { format } from '../../utils/format'
import { AccessPreview } from './AccessPreview'
import { membersText } from './accessText'
import { useExternalPartiesContext } from './context'
import { OperationProgress } from './OperationProgress'
import { DrawerShell } from './PartyDrawers'
import { ownLibraryTitle } from './partyRows'
import { useOperationRun } from './useOperationRun'
import styles from './ExternalParties.module.scss'

/**
 * «Avslutt part»: removes the party's role assignments on the site, the
 * libraries and the folders, and deletes the group. The party's own library
 * and its menu link are kept. The owner sees what will happen and confirms
 * before anything runs. The steps run one at a time and can be run again
 * after a failure.
 */
export const EndPartyDrawer: React.FC<{ partyId: number }> = ({ partyId }) => {
  const { data, config, refresh, services, markNeedsRefresh } = useExternalPartiesContext()
  // The row as it was when the panel opened. The overview is read again after the run,
  // and the party is gone from it then.
  const row = React.useRef(data.rows.find((r) => r.party.id === partyId)).current
  const [confirmed, setConfirmed] = React.useState(false)
  const { run, start } = useOperationRun()
  const operations = React.useRef<IOperation[]>()
  const plan = React.useMemo(() => planEndParty(data.snapshot, partyId), [])
  if (!row || row.party.isExternalProjectManager) return null
  const { party } = row
  const libraryTitle = row.ownLibrary?.target.title || ownLibraryTitle(party, config.partTypes)

  const runAndRefresh = async (): Promise<void> => {
    if (await start(operations.current, services.logger)) await refresh()
    else markNeedsRefresh()
  }
  const end = async (): Promise<void> => {
    operations.current = buildEndPartyOperations(
      services.writer,
      plan,
      { id: party.id, title: party.title, name: party.name },
      data.externalProjectManager?.id
    )
    await runAndRefresh()
  }

  let footer: React.ReactNode
  if (!run) {
    footer = (
      <Button
        appearance='primary'
        disabled={!confirmed}
        onClick={() => {
          void end()
        }}>
        {strings.Parties.EndParty}
      </Button>
    )
  } else if (run.status === 'failed') {
    footer = (
      <Button
        appearance='primary'
        onClick={() => {
          void runAndRefresh()
        }}>
        {strings.Parties.TryAgain}
      </Button>
    )
  }

  return (
    <DrawerShell
      title={format(strings.Parties.EndTitle, party.name)}
      footer={footer}
      closeLabel={run ? strings.Parties.Close : strings.Parties.Cancel}
      focusKey={run?.status || 'edit'}>
      {run ? (
        <>
          {run.status === 'ok' && (
            <MessageBar intent='success'>
              <MessageBarBody>{format(strings.Parties.EndedMessage, party.name)}</MessageBarBody>
            </MessageBar>
          )}
          {run.status === 'failed' && (
            <MessageBar intent='error'>
              <MessageBarBody>{strings.Parties.FailedMessage}</MessageBarBody>
            </MessageBar>
          )}
          <OperationProgress states={run.states} label={strings.Parties.StepStatus} />
        </>
      ) : (
        <>
          <Text>{format(strings.Parties.EndIntro, party.title)}</Text>
          <AccessPreview
            title={strings.Parties.EndPreviewTitle}
            changes={plan.changes}
            empty={strings.Parties.EndNoAccess}
          />
          <MessageBar intent='warning'>
            <MessageBarBody>
              <ul className={styles.endFacts}>
                <li>{format(strings.Parties.EndMembers, membersText(party.memberCount))}</li>
                <li>{format(strings.Parties.EndGroupDeleted, party.title)}</li>
                <li>{strings.Parties.EndFlowLibraries}</li>
              </ul>
            </MessageBarBody>
          </MessageBar>
          <MessageBar intent='info'>
            <MessageBarBody>
              {libraryTitle
                ? format(strings.Parties.EndKeepsLibrary, libraryTitle)
                : strings.Parties.EndKeepsLibraryGeneric}
            </MessageBarBody>
          </MessageBar>
          <Checkbox
            checked={confirmed}
            onChange={(_, d) => setConfirmed(!!d.checked)}
            label={strings.Parties.EndConfirm}
          />
        </>
      )}
    </DrawerShell>
  )
}
