import * as React from 'react'
import { Button, Field, MessageBar, MessageBarBody } from '@fluentui/react-components'
import * as strings from 'ProvisionWebPartsStrings'

import { buildSetIconOperations, type IOperation } from '../../services/parties'
import { format } from '../../utils/format'
import { useExternalPartiesContext } from './context'
import { IconPicker } from './IconPicker'
import { OperationProgress } from './OperationProgress'
import { DrawerShell } from './PartyDrawers'
import { useOperationRun } from './useOperationRun'

/**
 * «Endre ikon» for a party that exists: saves the icon in the group
 * description and updates the menu link to the party's own library, when the
 * party has one and the link is there.
 */
export const IconDrawer: React.FC<{ partyId: number }> = ({ partyId }) => {
  const { data, refresh, services, markNeedsRefresh, setDrawer } = useExternalPartiesContext()
  const row = data.rows.find((r) => r.party.id === partyId)
  // The icon the party had when the panel opened. The list is read again after saving.
  const initial = React.useRef(row?.party.icon || '')
  const [icon, setIcon] = React.useState(initial.current)
  const { run, start } = useOperationRun()
  const operations = React.useRef<IOperation[]>()
  if (!row) return null
  const { party } = row

  const runAndRefresh = async (): Promise<void> => {
    if (await start(operations.current, services.logger)) await refresh()
    else markNeedsRefresh()
  }
  const save = async (): Promise<void> => {
    operations.current = buildSetIconOperations(
      services.writer,
      { title: party.title, name: party.name, icon: initial.current },
      icon,
      row.ownLibrary?.target.key
    )
    await runAndRefresh()
  }

  let footer: React.ReactNode
  if (!run) {
    footer = (
      <Button
        appearance='primary'
        disabled={icon === initial.current}
        onClick={() => {
          void save()
        }}>
        {strings.Parties.Save}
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
  } else if (run.status === 'ok') {
    footer = (
      <Button appearance='primary' onClick={() => setDrawer({ kind: 'party', partyId })}>
        {strings.Parties.Back}
      </Button>
    )
  }

  return (
    <DrawerShell
      title={format(strings.Parties.IconTitle, party.name)}
      footer={footer}
      closeLabel={run ? strings.Parties.Close : strings.Parties.Cancel}
      focusKey={run?.status || 'edit'}>
      {run ? (
        <>
          {run.status === 'ok' && (
            <MessageBar intent='success'>
              <MessageBarBody>{strings.Parties.SavedMessage}</MessageBarBody>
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
        <Field label={strings.Parties.IconLabel} hint={strings.Parties.IconHint}>
          <IconPicker value={icon} extra={[initial.current]} onChange={setIcon} />
        </Field>
      )}
    </DrawerShell>
  )
}
