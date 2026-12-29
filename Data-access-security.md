# Datatilgang og sikkerhet

Bestillingsportalen bruker **Microsoft Graph API** og **SharePoint REST API** for å provisjonere grupper, områder, team og Viva Engage-fellesskap.

Provisjoneringen utføres via en **user-assigned managed identity** som er koblet til alle Logic Apps og har de nødvendige app-rollene mot Microsoft Graph og SharePoint. Managed identity har ingen secret eller sertifikat som kan utløpe eller lekke – Entra ID utsteder tokens direkte til Azure-ressursen.

**Det finnes ingen unntak lenger.** Løsningen har ingen client secret, ingen Key Vault og ingen Entra ID-app-registrering i drift. Alt kjører på managed identity.

Også sensitivitetsmerker: `ConfigureSpace`-runbooken setter container-merket med Automation-kontoens managed identity via `Set-PnPTenantSite -SensitivityLabel`, som går gjennom SharePoints tenant-admin-API og propagerer merket til den koblede gruppen på tjenersiden. Microsoft Graph støtter fortsatt ikke `assignedLabels` på grupper med Application Permissions (re-verifisert august 2026 mot [group-update](https://learn.microsoft.com/en-us/graph/api/group-update); gjelder også `Group.ManageProtection.All`), men den begrensningen gjelder en annen vei enn den vi bruker. Runbooken leser alltid tilbake `assignedLabels` for å bekrefte at merket landet. Se [Sensitivitetsmerker](Sensitivity-labels.md).

> **Historikk og oppryddingskrav:** tidligere versjoner brukte en ROPC-flyt med en tjenestekonto uten MFA og en Entra ID-app med client secret, lagret i en dedikert Key Vault. I versjonene før 1.0 kjørte flyten som et scope i `ProcessProvisionRequest`, der `secureData` var feilplassert på Key Vault-kallet for passordet og manglet helt på URL-enkodingen, token-kallet og PATCH-en – tjenestekontoens passord, client secret og et levende delegert Graph-token var dermed lesbare i Logic App-ens kjørehistorikk ved hver merket bestilling.
>
> Har du kjørt en tidligere versjon med `enableSensitivity = true`: **roter tjenestekontoens passord** og **slett Entra ID-appen og Key Vault-en** etter oppgradering. Kjørehistorikk slettes ikke av en oppgradering. Se [Oppgraderingsveiledningen](Upgrade.md).

De delegerte API-tilkoblingene (SharePoint Online, Outlook, Office 365 Users, Teams) autoriseres interaktivt med tjenestekontoen – disse connectorene støtter ikke managed identity. Tjenestekontoen er også områdeeier og identiteten som poster velkomstmeldingen i Teams, men den har **ingen** krav om at MFA er avslått; det var utelukkende ROPC-flyten.

Den fullstendige listen over påkrevde API-tillatelser for Microsoft Graph og SharePoint-tenanten finner du nedenfor.

## API-tillatelser

### Managed identity (Logic Apps)

App-roller tildelt den user-assigned managed identityen:

#### Microsoft Graph

| API Permission | Type | Beskrivelse | Årsak |
|--|--|--|--|
| Directory.Read.All | Application | Lese katalogdata | Brukes til å lese gruppe-lifecycle-policyer (`GET /groupLifecyclePolicies`) under provisjoneringen. Dette er dokumentert minste tillatelse for endepunktet (`Group.Read.All` dekker det ikke). `ProcessGuestRemoval` bruker den til å lese hvilke grupper en gjest er med i, før gjesten fjernes (`GET /users/{id}/transitiveMemberOf`). |
| GroupSettings.ReadWrite.All | Application | Lese og skrive alle gruppeinnstillinger | Brukes til å deaktivere gjestedeling per gruppe (`Group.Unified.Guest`-innstillingen, `POST /groups/{id}/settings`) og lese gruppeinnstillinger for synkronisering. Erstatter tidligere `Directory.ReadWrite.All` (minste dokumenterte tillatelse for endepunktet). |
| Group.ReadWrite.All | Application | Lese og skrive alle grupper | Brukes til å opprette grupper/team og legge til/fjerne eiere og medlemmer. Eier-operasjonene (`/owners/$ref`) gjør denne til minste praktiske tillatelse. Dekker også oppdateringen av Teams-innstillinger på team fra mal eller kloning (`PATCH /teams/{id}`) når `DefaultTeamSettings` er satt. |
| InformationProtectionPolicy.Read.All | Application | Lese alle publiserte merker og merkepolicyer for en organisasjon. | Brukes til å synkronisere sensitivitetsmerker fra tenanten til en SharePoint-liste. |
| Sites.Read.All | Application | Lese elementer i alle områdesamlinger | Brukes av `CheckSiteExists` til å lese tenant-admin-områdets aggregerte områdeliste (sjekke om en URL er i bruk, inkl. papirkurv). Erstatter tidligere Graph `Sites.FullControl.All` — det finnes ingen Graph-site-skriving i løsningen. |
| TeamTemplates.Read.All | Application | Lese alle tilgjengelige Teams-maler | Brukes til å lese Teams-maler i tenanten og synkronisere dem til en SharePoint-liste. |
| Community.ReadWrite.All | Application | Lese og skrive alle Viva Engage-fellesskap. | Brukes til å opprette Viva Engage-fellesskap. |
| User.Invite.All | Application | Invitere gjestebrukere til organisasjonen | Brukes til å invitere gjestebrukere i Entra ID hvis forespurt. |
| User.ReadWrite.All | Application | Lese og skrive til alle brukeres fulle profiler | Brukes til å oppdatere profilfelter (navn/selskap) på inviterte gjestebrukere, og til å registrere bestilleren som gjestens **sponsor** (`POST /users/{id}/sponsors/$ref`). Sponsor er ren dokumentasjon av hvem som er ansvarlig for gjesten — den gir ingen rettigheter i seg selv. `ProcessGuestRemoval` bruker den til å slette gjestekontoer (`DELETE /users/{id}`), men bare når `EnableGuestAccountDeletion` er `true`. Se [Fjerning av gjester](#fjerning-av-gjester). |

> **Funksjonsbundne tillatelser:** Tre av tillatelsene er kun i bruk av valgfri funksjonalitet: `User.Invite.All` + `User.ReadWrite.All` (gjesteinvitasjon og sletting av gjestekontoer), `Community.ReadWrite.All` (Viva Engage-fellesskap) og `InformationProtectionPolicy.Read.All` (sensitivitetsmerke-synkronisering). Bruker ikke organisasjonen disse funksjonene, kan tillatelsene fjernes manuelt fra managed identityen i Entra-portalen — men merk at de tilhørende Logic Apps da må deaktiveres (`SyncLabels` kjører f.eks. ukentlig og vil feile uten `InformationProtectionPolicy.Read.All`), og at `deploy.ps1` tildeler hele settet på nytt ved neste kjøring/oppgradering.

#### SharePoint

| API Permission | Type | Beskrivelse | Årsak |
|--|--|--|--|
| Sites.FullControl.All | Application | Full kontroll over alle områder | Brukes til å opprette områdesamlinger (`POST /_api/SPSiteManager/create`), anvende site designs på nyopprettede områder og lese hub-områder. Kan ikke erstattes av `Sites.Selected`: målområdet finnes ikke før opprettelseskallet, så det er ingenting å gi en per-site-tillatelse på. |

### Systemtildelt managed identity (Azure Automation)

App-roller tildelt Automation-kontoens systemtildelte managed identity, som brukes av runbookene `ConfigureSpace`, `AddGuestToSite`, `RemoveGuestFromSite`, `GetSiteTemplates`, `CreateGroupWithLanguage` og `CustomerSpecific` (organisasjonens eget utvidelsespunkt) via PnP PowerShell `-ManagedIdentity`:

| API Permission | Type | Beskrivelse | Årsak |
|--|--|--|--|
| Group.ReadWrite.All (Microsoft Graph) | Application | Lese og skrive alle grupper | Brukes av runbookene til å endre gruppemedlemskap og -egenskaper. `CreateGroupWithLanguage` bruker den til å opprette kandidatgrupper, legge til medlemmer og slette bom permanent (`DELETE /groups/{id}` og `/directory/deletedItems/{id}`), se [Språk på gruppeområder](Group-site-language.md). `AddGuestToSite` bruker den til å kontrollere at den som opprettet en gjesteforespørsel, eier målområdet (eiere av M365-gruppen og medlemskap i Entra-grupper), til gjestemedlemskap i områdets M365-gruppe, og — når `guestEntraGroup`-parameteren er konfigurert — til å legge gjesten inn i den felles Entra-gjestegruppen (`POST /groups/{id}/members/$ref`). `RemoveGuestFromSite` bruker den til den samme eierkontrollen, og til å ta gjester ut av Microsoft 365-grupper og den felles gjestegruppen (`DELETE /groups/{id}/members/{id}/$ref` og `/groups/{id}/owners/{id}/$ref`). |
| User.Read.All (Microsoft Graph) | Application | Lese alle brukeres fulle profiler | Kreves av `AddGuestToSite` for å slå opp gjestebrukere på e-post før de legges til, og for å slå opp den som opprettet gjesteforespørselen. `RemoveGuestFromSite` bruker den til å slå opp den som ba om fjerningen, og til å kontrollere at brukeren er gjest. |
| Sites.FullControl.All (SharePoint) | Application | Full kontroll over alle områder | Brukes av `CreateGroupWithLanguage` til å lese språket på kandidatområdene og slette bom (`ClearGroupId`, `Tenant.RemoveSite` og tømming fra papirkurven med `Remove-PnPTenantDeletedSite`), og av `ConfigureSpace` til tenant-admin-operasjoner (`Set-PnPTenantSite`, hub-registrering/-tilknytning, site designs) og til etterkonfigurasjon av dynamisk opprettede områder, forelder- og hub-områder (PnP-maler, temaer m.m.). Tenant-admin-cmdletene kan ikke kjøres med `Sites.Selected`, og runbooken må kunne koble til områder som ikke fantes da tilgangen ble gitt. `AddGuestToSite` bruker den til å lese gjesteforespørselen i `Guest Requests`, og til å lese eiere, grupper og tillatelser på målområdet før gjesten får tilgang. `RemoveGuestFromSite` bruker den til å lese og fjerne tilgangen til gjester på områdene. Dette er også tilgangen som muliggjør ad hoc-/lokale tilpasninger i runbooks mot provisjonerte områder. |

### Entra ID-app-registrering

**Løsningen har ingen egen app-registrering i drift.** Den som fantes ble kun brukt av ROPC-flyten for sensitivitetsmerker, og er fjernet. Har du en installasjon fra før: appen kan slettes – se [Oppgraderingsveiledningen](Upgrade.md).

Den eneste app-registreringen som er involvert er **PnP PowerShell-appen** (`pnpAppId`), og den brukes bare *under installasjon* med interaktiv pålogging. Den kan slettes eller få tilgangene fjernet etter fullført installasjon – se [Installasjonsveiledningen](Deployment-guide.md).

## Tilgang til bestillingene i `Provisioning Requests`

En bestilling provisjoneres med de brede tilgangene over. Derfor skal bare en godkjenner kunne godkjenne den, ikke bestilleren selv (sikkerhetsmeldingen GHSA-hqv3-3828-74v5). Fra 1.3.0 er listen satt opp slik:

| Kontroll | Oppsett | Hvorfor |
|--|--|--|
| Innholdsgodkjenning | Slått på. Utkast er synlige for alle som kan lese listen. | Bare brukere med **Godkjenne elementer** (eiere og områdesamlingsadministratorer, blant dem tjenestekontoen) kan godkjenne en bestilling. `ProcessProvisionRequest` provisjonerer bare bestillinger som er godkjent i listen og har status `Approved`. Alle andre endringer setter godkjenningsstatusen tilbake til Venter. |
| Elementnivåtillatelser | Lese alle elementer. Opprette elementer og redigere egne elementer. | Bestilleren kan ikke endre andres bestillinger. Webdelen leser alle bestillinger for å se om en områdeadresse alt er bestilt. |
| Sluttbrukere | **Bidra** på listen, ikke Redigere | Redigere gir også Administrere lister: den ser bort fra elementnivåtillatelsene og kan slå av innholdsgodkjenningen. |
| Klonekilde for team | Slås opp i `Teams Templates` | `ProcessProvisionRequest` kloner bare team som står i `Teams Templates`-listen, og bruker `Template Id` fra raden i listen, ikke verdien på bestillingen. Sluttbrukere har bare lesetilgang til `Teams Templates`. |

Medlemmene av området (Microsoft 365-gruppen) har Redigere på listen. De kan endre alle bestillinger, men ikke godkjenne dem. Hold derfor medlemmene av området til dem som administrerer Bestillingsportalen. Se [Godkjenningsflyt](./Approval-flow.md#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres) og [Konfigurasjonsveiledningen, Steg 2](./Configuration-guide.md#steg-2-dele-sharepoint-området).

## Fjerning av gjester

Eiere kan fjerne gjester når `EnableGuestRemoval` er `true`, og få slettet gjestekontoer når også `EnableGuestAccountDeletion` er `true`. Begge er `false` som standard. Funksjonen bruker tillatelsene over og trenger ingen nye.

| Kontroll | Oppsett | Hvorfor |
|--|--|--|
| Eierskap | `RemoveGuestFromSite` fjerner bare gjester fra et område som den som opprettet elementet, eier. | Runbooken har full kontroll over alle områder. Alle som kan legge til elementer i `Guest Removals`, styrer hva et element inneholder. |
| Riktig gjest | `RemoveGuestFromSite` krever at tittelen på elementet er en adresse til kontoen i `GuestUserId`. Webdelen bygger listen bare på elementer Logic Appen har behandlet, eller som brukeren selv har opprettet. | Et forfalsket element kunne ellers vise én gjest og få eieren til å fjerne en annen. |
| Av og på | Runbooken leser innstillingene selv. | Å skjule valget i webdelen er ikke tilgangskontroll. |
| Bare gjester | Runbooken krever `userType` = `Guest` i Entra ID. | Interne brukere kan aldri fjernes. |
| Sletting av konto | Runbooken kontrollerer, og Logic Appen sletter. Er noe usikkert, beholdes kontoen. | Kontoen kan være i bruk på områder eieren ikke eier. |
| Logg | Sluttbrukerne har **Legg til uten å endre** på `Guest Removals`. | Den som fjerner en gjest, skal ikke kunne endre eller slette sporet. |

**Alle som kan endre listen `Provisioning Request Settings`, kan slå på sletting av kontoer.** Hold derfor kretsen av eiere og medlemmer på Bestillingsportalen-området liten.

Eierne og medlemmene av Bestillingsportalen-området og tjenestekontoen kan endre loggen. Alle kontrollene, og vilkårene for å slette en konto, står i [Teknisk referanse](./App-teknisk-referanse.md#fjerning-av-gjester).

### Kjente begrensninger ved fjerning av gjester

**Det er ikke bekreftet at personlige delingslenker slutter å virke.** Runbooken tar gjesten ut av gruppene for delingslenker og fjerner brukeren fra området, men dette er ikke prøvd i en tenant. Usikkerheten er størst for lenker gjesten ikke har åpnet. Prøv det før dere slår på funksjonen, se [Konfigurasjonsveiledningen](./Configuration-guide.md#før-dere-slår-på-fjerning).

Denne tilgangen blir ikke fjernet:

- «Alle med lenken»-lenker. De er ikke knyttet til en person og kan ikke stoppes for én gjest.
- Tilgang via en annen gruppe i Entra ID. Resultatet blir `PartiallyRemoved` med navnet på gruppen.
- Delte kanaler i Teams. De har egne medlemmer.
- Tilgang gitt til «Alle». Resultatet sier fra når området er delt slik.

Webdelen viser ikke disse gjestene:

- Gjester som er lagt til i Teams og aldri har åpnet området.
- Gjester på underområder. Brukere og grupper hører til hele områdesamlingen, så underområder støttes ikke.

Løsningen oppdager ikke dette:

- En gjest som har byttet brukernavn, når e-postadressen på området heller ikke stemmer. Den gamle brukeren blir da stående på området, og resultatet sier ikke fra. Stemmer e-postadressen, blir resultatet `PartiallyRemoved`, og en administrator må kontrollere brukeren.
- SharePoint-områder uten Microsoft 365-gruppe der gjesten er lagt til for hånd.
- Delingslenker på områder med Microsoft 365-gruppe, når området ikke står i `Guest Requests`.
- Grupper gjesten eier uten å være medlem.
- Et område som en bestiller har skjult ved å endre sitt eget element i `Guest Requests`.
- Apper der kontoen er i bruk uten gruppemedlemskap.
- En invitasjon som kommer mellom den siste kontrollen i runbooken og slettingen i Logic Appen.
- En gruppe gjesten blir lagt til i mens fjerningen pågår. Gruppene leses bare før fjerningen.
- Et element i `Guest Requests` fra før denne versjonen, der bestilleren byttet `GuestId` og `InviteRedeemUrl` mens invitasjonen ble behandlet. Det kan bevise feil konto, men bare når den kontoen ble opprettet innen ett døgn etter elementet.

Kontoen slettes altså ut fra *kjente* områder og grupper. En konto kan derfor bli slettet selv om gjesten bruker den et sted løsningen ikke kjenner til. På samme måte kan gjesten miste den felles gjestegruppen. En administrator kan gjenopprette kontoen i 30 dager.

Når kontoen slettes, kan gjesten bli stående i brukerlisten på et område eieren ikke eier. Det skjer bare der gjesten ikke har noen tilgang igjen, og det stopper ikke slettingen.

## Kompenserende kontroll: Azure RBAC på ressursgruppen

Managed identities har ingen credential som kan lekke — den reelle angrepsflaten for de brede tilgangene (`Sites.FullControl.All` på begge identitetene) er **hvem som kan redigere Logic Apps og runbooks** og dermed kjøre vilkårlig kode som identitetene. Begrens derfor hvem som har `Contributor`, `Logic App Contributor` eller `Automation Contributor` på løsningens ressursgruppe, og behandle disse rollene som tilsvarende SharePoint-administrator-tilgang i tilgangsstyringen.
