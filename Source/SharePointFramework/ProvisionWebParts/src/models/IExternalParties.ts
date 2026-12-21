/**
 * Models for the Samarbeidsparter (external parties) web part.
 *
 * A party is a SharePoint group on the project site whose description starts
 * with the party marker (see services/parties/partyMarker.ts). Access is read
 * from SharePoint every time: libraries and first-level folders only.
 */

/** SharePoint RoleTypeKind values used by the web part. */
export enum RoleKind {
  None = 0,
  Guest = 1,
  Reader = 2,
  Contributor = 3,
  WebDesigner = 4,
  Administrator = 5,
  Editor = 6
}

/**
 * An access level an owner can grant a party. `Contributor` and `Reader` are
 * the built-in roles (Bidra and Lese, found by type, so the language of the
 * site does not matter). Any other value is the name of a role definition on
 * the site, e.g. «Ekstern Bidra».
 */
export type PartyRole = string

/** The built-in roles, by key. */
export const BUILTIN_PARTY_ROLES = ['Contributor', 'Reader'] as const

export interface IPartyType {
  key: string
  label: string
  /** Title of the party's own library. `{name}` is replaced with the party name. */
  libraryTitle: string
  /** URL name of the party's own library. `{code}` is replaced with the party code. */
  libraryUrl: string
  folders: string[]
  /** Role on the party's own library: a built-in key or the name of a role definition. */
  ownLibraryRole: PartyRole
  /**
   * Whether «Opprett eget bibliotek» is ticked when an owner starts «Ny part»
   * with this type. Missing means ticked, as before the setting existed.
   */
  ownLibraryDefault?: boolean
  /**
   * Libraries (URL name or title) where a new party of this type gets Read,
   * for example SitePages so the party reaches the home page. Not shown in
   * the access tree.
   */
  readLibraries?: string[]
  /** Icon (emoji) suggested for new parties of this type. */
  icon?: string
}

export interface IParty {
  id: number
  /** Full SharePoint group title, e.g. "Kaiprosjekt – Leverandør A". */
  title: string
  /** Group title without the group prefix, e.g. "Leverandør A". */
  name: string
  /** Party type label from the marker, e.g. "Leverandør". Empty for the external project manager. */
  type: string
  /** Icon (emoji) from the marker. Shown in front of the name and in the menu link. */
  icon?: string
  memberCount: number
  isExternalProjectManager: boolean
}

/** `web` is the site itself: access there applies to everything that inherits from it. */
export type AccessTargetKind = 'web' | 'library' | 'folder'

export interface IAccessTarget {
  /** Server-relative URL of the library root folder or the folder. Unique key. */
  key: string
  kind: AccessTargetKind
  listId: string
  listTitle: string
  /** Server-relative URL of the library root folder. */
  listUrl: string
  /** List item id of the folder. Only for folders. */
  itemId?: number
  /** Display name, e.g. "Dokumenter" or "Dokumenter / 01 Tegninger". */
  title: string
  /** Folder name. Only for folders. */
  name?: string
  hasUniqueRoleAssignments: boolean
  /** True for libraries in protectedLibraries and their folders. */
  isProtected: boolean
  /** Key of the parent library. Only for folders. */
  parentKey?: string
}

export interface IRoleAssignment {
  principalId: number
  principalTitle: string
  /** 8 = SharePoint group, 1 = user. */
  principalType: number
  roles: { name: string; kind: RoleKind }[]
}

export interface IAccessSnapshot {
  targets: IAccessTarget[]
  /** Role assignments per target key. Only targets with unique role assignments have entries. */
  assignments: Record<string, IRoleAssignment[]>
  /** Role assignments on the web (site level). */
  webAssignments: IRoleAssignment[]
}

/** The access a principal has on one target, from a direct role assignment. */
export interface IPrincipalAccess {
  target: IAccessTarget
  /** `Contributor` or `Reader` for the built-in roles, otherwise the role's name. */
  role: PartyRole
  kind: RoleKind
  /** The role's name as SharePoint shows it, e.g. «Bidra» or «Ekstern Bidra». */
  roleName: string
}
