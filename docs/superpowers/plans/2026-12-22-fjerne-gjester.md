# Fjerne gjester: implementasjonsplan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eiere kan fjerne en gjest fra en gruppe, fra hele området, eller fra virksomheten med kontoen.

**Architecture:** Webdelen `InviteGuests` skriver et element i den nye listen `Guest Removals`. Logic Appen `ProcessGuestRemoval` leser gruppene til gjesten i Entra ID og starter runbooken `RemoveGuestFromSite`. Runbooken kontrollerer, fjerner og leser tilbake. Logic Appen sletter kontoen bare når runbooken svarer at den kan slettes.

**Tech Stack:** SPFx 1.23, React 17, Fluent UI 9, PnPjs 4, Jest, PowerShell 7.4, PnP.PowerShell 3.2 (kjører i Azure Automation, installeres ikke lokalt), Pester 5.7.1, Logic Apps (ARM), Bicep.

**Spec:** [2026-12-22-fjerne-gjester-design.md](../specs/2026-12-22-fjerne-gjester-design.md)

## Global Constraints

- Repoet er offentlig: ingen kundenavn, tenantnavn, priser eller timer i kode, commits eller dokumentasjon.
- `EnableGuestRemoval` og `EnableGuestAccountDeletion` er `false` som standard, og runbooken håndhever begge. `Account` krever at begge er `true`.
- Ingen nye Graph- eller SharePoint-tillatelser.
- Bare gjester (`userType` = `Guest`) kan fjernes. Feil og usikkerhet betyr alltid: behold gjestegruppen, og ikke slett kontoen.
- Fjerning skrives aldri til `Guest Requests`.
- Ny tekst i webdelen står i både `nb-no.js`, `en-us.js` og `mystrings.d.ts`. Norsk er hovedspråket.
- Dokumentasjonen er på norsk. Kommentarer og logglinjer i kode er på engelsk, som i dag.
- Nye statiske tester får ID `STAT-GUEST-08` og oppover, med en rad i `Tests/Integration/Catalog.psd1`.

## Kommandoer

- Webdel, fra `Source/SharePointFramework/ProvisionWebParts`: `npm test`, `npm run lint:check`, `npm run build`.
- Statiske tester, fra roten: `pwsh ./Tests/Integration/Invoke-BpIntegrationTests.ps1 -Tag Static`.
- Syntaks: `pwsh .github/scripts/check-syntax.ps1` (se skriptet for parametere).

## Review Focus

1. Gjesten er invitert på nytt etter en fjerning: skal vises som gjest igjen, og en gammel fjerning skal ikke skjule dem (oppgave 6).
2. Områdeadressen har ulik bokstavstørrelse eller skråstrek til slutt i to forespørsler: regnes som samme område, ikke som «et annet område» (oppgave 2 og 6).
3. En fjerning kjøres to ganger, eller gjesten er alt borte: resultatet er `Removed`, ikke feil (oppgave 2).
4. Et annet område i `Guest Requests` er slettet eller kan ikke leses: gjestegruppen beholdes og kontoen slettes ikke, men fjerningen fra dette området fullføres (oppgave 3).
5. Backend er ikke oppgradert, eller listen mangler: webdelen viser invitasjonene som før, uten feilmelding og uten fjerning (oppgave 7).

## Filer

| Fil | Ansvar |
|---|---|
| `Source/Diagnostics/Test-GuestRemoval.ps1` | Engangsskript for de to prøvene i tenant |
| `Source/Runbooks/AddGuestToSite.ps1` | Eierkontrollen flyttes til funksjoner, uten endret oppførsel |
| `Source/Runbooks/RemoveGuestFromSite.ps1` | Kontroll, fjerning og tilbakelesing |
| `Source/ARMTemplates/LogicApps/processguestremoval.json` | Ny Logic App |
| `Source/ARMTemplates/runbooks.bicep` | Nytt runbook-skall |
| `Source/Templates/Objects/Lists/Guest Removals.xml` | Ny liste |
| `Source/Templates/Objects/Lists/Provisioning Request Settings.xml` | To nye innstillinger |
| `Source/Scripts/deploy.ps1`, `Test-Installation.ps1` | Installasjon, oppgradering og kontroll |
| `src/models/IGuestRemoval.ts`, `src/services/GuestRemovalService.ts`, `src/services/GuestAccessService.ts` | Typer, liste og lesing av gjester |
| `src/components/InviteGuests/GuestAccess/*` | Visning, dialog og historikk |
| `Tests/Integration/Static/GuestRemovals.Tests.ps1`, `Fakes/RemoveGuestFromSite.Scenarios.ps1` | Statiske tester |

---

### Task 1: Prøve i tenant

**Files:** Create `Source/Diagnostics/Test-GuestRemoval.ps1`. Modify `Source/Diagnostics/README.md` (rad i tabellen).

**Interfaces:** Produces svar på to spørsmål: stopper `Remove-PnPUser` delingslenker, og hvilke gjester i Microsoft 365-gruppen står i `siteusers`?

- [ ] **Step 1:** Lag skriptet med parameterne `-SiteUrl`, `-GuestUpn` og `-Remove` (switch). Uten `-Remove` leser det bare. Det skriver ut: gjestens rad i `siteusers`, alle SharePoint-grupper gjesten er i (også `SharingLinks.*`), direkte rolletildelinger på området, og hvilke gjester i Microsoft 365-gruppen som mangler i `siteusers`. Med `-Remove` tar det gjesten ut av hver `SharingLinks.*`-gruppe, kjører `Remove-PnPUser`, og skriver ut det samme på nytt.
- [ ] **Step 2:** Kjør syntakssjekken. Forventet: ingen feil.
- [ ] **Step 3: Må gjøres av et menneske i en testtenant.** Kjør med `Invoke-DiagnosticRunbook.ps1`. Forberedelse: én fil delt med en lenke gjesten har åpnet, og én fil med en lenke gjesten ikke har åpnet. Etterpå prøver gjesten begge i et privat nettleservindu. Skriv resultatet inn i designet under «Må prøves i en tenant før bygging».
- [ ] **Step 4:** Stopper ikke den uåpnede lenken, føyes begrensningen til i designet og i dialogteksten i oppgave 7: «Delingslenker gjesten ikke har åpnet, må fjernes for seg.» Virker heller ikke den åpnede, stopp og avklar før oppgave 2.
- [ ] **Step 5:** Commit: `Diagnose: prøv fjerning av gjester i en tenant`.

Oppgave 2–8 kan bygges før svaret foreligger, men skal ikke utgis før det.

### Task 2: Runbook for gruppe og område

**Files:** Create `Source/Runbooks/RemoveGuestFromSite.ps1`, `Tests/Integration/Static/GuestRemovals.Tests.ps1`, `Tests/Integration/Static/Fakes/RemoveGuestFromSite.Scenarios.ps1`. Modify `Source/Runbooks/AddGuestToSite.ps1`, `Tests/Integration/Catalog.psd1`.

**Interfaces:**
- Funksjoner som er like i begge runbookene: `ConvertTo-Text($value)`, `Get-EntraUserId([string]$loginName)`, `Get-AuthorObjectId`, `Test-AuthorInEntraGroup([string]$groupId, [bool]$asOwner)`, `Test-PrincipalIsAuthor([string]$principalLogin)`, og den nye `Get-SiteOwnerReason([guid]$groupId)` som returnerer årsaken som tekst, eller `$null`. Den leser området den aktive tilkoblingen peker på.
- Parametere, alle `[string]`: `siteUrl`, `guestUserId`, `scope`, `spGroupName`, `requestsSiteUrl`, `guestRemovalsListId`, `guestRequestsListId`, `requestItemId`, `guestEntraGroup`, `guestGroupsBase64`.
- Siste utdatalinje: `##RESULT##` og JSON `{ status, message, remaining, guestId, deleteAccount }`. `status` er `Removed` eller `PartiallyRemoved`, `remaining` er en liste med tekst, `deleteAccount` er boolsk.
- `guestGroupsBase64` er base64 av JSON `{ complete: bool, groups: [{ id, displayName, groupTypes }] }`. Base64 brukes fordi Azure Automation gjør JSON-tekst om til et objekt. Tom verdi betyr ukjent.

- [ ] **Step 1:** Flytt eierkontrollen i `AddGuestToSite.ps1` til `Get-SiteOwnerReason`. Kjør de statiske testene. Forventet: `STAT-GUEST-01` til `-07` består uendret. Commit: `AddGuestToSite: eierkontrollen er en egen funksjon`.
- [ ] **Step 2:** Lag scenariofilen etter mønsteret i `AddGuestToSite.Scenarios.ps1`. Den falske tenanten trenger i tillegg: innstillingene, `GuestUserType`, gruppene gjesten er i, direkte tilganger, `Guest Requests`-rader og flere områder, valgt med `Connect-PnPOnline`. Hver fjerning legges i `$global:S.Removed`: `sp:<gruppe>`, `m365:<id>`, `user:<område>`, `entra:<id>`.
- [ ] **Step 3:** Skriv scenariene, som skal feile fordi runbooken mangler.

  `STAT-GUEST-08`, avvises uten at noe fjernes:

  | Scenario | Feilen inneholder |
  |---|---|
  | `EnableGuestRemoval` er `false`, tom eller mangler | `not turned on` |
  | Den som opprettet elementet, eier ikke området | `Only owners of the site` |
  | Elementet er endret (hvert av feltene område, gjest, omfang, gruppe) | `was changed after it was submitted` |
  | `userType` = `Member`, eller tom | `is not a guest` |
  | OneDrive, administrasjonssenteret, app-katalog, bestillingsområdet | samme tekster som `STAT-GUEST-03`, med `cannot be removed from` |
  | Ukjent omfang, `Account` før oppgave 3 | `Unknown scope` |
  | `SPGroup` med tomt navn, eller `SharingLinks.*` / `Limited Access System Group*` | `spGroupName` |

  `STAT-GUEST-09`, fjernes:

  | Scenario | `Removed` | Resultat |
  |---|---|---|
  | `SPGroup` «Readers X», gjesten er også i «B Members» | `sp:Readers X` | `Removed`, meldingen nevner «B Members» |
  | `SPGroup`, gjesten er ikke i gruppen | tom | `Removed` |
  | `M365Group` | `m365:<id>` | `Removed` |
  | `M365Group` på område uten gruppe | avvises | `not connected to a Microsoft 365 group` |
  | `Site` med M365-gruppe, to grupper og en `SharingLinks`-gruppe | `m365:<id>`, `sp:SharingLinks…`, `user:B` | `Removed` |
  | `Site`, gjesten finnes ikke på området lenger | tom | `Removed` |
  | `Site`, tilbakelesingen finner fortsatt gjesten | `user:B` | `PartiallyRemoved`, `remaining` nevner det |
  | `Site`, gjesten er i en annen Entra-gruppe med tilgang til området | `user:B` | `PartiallyRemoved`, `remaining` har gruppenavnet |

- [ ] **Step 4:** `STAT-GUEST-10`: les begge runbookene med `Parser::ParseFile` og sammenlign teksten i de seks felles funksjonene. Forventet: lik. Runbookene har bare lov til å skille seg i resten av filen.
- [ ] **Step 5:** Kjør. Forventet: 08–10 feiler, resten består.
- [ ] **Step 6:** Skriv runbooken. Rekkefølge: parameterkontroll, innstilling, element, målområde, eier, gjest, fjerning, tilbakelesing, resultat. Gjesten slås opp med `v1.0/users/{escaped}?$select=id,userType,mail,userPrincipalName`. For `Site`: Microsoft 365-gruppen først, så `SharingLinks.*`-gruppene, så `Remove-PnPUser`. Feiler ett ledd, fortsetter resten, og feilen havner i `remaining`.
- [ ] **Step 7:** Legg radene i `Catalog.psd1`, og kjør. Forventet: alle består.
- [ ] **Step 8:** Commit: `Ny runbook: RemoveGuestFromSite fjerner gjester fra gruppe og område`.

### Task 3: Gjestegruppen og sletting av konto

**Files:** Modify `RemoveGuestFromSite.ps1`, scenariofilen, `GuestRemovals.Tests.ps1`, `Catalog.psd1`.

**Interfaces:** Produces `Get-OtherGuestSites` → `@{ Complete = [bool]; Sites = @(@{ Url; Owned = [bool]; HasAccess = [bool] }) }`, og `Get-OtherGuestGroups` → grupper unntatt områdets egen og `guestEntraGroup`.

Regler:
- Andre områder er rader i `Guest Requests` med samme `GuestId` og status `Invited`. Adressen sammenlignes uten hensyn til bokstavstørrelse og avsluttende `/`. Tilgangen sjekkes på hvert område.
- `GuestId` er uten verdi på gamle rader. De regnes med når `Title` er lik gjestens e-postadresse.
- Kan listen, et område eller gruppene ikke leses, er `Complete` = `false`.
- `guestEntraGroup` slås opp som i `AddGuestToSite` (ID eller entydig navn).

- [ ] **Step 1:** Scenarier for `STAT-GUEST-11` (gjestegruppen, omfang `Site`):

  | Scenario | Gjestegruppen |
  |---|---|
  | Ingen andre områder | fjernes |
  | Har tilgang til område C | beholdes, meldingen nevner fellestilgangen |
  | Rad for område C, men ikke lenger tilgang der | fjernes |
  | Rad for samme område med annen bokstavstørrelse og `/` | fjernes |
  | Medlem av en annen Microsoft 365-gruppe | beholdes |
  | Område C kan ikke leses, `guestGroupsBase64` er tom, eller `complete` er `false` | beholdes |
  | Omfang `SPGroup` eller `M365Group` | røres ikke |
  | `guestEntraGroup` er ikke satt | ingen feil |

- [ ] **Step 2:** Scenarier for `STAT-GUEST-12` (omfang `Account`). `deleteAccount` er `true` bare i de to første. I de andre fjernes gjesten bare fra området forespørselen gjelder, resultatet er `PartiallyRemoved`, og meldingen ber eieren kontakte administrator:

  | Scenario | `deleteAccount` |
  |---|---|
  | Ingen andre områder, kontoen er opprettet av Bestillingsportalen | `true` |
  | Eieren eier også område C og de andre gruppene; gjesten fjernes fra alle | `true` |
  | Eieren eier ikke C, eller C kan ikke leses | `false` |
  | Eieren eier ikke en annen Microsoft 365-gruppe | `false` |
  | Gjesten er i en annen sikkerhetsgruppe | `false` |
  | Ingen rad har verdi i `InviteRedeemUrl` | `false` |
  | Gruppelisten er ukjent eller ufullstendig | `false` |
  | Fjerning fra et av områdene feiler | `false` |

  I tillegg: `EnableGuestAccountDeletion` = `false` avviser forespørselen med `not turned on`, og ingenting fjernes.
- [ ] **Step 3:** Kjør. Forventet: 11 og 12 feiler.
- [ ] **Step 4:** Skriv reglene. Alle kontrollene for `Account` er ferdige før noe fjernes.
- [ ] **Step 5:** Kjør. Forventet: alle består. Commit: `RemoveGuestFromSite: gjestegruppen og sletting av konto`.

### Task 4: Liste og innstillinger

**Files:** Create `Source/Templates/Objects/Lists/Guest Removals.xml`. Modify `Provisioning Request Settings.xml`, `Tests/Integration/Static/GuestRemovals.Tests.ps1`, `Catalog.psd1`.

**Interfaces:** Produces listen `Guest Removals` (`Lists/GuestRemovals`) med: `Title` (e-post eller navn), `GuestUserId` (Text, objekt-ID eller UPN), `GuestName` (Text), `SiteUrl` (Text), `SiteTitle` (Text), `RemovalScope` (Choice: `SPGroup`, `M365Group`, `Site`, `Account`), `SPGroupName` (Text), `Status` (Choice, standard `Pending`: `Pending`, `Removed`, `PartiallyRemoved`, `Failed`), `ResultMessage` (Note).

- [ ] **Step 1:** Test `STAT-GUEST-13`: listen har nøyaktig disse feltene og valgene, `EnableVersioning="true"`, `OnQuickLaunch="true"` og unike felt-ID-er på tvers av `Guest Requests.xml`. Begge innstillingene finnes med verdien `false`. Kjør, forventet feil.
- [ ] **Step 2:** Lag listen etter mønsteret i `Guest Requests.xml`, med nye GUID-er, og de to `DataRow`-ene med norsk beskrivelse. Beskrivelsen av `EnableGuestAccountDeletion` sier at kontoen kan gjenopprettes i 30 dager.
- [ ] **Step 3:** Kjør. Forventet: består, også `STAT-NAV-02`. Commit: `Ny liste Guest Removals og innstillinger for fjerning av gjester`.

### Task 5: Logic App og installasjon

**Files:** Create `Source/ARMTemplates/LogicApps/processguestremoval.json`. Modify `runbooks.bicep`, `deploy.ps1`, `Test-Installation.ps1`, `AssignPermissionsToManagedIdentity.ps1` (bare kommentarer hvis de lister runbookene), `GuestRemovals.Tests.ps1`, `Catalog.psd1`, `Tests/Integration/BP.TestKit.psm1` hvis den har en egen liste.

**Interfaces:** Consumes runbookparameterne og `##RESULT##` fra oppgave 2 og listen fra oppgave 4. Produces `EnsureGuestRemovalsPermissions` i `deploy.ps1` og `CheckGuestRemovalsPermissions` i `Test-Installation.ps1`.

Logic Appen `ProcessGuestRemoval`:
1. Trigger: nye elementer i `Guest Removals` med `Status` = `Pending`, hvert minutt.
2. `Get_guest_groups`: `GET /users/{encodeUriComponent(GuestUserId)}/memberOf?$select=id,displayName,groupTypes&$top=999` med managed identity. `complete` er `false` når kallet feiler eller svaret har `@odata.nextLink`. En feil her stopper ikke kjøringen.
3. `Remove_Guest_From_Site`: runbooken, med `wait` = `true`. Annen jobbstatus enn `Completed` gir `Failed` med unntaket i `ResultMessage`.
4. Les `##RESULT##` fra jobbens utdata, slik `ProcessGuestRequest` gjør.
5. `Delete_guest_account`: `DELETE /users/{guestId}`, bare når `deleteAccount` er `true`. ID-en kommer fra runbooken, aldri fra elementet. Feiler kallet, blir status `PartiallyRemoved`. 404 regnes som slettet.
6. Skriv `Status` og `ResultMessage`. `Catch` gir `Failed`.

- [ ] **Step 1:** Test `STAT-GUEST-14` på Logic Appen: `Delete_guest_account` ligger under betingelsen på `deleteAccount`, bruker `guestId` fra runbooksvaret og ikke `triggerBody()`, og triggeren leser `guestRemovalsListId`. Runbookparameterne er de samme som i `param`-blokken.
- [ ] **Step 2:** Test `STAT-GUEST-15`: `RemoveGuestFromSite` står i `runbooks.bicep`, i begge løkkene i `deploy.ps1` og i `$repoRunbooks`. `ProcessGuestRemoval` står i `DeployLogicApps` og `$expectedLogicApps`. `EnsureGuestRemovalsPermissions` kalles både når områdetrinnet kjører og når det hoppes over, som i `STAT-GUEST-07`. Kjør, forventet feil.
- [ ] **Step 3:** Lag Logic Appen og bicep-ressursen.
- [ ] **Step 4:** Skriv `EnsureGuestRemovalsPermissions`: bryt arven med kopi av tilgangene, og la hver gruppe eller bruker med Bidra på `Guest Requests` (også bestillergruppen) få nivået «Legg til uten å endre» i stedet for Bidra på `Guest Removals`. Nivået er Lese pluss `AddListItems`, og lages når det mangler. Eiere og medlemmer av bestillingsområdet beholder sine tilganger. Kan kjøres flere ganger. En feil blir en advarsel, som i `EnsureGuestRequestsItemSecurity`.
- [ ] **Step 5:** Koble inn listen (`$guestRemovalsListName`, `$global:guestRemovalsListId`) alle steder `guestRequestsListId` settes, i `DeployLogicApps`, plan-linjen og runbookløkkene. Mangler listen fordi områdetrinnet er hoppet over, hoppes bare `ProcessGuestRemoval` over, med en `WARNING` om å kjøre en vanlig `-Upgrade`. Resten av oppgraderingen fortsetter.
- [ ] **Step 6:** Skriv `CheckGuestRemovalsPermissions`: `MISSING` når bestillergruppen kan endre eller slette elementer, `SKIPPED` når listen ikke finnes. Legg listen i `$expectedLists`.
- [ ] **Step 7:** Kjør de statiske testene og syntakssjekken. Forventet: alt består. Commit: `Installer og kontroller fjerning av gjester`.

### Task 6: Tjenester i webdelen

**Files:** Create `src/models/IGuestRemoval.ts`, `src/services/GuestRemovalService.ts`, `src/services/GuestAccessService.ts`, `src/services/guestRows.ts`, `src/services/guestRows.test.ts`. Modify `src/services/index.ts`, `src/models/index.ts`.

**Interfaces:**

```ts
export type GuestRemovalScope = 'SPGroup' | 'M365Group' | 'Site' | 'Account'
export type GuestRemovalStatus = 'Pending' | 'Removed' | 'PartiallyRemoved' | 'Failed'
export interface IGuestRemoval { Id: number; Title: string; GuestUserId: string; GuestName?: string
  SiteUrl: string; SiteTitle?: string; RemovalScope: GuestRemovalScope; SPGroupName?: string
  Status: GuestRemovalStatus; ResultMessage?: string; Created: string; Author?: { Title: string } }
export interface IGuestSiteUser { loginName: string; title: string; email: string; groups: string[] }
export interface IGuestRow { key: string; guestUserId: string; name: string; email: string; company?: string
  spGroups: string[]; inM365Group: boolean; hasSharedContent: boolean
  invited?: string; invitedBy?: string; latestRemoval?: IGuestRemoval }
export interface IGuestRemovalSettings { enabled: boolean; accountDeletionEnabled: boolean }

export const buildGuestRows: (users: IGuestSiteUser[], requests: IGuestRequest[], removals: IGuestRemoval[]) => IGuestRow[]
export const findOtherSites: (row: IGuestRow, siteUrl: string, requests: IGuestRequest[], removals: IGuestRemoval[]) => { title: string; url: string }[]

class GuestAccessService { constructor(sp: SPFI); getGuestUsers(): Promise<IGuestSiteUser[]> }
class GuestRemovalService { constructor(sp: SPFI, listTitle?: string)
  getSettings(): Promise<IGuestRemovalSettings>
  getForSite(siteUrl: string): Promise<IGuestRemoval[]>
  getForGuest(guestUserId: string, email: string): Promise<IGuestRemoval[]>
  create(row: IGuestRow, scope: GuestRemovalScope, siteUrl: string, siteTitle: string, spGroupName?: string): Promise<void> }
```

`GuestRequestService` får `getForGuest(email: string): Promise<IGuestRequest[]>`.

- [ ] **Step 1:** Tester for `buildGuestRows`:
  - bruker med `#ext#` i påloggingsnavnet blir med, intern bruker ikke
  - firma, «Invitert» og «Invitert av» kommer fra den nyeste forespørselen med `Invited`; `Failed` brukes ikke
  - bruker og forespørsel med samme e-post i ulik bokstavstørrelse blir én rad
  - gjest bare i `Guest Requests` vises, med `guestUserId` = `GuestId`
  - gjest med `Removed` (`Site` eller `Account`) nyere enn forespørselen vises ikke; er forespørselen nyere, vises gjesten uten den gamle fjerningen
  - fjerning med omfang `SPGroup` skjuler ikke gjesten
  - `SharingLinks.*` gir `hasSharedContent`, `Limited Access System Group*` utelates, og ingen av dem står i `spGroups`
  - `M365GroupRole` = `Member` gir `inM365Group`
- [ ] **Step 2:** Tester for `findOtherSites`: dette området utelates også med annen bokstavstørrelse og `/` til slutt, samme område gis én gang, og områder gjesten er fjernet fra etterpå, utelates.
- [ ] **Step 3:** Kjør `npm test`. Forventet: feiler på manglende modul.
- [ ] **Step 4:** Skriv modellene, `guestRows.ts` og tjenestene. `getSettings` leser `Provisioning Request Settings` uten cache, og gir `{ enabled: false, accountDeletionEnabled: false }` når noe feiler. `accountDeletionEnabled` er bare `true` når `enabled` også er det.
- [ ] **Step 5:** Kjør `npm test`. Forventet: består. Commit: `Webdel: les gjester og send fjerning`.

### Task 7: Visning og dialog

**Files:** Create `src/components/InviteGuests/GuestAccess/{index.ts,GuestAccess.tsx,GuestTable.tsx,RemoveGuestDialog.tsx,RemovalHistory.tsx,useGuestAccess.ts,removeChoices.ts,removeChoices.test.ts,GuestAccess.module.scss}`. Modify `InviteGuests.tsx`, `types.ts`, `src/webparts/inviteGuests/index.ts`, `src/loc/*`.

**Interfaces:** Consumes oppgave 6. Produces `getRemoveChoices(row: IGuestRow, settings: IGuestRemovalSettings): { scope: GuestRemovalScope; spGroupName?: string }[]` og `getRemovalState(row: IGuestRow): 'none' | 'pending' | 'partial' | 'failed'`. Webdelen får egenskapen `showGuestAccess: boolean`, standard `true`.

- [ ] **Step 1:** Tester:
  - `getRemoveChoices` gir én rad per SharePoint-gruppe, `M365Group` når `inM365Group`, alltid `Site`, og `Account` bare når sletting er på
  - `getRemovalState` gir `pending`, `partial` og `failed` fra `latestRemoval`, ellers `none`
  - `Site` er forhåndsvalgt når gjesten har høyst én gruppe
- [ ] **Step 2:** Kjør, forventet feil. Skriv `removeChoices.ts`, kjør på nytt, forventet bestått.
- [ ] **Step 3:** Lag tabellen med kolonnene i designet, dialogen med radioknapper og historikken «Fjernede gjester». Bruk Fluent UI 9 som i `InviteStatus`. Dialogtekstene:
  - Gruppe: «{navn} tas ut av {gruppe}, men beholder annen tilgang til området.» Er gjesten i flere, legges det til: «{navn} er fortsatt i {grupper}.»
  - Område: teksten i designet.
  - Virksomhet: «{navn} mister all tilgang i virksomheten, og kontoen slettes. En administrator kan gjenopprette den i 30 dager.» Så listen «Kjente områder {navn} også mister tilgangen til», og «Eier du ikke alle områdene, blir {navn} bare fjernet fra dette området. Kontakt da administrator.» Knappen er deaktivert til eieren har krysset av for «Jeg forstår at kontoen slettes».
  - Alle: «Det kan ta noen minutter.»
- [ ] **Step 4:** Koble inn i `InviteGuests.tsx` for eiere, når `showGuestAccess` og `settings.enabled` er `true`. Kan innstillingen eller listen ikke leses, vises ingenting nytt. Mens en fjerning er `pending`, er knappen **Fjern** deaktivert, og listen hentes på nytt hvert 30. sekund. Statusen leses også opp (`aria-live`). **Prøv igjen** vises for `failed` og for `partial`, men ikke når bare en administrator kan rydde. Runbooken avslutter da meldingen med «Kontakt administrator.», og webdelen ser etter den teksten.
- [ ] **Step 5:** Legg inn egenskapen «Vis gjester med tilgang» i egenskapspanelet, og alle tekster på begge språk.
- [ ] **Step 6:** Kjør `npm run lint:check` og `npm run build`. Forventet: ingen feil. Ta skjermbilder av tabellen og de tre valgene med testdata, og se etter avkuttet tekst og fokusrekkefølge.
- [ ] **Step 7:** Commit: `Gjesteinvitasjon: se og fjern gjester med tilgang`.

### Task 8: Dokumentasjon

**Files:** Modify `App-brukerveiledning.md`, `App-teknisk-referanse.md`, `Configuration-guide.md`, `Data-stores.md`, `Data-access-security.md`, `Teknisk-losningsbeskrivelse.md`, `Deployment-guide.md`, `Upgrade.md`, `CHANGELOG.md` (seksjonen «Uutgitt»), `Source/Diagnostics/README.md`.

- [ ] **Step 1:** Brukerveiledning: de tre valgene, hva som ikke fjernes, og hva «delvis fjernet» betyr.
- [ ] **Step 2:** Konfigurasjon og oppgradering: begge innstillingene, at de er av som standard, hvem som kan slette, og at sletting av kontoer bør avklares med dem som drifter Entra ID.
- [ ] **Step 3:** Sikkerhet: `Group.ReadWrite.All`, `User.ReadWrite.All` og `Directory.Read.All` brukes nå også til fjerning. Ingen nye tillatelser. Beskriv kontrollene og begrensningene i designet, også at kontoen slettes ut fra kjente områder.
- [ ] **Step 4:** Rett opptellinger som «Logic Apps (10 stk.)» og lister over runbooker. Søk: `grep -rn "AddGuestToSite" *.md`.
- [ ] **Step 5:** Kjør alle testene fra «Kommandoer». Commit: `Dokumenter fjerning av gjester`.

### Task 9: Test i tenant

- [ ] **Step 1: Må gjøres av et menneske i en testtenant.** Kjør `deploy.ps1 -Upgrade` to ganger. Forventet: ingen feil, og andre gang endres ingenting. Kjør `Test-Installation.ps1`. Forventet: de nye linjene er `OK`.
- [ ] **Step 2:** Gå gjennom «Tester som må bestå i tenant» i designet.
- [ ] **Step 3:** Test sletting: eier av alle områdene (kontoen slettes og kan gjenopprettes), eier av bare ett (kontoen blir stående), og en gjest som fantes før Bestillingsportalen (kontoen blir stående).
- [ ] **Step 4:** Test som bestiller: et element i `Guest Removals` kan legges til, men ikke endres eller slettes.
