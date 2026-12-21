/* eslint-disable require-await */
import { type IAccessSnapshot, type IAccessTarget, RoleKind } from '../../models/IExternalParties'
import { builtinRoleKind } from './accessModel'
import { planAccessChanges, planEndParty } from './accessPlanner'
import { toLogItem } from './activityLogItem'
import { type IActivityLogEntry, runOperations } from './operationRunner'
import { DEFAULT_PART_TYPES } from './partyConfig'
import { defineNewParty } from './partyNaming'
import {
  buildAccessOperations,
  buildEndPartyOperations,
  buildNewPartyOperations,
  buildSetIconOperations,
  type INewPartyContext,
  type IPartiesWriter,
  type ISecurableRef,
  PartyOperationError
} from './partyOperations'

const EPL = 10
const PARTY = 20

/** In-memory SharePoint with the calls recorded. */
class FakeWriter implements IPartiesWriter {
  public calls: string[] = []
  public groups = new Map<string, { id: number; description: string }>()
  public libraries = new Map<string, { id: string; title: string; description: string }>()
  public folders = new Map<string, string[]>()
  public unique = new Set<string>()
  public roles = new Map<string, { kind: RoleKind; name: string }[]>()
  /** Custom role definitions on the site, besides the built-in ones. */
  public customRoles = ['Ekstern Bidra']
  public failOn?: string
  public links = new Set<string>()
  public navLinks = new Map<string, { id: number; title: string }>()
  /** Group id → owner. 'owners' is the site's owner group. */
  public owners = new Map<number, string>()

  private _key = (ref: ISecurableRef): string =>
    `${ref.listId}${ref.itemId ? `#${ref.itemId}` : ''}`
  private _call(name: string): void {
    this.calls.push(name)
    if (this.failOn === name) throw new Error(`Feil i ${name}`)
  }

  public async findGroup(title: string) {
    return this.groups.get(title)
  }
  public async createGroup(title: string, description: string) {
    this._call(`createGroup ${title}`)
    this.groups.set(title, { id: PARTY, description })
    this.owners.set(PARTY, 'owners')
    return PARTY
  }
  public async ensureGroupOwner(groupId: number) {
    if (this.owners.get(groupId) === 'owners') return false
    this._call(`owner ${groupId}`)
    this.owners.set(groupId, 'owners')
    return true
  }
  public async findLibrary(url: string) {
    return this.libraries.get(url)
  }
  /** Site libraries found by URL name or title, e.g. SitePages. */
  public siteLibraries: { id: string; title: string; urlName: string }[] = []
  public async findLibraryByName(name: string) {
    const value = name.toLowerCase()
    const l = this.siteLibraries.find(
      (s) => s.urlName.toLowerCase() === value || s.title.toLowerCase() === value
    )
    return l ? { id: l.id, title: l.title, serverRelativeUrl: `/sites/k/${l.urlName}` } : undefined
  }
  public async libraryTitleInUse(title: string, exceptUrl: string) {
    return Array.from(this.libraries.entries()).some(
      ([url, l]) => l.title === title && url !== exceptUrl
    )
  }
  public async createLibrary(urlName: string, title: string, description: string) {
    this._call(`createLibrary ${urlName}`)
    this.libraries.set(`/sites/k/${urlName}`, { id: urlName, title, description })
    return urlName
  }
  public async setLibraryTitle(listId: string, title: string) {
    this._call(`title ${listId}: ${title}`)
    this.libraries.forEach((l) => {
      if (l.id === listId) l.title = title
    })
  }
  public async ensureFolders(listId: string, names: string[]) {
    const have = this.folders.get(listId) || []
    const missing = names.filter((n) => !have.includes(n))
    if (missing.length) this._call(`ensureFolders ${missing.length}`)
    this.folders.set(listId, [...have, ...missing])
    return missing.length
  }
  public async hasUniqueRoleAssignments(ref: ISecurableRef) {
    return this.unique.has(this._key(ref))
  }
  public async breakInheritance(ref: ISecurableRef) {
    this._call(`break ${this._key(ref)}`)
    this.unique.add(this._key(ref))
  }
  public async getRoles(ref: ISecurableRef, principalId: number) {
    return this.roles.get(`${this._key(ref)}:${principalId}`) || []
  }
  public async addRole(ref: ISecurableRef, principalId: number, role: string) {
    const kind = builtinRoleKind(role)
    const name =
      kind !== undefined
        ? RoleKind[kind]
        : this.customRoles.find((r) => r.toLowerCase() === role.trim().toLowerCase())
    if (!name) throw new PartyOperationError('RoleMissing', role)
    this._call(`add ${this._key(ref)}:${principalId}:${name}`)
    const key = `${this._key(ref)}:${principalId}`
    this.roles.set(key, [...(this.roles.get(key) || []), { kind: kind ?? RoleKind.None, name }])
  }
  public async ensureRoleExists(role: string) {
    const known =
      builtinRoleKind(role) !== undefined ||
      this.customRoles.some((r) => r.toLowerCase() === role.trim().toLowerCase())
    if (!known) throw new PartyOperationError('RoleMissing', role)
  }
  public async removePrincipal(ref: ISecurableRef, principalId: number) {
    this._call(`remove ${this._key(ref)}:${principalId}`)
    this.roles.delete(`${this._key(ref)}:${principalId}`)
  }
  public async updateGroupDescription(groupId: number, description: string) {
    this._call(`describe ${groupId}: ${description}`)
    this.groups.forEach((group) => {
      if (group.id === groupId) group.description = description
    })
  }
  public async deleteGroup(groupId: number) {
    this._call(`deleteGroup ${groupId}`)
    this.groups.forEach((group, title) => {
      if (group.id === groupId) this.groups.delete(title)
    })
  }
  public async findNavigationLink(url: string) {
    return this.navLinks.get(url)
  }
  public async setNavigationLinkTitle(link: { id: number }, title: string) {
    this._call(`navTitle ${link.id}: ${title}`)
    this.navLinks.forEach((l) => {
      if (l.id === link.id) l.title = title
    })
  }
  public async ensureNavigationLink(heading: string, title: string) {
    if (this.links.has(`${heading}/${title}`)) return false
    this._call(`nav ${heading}/${title}`)
    this.links.add(`${heading}/${title}`)
    return true
  }
}

const definition = defineNewParty(
  {
    name: 'Leverandør A',
    type: {
      ...DEFAULT_PART_TYPES[1],
      folders: ['01 Grunnlag', '02 Korrespondanse', '03 Leveranser']
    },
    ownLibrary: true,
    code: 'AB'
  },
  'Kai',
  '/sites/k',
  '{sitename} – '
)

describe('buildNewPartyOperations', () => {
  it("gives the party Read on the type's readLibraries, breaking inheritance with copy first", async () => {
    const writer = new FakeWriter()
    writer.siteLibraries = [{ id: 'SP', title: 'Områdesider', urlName: 'SitePages' }]
    const ops = buildNewPartyOperations(
      writer,
      { ...definition, library: undefined },
      {
        readLibraries: ['SitePages']
      }
    )
    const first = await runOperations(ops)
    expect(first.ok).toBe(true)
    expect(first.states.map((s) => [s.label.action, s.status])).toEqual([
      ['check', 'done'],
      ['createGroup', 'done'],
      ['readAccess', 'done']
    ])
    expect(writer.calls).toEqual(['createGroup Kai – Leverandør A', 'break SP', 'add SP:20:Reader'])

    // A second run adds nothing: the party has a role there already.
    writer.calls = []
    const second = await runOperations(
      buildNewPartyOperations(
        writer,
        { ...definition, library: undefined },
        {
          readLibraries: ['SitePages']
        }
      )
    )
    expect(second.states[2].status).toBe('skipped')
    expect(writer.calls).toEqual([])
  })

  it('finds a read library by title and does not break inheritance that is already broken', async () => {
    const writer = new FakeWriter()
    writer.siteLibraries = [{ id: 'SP', title: 'Områdesider', urlName: 'SitePages' }]
    writer.unique.add('SP')
    const result = await runOperations(
      buildNewPartyOperations(
        writer,
        { ...definition, library: undefined },
        {
          readLibraries: ['Områdesider']
        }
      )
    )
    expect(result.ok).toBe(true)
    expect(writer.calls).toEqual(['createGroup Kai – Leverandør A', 'add SP:20:Reader'])
  })

  it('warns about a read library that does not exist, and goes on with the rest', async () => {
    const writer = new FakeWriter()
    writer.siteLibraries = [{ id: 'SP', title: 'Områdesider', urlName: 'SitePages' }]
    const result = await runOperations(
      buildNewPartyOperations(writer, definition, { readLibraries: ['Finnesikke', 'SitePages'] })
    )
    expect(result.ok).toBe(true)
    const missing = result.states.find((s) => s.id === 'read-Finnesikke')
    expect(missing).toEqual(
      expect.objectContaining({
        status: 'warning',
        errorCode: 'ReadLibraryMissing',
        error: 'Finnesikke'
      })
    )
    expect(result.states.find((s) => s.id === 'read-SitePages').status).toBe('done')
    expect(result.states.every((s) => s.status !== 'pending' && s.status !== 'failed')).toBe(true)
    expect(writer.calls).toContain('createLibrary LevAB')
  })

  it('stops before anything is created when the site has no owner group', async () => {
    const writer = new FakeWriter()
    const result = await runOperations(
      buildNewPartyOperations(writer, definition, { hasOwnerGroup: false })
    )
    expect(result.ok).toBe(false)
    expect(result.states[0]).toEqual(
      expect.objectContaining({ status: 'failed', errorCode: 'OwnerGroupMissing' })
    )
    expect(result.states.slice(1).every((s) => s.status === 'pending')).toBe(true)
    expect(writer.calls).toEqual([])

    const withOwner = await runOperations(
      buildNewPartyOperations(writer, definition, { hasOwnerGroup: true })
    )
    expect(withOwner.ok).toBe(true)
  })

  it('creates group, library, access and link, and does nothing on a second run', async () => {
    const writer = new FakeWriter()
    const context: INewPartyContext = {}
    const options = {
      externalProjectManager: { id: EPL, title: 'Kai – Ekstern prosjektleder' },
      navigationHeading: 'Dokumentsamhandling'
    }
    const first = await runOperations(buildNewPartyOperations(writer, definition, options, context))
    expect(first.ok).toBe(true)
    expect(writer.calls).toEqual([
      'createGroup Kai – Leverandør A',
      'createLibrary LevAB',
      'ensureFolders 3',
      'break LevAB',
      'add LevAB:20:Contributor',
      'add LevAB:10:Reader',
      'nav Dokumentsamhandling/Leverandør A (Leverandør)'
    ])
    expect(context).toEqual({ groupId: PARTY, listId: 'LevAB' })

    writer.calls = []
    const second = await runOperations(buildNewPartyOperations(writer, definition, options))
    expect(second.ok).toBe(true)
    expect(writer.calls).toEqual([])
    expect(second.states.map((s) => s.status)).toEqual([
      'done',
      'skipped',
      'skipped',
      'skipped',
      'skipped',
      'skipped',
      'skipped'
    ])
  })

  it('stops before creating anything when the names are taken by something else', async () => {
    const writer = new FakeWriter()
    writer.groups.set('Kai – Leverandør A', { id: 5, description: 'Vanlig gruppe' })
    const result = await runOperations(buildNewPartyOperations(writer, definition, {}))
    expect(result.ok).toBe(false)
    expect(result.states[0]).toEqual(expect.objectContaining({ status: 'failed' }))
    expect(result.states[1].status).toBe('pending')
    expect(writer.calls).toEqual([])

    const other = new FakeWriter()
    other.libraries.set('/sites/k/Annet', {
      id: 'x',
      title: definition.library.title,
      description: ''
    })
    const titleTaken = await runOperations(buildNewPartyOperations(other, definition, {}))
    expect(titleTaken.ok).toBe(false)
  })
})

describe('buildNewPartyOperations after a run that stopped', () => {
  const options = { navigationHeading: 'Dokumentsamhandling' }

  it('finishes a library left with the URL name as title, and the steps after it', async () => {
    const writer = new FakeWriter()
    writer.groups.set('Kai – Leverandør A', { id: PARTY, description: definition.groupDescription })
    writer.owners.set(PARTY, 'owners')
    // The page was closed between creating the library and renaming it.
    writer.libraries.set(definition.library.serverRelativeUrl, {
      id: 'LevAB',
      title: 'LevAB',
      description: definition.library.description
    })
    const result = await runOperations(buildNewPartyOperations(writer, definition, options))
    expect(result.ok).toBe(true)
    expect(writer.calls).toEqual([
      'title LevAB: Leverandør A (Leverandør)',
      'ensureFolders 3',
      'break LevAB',
      'add LevAB:20:Contributor',
      'nav Dokumentsamhandling/Leverandør A (Leverandør)'
    ])
    expect(result.states.map((s) => s.status)).toEqual([
      'done',
      'skipped',
      'done',
      'done',
      'done',
      'done'
    ])
  })

  it('keeps a title an owner has given the library', async () => {
    const writer = new FakeWriter()
    writer.groups.set('Kai – Leverandør A', { id: PARTY, description: definition.groupDescription })
    writer.owners.set(PARTY, 'owners')
    writer.libraries.set(definition.library.serverRelativeUrl, {
      id: 'LevAB',
      title: 'Leveranser fra A',
      description: definition.library.description
    })
    writer.folders.set('LevAB', definition.library.folders)
    await runOperations(buildNewPartyOperations(writer, definition, options))
    expect(writer.calls.filter((c) => c.startsWith('title'))).toEqual([])
  })

  it('makes the owner group the owner of a party group that has another owner', async () => {
    const writer = new FakeWriter()
    writer.groups.set('Kai – Leverandør A', { id: PARTY, description: definition.groupDescription })
    writer.owners.set(PARTY, 'creator')
    const noLibrary = defineNewParty(
      { name: 'Leverandør A', type: DEFAULT_PART_TYPES[1], ownLibrary: false, code: '' },
      'Kai',
      '/sites/k',
      '{sitename} – '
    )
    const result = await runOperations(buildNewPartyOperations(writer, noLibrary, {}))
    expect(result.ok).toBe(true)
    expect(writer.calls).toEqual([`owner ${PARTY}`])
    expect(result.states.map((s) => s.status)).toEqual(['done', 'done'])
  })
})

const target = (key: string, unique: boolean, itemId?: number): IAccessTarget => ({
  key,
  kind: itemId ? 'folder' : 'library',
  listId: itemId ? 'Docs' : key,
  listTitle: key,
  listUrl: key,
  itemId,
  title: key,
  hasUniqueRoleAssignments: unique,
  isProtected: false
})

describe('buildAccessOperations', () => {
  const snapshot: IAccessSnapshot = {
    targets: [target('Docs', false), target('Docs/01', false, 7), target('LevA', true)],
    assignments: {
      LevA: [
        {
          principalId: PARTY,
          principalTitle: 'P',
          principalType: 8,
          roles: [{ kind: RoleKind.Reader, name: 'Lese' }]
        }
      ]
    },
    webAssignments: []
  }

  it('runs the plan steps and writes log entries for work done', async () => {
    const writer = new FakeWriter()
    writer.unique.add('LevA')
    writer.roles.set(`LevA:${PARTY}`, [{ kind: RoleKind.Reader, name: 'Lese' }])
    const plan = planAccessChanges({
      snapshot,
      partyId: PARTY,
      externalProjectManagerId: EPL,
      desired: { 'Docs/01': 'Contributor', LevA: 'Contributor' }
    })
    const entries: IActivityLogEntry[] = []
    const progress: string[] = []
    const result = await runOperations(
      buildAccessOperations(
        writer,
        plan,
        { id: PARTY, title: 'Kai – Lev A' },
        { id: EPL, title: 'Kai – Ekstern prosjektleder' }
      ),
      {
        correlationId: 'c1',
        logger: {
          write: async (e) => {
            entries.push(e)
          }
        },
        onProgress: (s) => progress.push(s.map((x) => x.status[0]).join(''))
      }
    )
    expect(result.ok).toBe(true)
    expect(writer.calls).toEqual([
      'break Docs#7',
      'add Docs#7:20:Contributor',
      'add Docs#7:10:Reader',
      'remove LevA:20',
      'add LevA:20:Contributor'
    ])
    expect(entries.map((e) => [e.action, e.targetType, e.status])).toEqual([
      ['breakInheritance', 'Folder', 'Success'],
      ['addRole', 'Folder', 'Success'],
      ['ensureExternalProjectManager', 'Folder', 'Success'],
      ['changeRole', 'Library', 'Success']
    ])
    expect(entries[2].principal).toBe('Kai – Ekstern prosjektleder')
    expect(toLogItem(entries[3])).toEqual(
      expect.objectContaining({
        LogSource: 'Samarbeidsparter',
        LogPrincipal: 'Kai – Lev A',
        LogRole: 'Contributor',
        LogCorrelationId: 'c1'
      })
    )
    expect(progress[0]).toBe('rppp')
    expect(progress[progress.length - 1]).toBe('dddd')
  })

  it('stops at the first failure, logs it, and continues on a new run', async () => {
    const writer = new FakeWriter()
    writer.failOn = 'add Docs#7:20:Reader'
    const plan = planAccessChanges({
      snapshot,
      partyId: PARTY,
      desired: { 'Docs/01': 'Reader', LevA: 'Reader' }
    })
    const entries: IActivityLogEntry[] = []
    const failing = {
      write: async (e: IActivityLogEntry) => {
        entries.push(e)
        throw new Error('loggen feilet')
      }
    }
    const first = await runOperations(
      buildAccessOperations(writer, plan, { id: PARTY, title: 'P' }),
      {
        logger: failing
      }
    )
    expect(first.ok).toBe(false)
    expect(first.states.map((s) => s.status)).toEqual(['done', 'failed'])
    expect(first.states[1].error).toBe('Feil i add Docs#7:20:Reader')
    expect(entries.map((e) => e.status)).toEqual(['Success', 'Failed'])

    writer.failOn = undefined
    writer.calls = []
    const second = await runOperations(
      buildAccessOperations(writer, plan, { id: PARTY, title: 'P' })
    )
    expect(second.ok).toBe(true)
    expect(second.states.map((s) => s.status)).toEqual(['skipped', 'done'])
  })

  it('gives, changes and keeps a custom role by name', async () => {
    const writer = new FakeWriter()
    writer.unique.add('LevA')
    writer.roles.set(`LevA:${PARTY}`, [{ kind: RoleKind.Reader, name: 'Lese' }])
    const plan = planAccessChanges({
      snapshot,
      partyId: PARTY,
      desired: { 'Docs/01': 'Ekstern Bidra', LevA: 'Ekstern Bidra' }
    })
    const first = await runOperations(
      buildAccessOperations(writer, plan, { id: PARTY, title: 'P' })
    )
    expect(first.ok).toBe(true)
    expect(writer.calls).toEqual([
      'break Docs#7',
      'add Docs#7:20:Ekstern Bidra',
      'remove LevA:20',
      'add LevA:20:Ekstern Bidra'
    ])
    // A second run finds the role by name and does nothing.
    writer.calls = []
    const second = await runOperations(
      buildAccessOperations(writer, plan, { id: PARTY, title: 'P' })
    )
    expect(second.states.map((s) => s.status)).toEqual(['skipped', 'skipped', 'skipped'])
    expect(writer.calls).toEqual([])
  })

  it('fails with RoleMissing when the site has no role with the name, without a fallback', async () => {
    const writer = new FakeWriter()
    const plan = planAccessChanges({
      snapshot,
      partyId: PARTY,
      desired: { 'Docs/01': 'Ekstern Les' }
    })
    const result = await runOperations(
      buildAccessOperations(writer, plan, { id: PARTY, title: 'P' })
    )
    expect(result.ok).toBe(false)
    expect(result.states[1]).toMatchObject({
      status: 'failed',
      errorCode: 'RoleMissing',
      error: 'Ekstern Les'
    })
    expect(writer.calls.filter((c) => c.startsWith('add'))).toEqual([])
  })

  it('keeps the access a party has when a change to a missing role fails', async () => {
    const writer = new FakeWriter()
    writer.unique.add('LevA')
    writer.roles.set(`LevA:${PARTY}`, [{ kind: RoleKind.Reader, name: 'Lese' }])
    const plan = planAccessChanges({ snapshot, partyId: PARTY, desired: { LevA: 'Ekstern Les' } })
    const result = await runOperations(
      buildAccessOperations(writer, plan, { id: PARTY, title: 'P' })
    )
    expect(result.states[0]).toMatchObject({ status: 'failed', errorCode: 'RoleMissing' })
    expect(writer.calls).toEqual([])
    expect(writer.roles.get(`LevA:${PARTY}`)).toEqual([{ kind: RoleKind.Reader, name: 'Lese' }])
  })
})

describe('buildNewPartyOperations with a custom own library role', () => {
  it('gives the party the named role on its own library', async () => {
    const writer = new FakeWriter()
    const named = defineNewParty(
      {
        name: 'Sweco Norge',
        type: { ...DEFAULT_PART_TYPES[0], ownLibraryRole: 'Ekstern Bidra' },
        ownLibrary: true,
        code: 'SW'
      },
      'Kai',
      '/sites/k',
      '{sitename} – '
    )
    const result = await runOperations(buildNewPartyOperations(writer, named, {}))
    expect(result.ok).toBe(true)
    expect(writer.calls).toContain('add KonSW:20:Ekstern Bidra')
    const states = result.states.find((s) => s.id === 'library-role')
    expect(states?.label.role).toBe('Ekstern Bidra')
  })
})

describe('buildNewPartyOperations with an icon', () => {
  it('uses the title with the icon for the menu link only', async () => {
    const writer = new FakeWriter()
    const withIcon = defineNewParty(
      {
        name: 'Leverandør A',
        type: DEFAULT_PART_TYPES[1],
        ownLibrary: true,
        code: 'AB',
        icon: '🚚'
      },
      'Kai',
      '/sites/k',
      '{sitename} – '
    )
    const result = await runOperations(
      buildNewPartyOperations(writer, withIcon, { navigationHeading: 'Samarbeidsparter' })
    )
    expect(result.ok).toBe(true)
    expect(writer.calls).toContain('createLibrary LevAB')
    expect(writer.calls).toContain('nav Samarbeidsparter/🚚 Leverandør A (Leverandør)')
  })
})

describe('buildSetIconOperations', () => {
  const party = { title: 'Kai – Leverandør A', name: 'Leverandør A' }
  const url = '/sites/k/LevAB'
  const setup = (description: string, linkTitle?: string): FakeWriter => {
    const writer = new FakeWriter()
    writer.groups.set(party.title, { id: PARTY, description })
    if (linkTitle) writer.navLinks.set(url, { id: 7, title: linkTitle })
    return writer
  }

  it('sets the icon on the group and the menu link, and does nothing on a second run', async () => {
    const writer = setup('Samarbeidspart: Leverandør. Opprettet med Samarbeidsparter.', 'Lev A')
    const ops = (): ReturnType<typeof buildSetIconOperations> =>
      buildSetIconOperations(writer, party, '🚚', url)
    expect((await runOperations(ops())).ok).toBe(true)
    expect(writer.calls).toEqual([
      `describe ${PARTY}: Samarbeidspart: Leverandør. Ikon: 🚚. Opprettet med Samarbeidsparter.`,
      'navTitle 7: 🚚 Lev A'
    ])
    writer.calls = []
    const second = await runOperations(ops())
    expect(second.states.map((s) => s.status)).toEqual(['skipped', 'skipped'])
    expect(writer.calls).toEqual([])
  })

  it('changes and removes an icon, and keeps the rest of the link title', async () => {
    const writer = setup('Samarbeidspart: Leverandør. Ikon: 🚚. Opprettet.', '🚚 Lev A')
    await runOperations(buildSetIconOperations(writer, { ...party, icon: '🚚' }, '🟦', url))
    expect(writer.groups.get(party.title).description).toBe(
      'Samarbeidspart: Leverandør. Ikon: 🟦. Opprettet.'
    )
    expect(writer.navLinks.get(url).title).toBe('🟦 Lev A')
    await runOperations(buildSetIconOperations(writer, { ...party, icon: '🟦' }, '', url))
    expect(writer.groups.get(party.title).description).toBe(
      'Samarbeidspart: Leverandør. Opprettet.'
    )
    expect(writer.navLinks.get(url).title).toBe('Lev A')
  })

  it('skips the menu when the link is missing, and fails when the group is gone', async () => {
    const writer = setup('Samarbeidspart: Leverandør.')
    const result = await runOperations(buildSetIconOperations(writer, party, '🚚', url))
    expect(result.states.map((s) => s.status)).toEqual(['done', 'skipped'])
    const gone = await runOperations(buildSetIconOperations(new FakeWriter(), party, '🚚'))
    expect(gone.ok).toBe(false)
    expect(gone.states[0].errorCode).toBe('GroupMissing')
  })
})

describe('buildEndPartyOperations', () => {
  const title = 'Kai – Leverandør A'
  const party = { id: PARTY, title, name: 'Leverandør A' }
  const snapshot: IAccessSnapshot = {
    targets: [target('Docs', true), target('Docs/01', true, 7), target('LevA', true)],
    assignments: {
      Docs: [
        {
          principalId: PARTY,
          principalTitle: title,
          principalType: 8,
          roles: [{ kind: RoleKind.Reader, name: 'Lese' }]
        }
      ],
      'Docs/01': [
        {
          principalId: PARTY,
          principalTitle: title,
          principalType: 8,
          // A custom role, as Ekstern Bidra, is removed too.
          roles: [{ kind: RoleKind.None, name: 'Ekstern Bidra' }]
        }
      ],
      LevA: [
        {
          principalId: PARTY,
          principalTitle: title,
          principalType: 8,
          roles: [{ kind: RoleKind.Contributor, name: 'Bidra' }]
        },
        {
          principalId: EPL,
          principalTitle: 'EPL',
          principalType: 8,
          roles: [{ kind: RoleKind.Reader, name: 'Lese' }]
        }
      ]
    },
    webAssignments: []
  }
  const setup = (): FakeWriter => {
    const writer = new FakeWriter()
    writer.groups.set(title, { id: PARTY, description: 'Samarbeidspart: Leverandør.' })
    writer.roles.set(`Docs:${PARTY}`, [{ kind: RoleKind.Reader, name: 'Lese' }])
    writer.roles.set(`Docs#7:${PARTY}`, [{ kind: RoleKind.None, name: 'Ekstern Bidra' }])
    writer.roles.set(`LevA:${PARTY}`, [{ kind: RoleKind.Contributor, name: 'Bidra' }])
    writer.roles.set(`LevA:${EPL}`, [{ kind: RoleKind.Reader, name: 'Lese' }])
    return writer
  }

  it('removes every access, deletes the group last, and logs each step', async () => {
    const writer = setup()
    const entries: IActivityLogEntry[] = []
    const result = await runOperations(
      buildEndPartyOperations(writer, planEndParty(snapshot, PARTY), party, EPL),
      {
        logger: {
          write: async (e) => {
            entries.push(e)
          }
        }
      }
    )
    expect(result.ok).toBe(true)
    expect(writer.calls).toEqual([
      'remove Docs:20',
      'remove Docs#7:20',
      'remove LevA:20',
      `deleteGroup ${PARTY}`
    ])
    expect(writer.groups.has(title)).toBe(false)
    // The fixed role keeps its access on the party's library.
    expect(writer.roles.get(`LevA:${EPL}`)).toEqual([{ kind: RoleKind.Reader, name: 'Lese' }])
    expect(entries.map((e) => e.action)).toEqual([
      'removeRole',
      'removeRole',
      'removeRole',
      'deleteGroup'
    ])
    expect(entries[3]).toEqual(expect.objectContaining({ targetType: 'Group', principal: title }))
  })

  it('continues after a failure and skips what is done', async () => {
    const writer = setup()
    writer.failOn = `deleteGroup ${PARTY}`
    const ops = buildEndPartyOperations(writer, planEndParty(snapshot, PARTY), party, EPL)
    const first = await runOperations(ops)
    expect(first.ok).toBe(false)
    expect(first.states.map((s) => s.status)).toEqual(['done', 'done', 'done', 'done', 'failed'])

    writer.failOn = undefined
    writer.calls = []
    const second = await runOperations(ops)
    expect(second.ok).toBe(true)
    expect(second.states.map((s) => s.status)).toEqual([
      'done',
      'skipped',
      'skipped',
      'skipped',
      'done'
    ])
    expect(writer.calls).toEqual([`deleteGroup ${PARTY}`])
  })

  it('gives skipped when the group is already gone', async () => {
    const writer = setup()
    writer.groups.delete(title)
    writer.roles.clear()
    const result = await runOperations(
      buildEndPartyOperations(writer, planEndParty(snapshot, PARTY), party, EPL)
    )
    expect(result.ok).toBe(true)
    expect(result.states.map((s) => s.status)).toEqual([
      'skipped',
      'skipped',
      'skipped',
      'skipped',
      'skipped'
    ])
    expect(writer.calls).toEqual([])
  })

  it('never touches a plain group, another group with the title, or the fixed role', async () => {
    const plain = setup()
    plain.groups.set(title, { id: PARTY, description: 'Vanlig gruppe' })
    const r1 = await runOperations(
      buildEndPartyOperations(plain, planEndParty(snapshot, PARTY), party, EPL)
    )
    expect(r1.ok).toBe(false)
    expect(r1.states[0]).toEqual(
      expect.objectContaining({ status: 'failed', errorCode: 'NotAParty' })
    )
    expect(plain.calls).toEqual([])

    const other = setup()
    other.groups.set(title, { id: 99, description: 'Samarbeidspart: Leverandør.' })
    const r2 = await runOperations(
      buildEndPartyOperations(other, planEndParty(snapshot, PARTY), party, EPL)
    )
    expect(r2.states[0].errorCode).toBe('NotAParty')
    expect(other.calls).toEqual([])

    const epl = setup()
    const r3 = await runOperations(
      buildEndPartyOperations(epl, planEndParty(snapshot, EPL), { id: EPL, title: 'EPL' }, EPL)
    )
    expect(r3.states[0].errorCode).toBe('NotAParty')
    expect(epl.calls).toEqual([])
  })
})
