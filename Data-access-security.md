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
| Directory.Read.All | Application | Lese katalogdata | Brukes til å lese gruppe-lifecycle-policyer (`GET /groupLifecyclePolicies`) under provisjoneringen. Dette er dokumentert minste tillatelse for endepunktet (`Group.Read.All` dekker det ikke). |
| GroupSettings.ReadWrite.All | Application | Lese og skrive alle gruppeinnstillinger | Brukes til å deaktivere gjestedeling per gruppe (`Group.Unified.Guest`-innstillingen, `POST /groups/{id}/settings`) og lese gruppeinnstillinger for synkronisering. Erstatter tidligere `Directory.ReadWrite.All` (minste dokumenterte tillatelse for endepunktet). |
| Group.ReadWrite.All | Application | Lese og skrive alle grupper | Brukes til å opprette grupper/team og legge til/fjerne eiere og medlemmer. Eier-operasjonene (`/owners/$ref`) gjør denne til minste praktiske tillatelse. Dekker også oppdateringen av Teams-innstillinger på team fra mal eller kloning (`PATCH /teams/{id}`) når `DefaultTeamSettings` er satt. |
| InformationProtectionPolicy.Read.All | Application | Lese alle publiserte merker og merkepolicyer for en organisasjon. | Brukes til å synkronisere sensitivitetsmerker fra tenanten til en SharePoint-liste. |
| Sites.Read.All | Application | Lese elementer i alle områdesamlinger | Brukes av `CheckSiteExists` til å lese tenant-admin-områdets aggregerte områdeliste (sjekke om en URL er i bruk, inkl. papirkurv). Erstatter tidligere Graph `Sites.FullControl.All` — det finnes ingen Graph-site-skriving i løsningen. |
| TeamTemplates.Read.All | Application | Lese alle tilgjengelige Teams-maler | Brukes til å lese Teams-maler i tenanten og synkronisere dem til en SharePoint-liste. |
| Community.ReadWrite.All | Application | Lese og skrive alle Viva Engage-fellesskap. | Brukes til å opprette Viva Engage-fellesskap. |
| User.Invite.All | Application | Invitere gjestebrukere til organisasjonen | Brukes til å invitere gjestebrukere i Entra ID hvis forespurt. |
| User.ReadWrite.All | Application | Lese og skrive til alle brukeres fulle profiler | Brukes til å oppdatere profilfelter (navn/selskap) på inviterte gjestebrukere, og til å registrere bestilleren som gjestens **sponsor** (`POST /users/{id}/sponsors/$ref`). Sponsor er ren dokumentasjon av hvem som er ansvarlig for gjesten — den gir ingen rettigheter i seg selv. |

**Teams governance (bare når `enableGovernance` er satt):**

| API Permission | Type | Beskrivelse | Årsak |
|--|--|--|--|
| TeamSettings.ReadWrite.All | Application | Lese og endre innstillinger for alle team | Brukes av governance-modulen til å arkivere team (`POST /teams/{id}/archive`) og lese arkivstatus (`GET /teams/{id}?$select=isArchived`, samlet i `$batch`). |
| Chat.Create | Application | Opprette chatter | Brukes av governance-modulen til å opprette én gruppechat med teamets eiere (`POST /chats`), der varselkortene postes. Gir ikke lesetilgang til chatter. |

Sletting av team (`DELETE /groups/{id}`, valgfritt) og lesing av grupper med eiere dekkes av `Group.ReadWrite.All`. Governance-listene leses og skrives via SharePoint REST med `Sites.FullControl.All`. Se [Teams governance](Teams-governance.md#tilganger).

> **Funksjonsbundne tillatelser:** Tre av tillatelsene er kun i bruk av valgfri funksjonalitet: `User.Invite.All` + `User.ReadWrite.All` (gjesteinvitasjon), `Community.ReadWrite.All` (Viva Engage-fellesskap) og `InformationProtectionPolicy.Read.All` (sensitivitetsmerke-synkronisering). Bruker ikke organisasjonen disse funksjonene, kan tillatelsene fjernes manuelt fra managed identityen i Entra-portalen — men merk at de tilhørende Logic Apps da må deaktiveres (`SyncLabels` kjører f.eks. ukentlig og vil feile uten `InformationProtectionPolicy.Read.All`), og at `deploy.ps1` tildeler hele settet på nytt ved neste kjøring/oppgradering.

#### SharePoint

| API Permission | Type | Beskrivelse | Årsak |
|--|--|--|--|
| Sites.FullControl.All | Application | Full kontroll over alle områder | Brukes til å opprette områdesamlinger (`POST /_api/SPSiteManager/create`), anvende site designs på nyopprettede områder og lese hub-områder. Kan ikke erstattes av `Sites.Selected`: målområdet finnes ikke før opprettelseskallet, så det er ingenting å gi en per-site-tillatelse på. |

### Systemtildelt managed identity (Azure Automation)

App-roller tildelt Automation-kontoens systemtildelte managed identity, som brukes av runbookene `ConfigureSpace`, `AddGuestToSite`, `GetSiteTemplates`, `CreateGroupWithLanguage` og `CustomerSpecific` (organisasjonens eget utvidelsespunkt) via PnP PowerShell `-ManagedIdentity`:

| API Permission | Type | Beskrivelse | Årsak |
|--|--|--|--|
| Group.ReadWrite.All (Microsoft Graph) | Application | Lese og skrive alle grupper | Brukes av runbookene til å endre gruppemedlemskap og -egenskaper. `CreateGroupWithLanguage` bruker den til å opprette kandidatgrupper, legge til medlemmer og slette bom permanent (`DELETE /groups/{id}` og `/directory/deletedItems/{id}`), se [Språk på gruppeområder](Group-site-language.md). `AddGuestToSite` bruker den til å kontrollere at den som opprettet en gjesteforespørsel, eier målområdet (eiere av M365-gruppen og medlemskap i Entra-grupper), til gjestemedlemskap i områdets M365-gruppe, og — når `guestEntraGroup`-parameteren er konfigurert — til å legge gjesten inn i den felles Entra-gjestegruppen (`POST /groups/{id}/members/$ref`). |
| User.Read.All (Microsoft Graph) | Application | Lese alle brukeres fulle profiler | Kreves av `AddGuestToSite` for å slå opp gjestebrukere på e-post før de legges til, og for å slå opp den som opprettet gjesteforespørselen. |
| Sites.FullControl.All (SharePoint) | Application | Full kontroll over alle områder | Brukes av `CreateGroupWithLanguage` til å lese språket på kandidatområdene og slette bom (`ClearGroupId`, `Tenant.RemoveSite` og tømming fra papirkurven med `Remove-PnPTenantDeletedSite`), og av `ConfigureSpace` til tenant-admin-operasjoner (`Set-PnPTenantSite`, hub-registrering/-tilknytning, site designs) og til etterkonfigurasjon av dynamisk opprettede områder, forelder- og hub-områder (PnP-maler, temaer m.m.). Tenant-admin-cmdletene kan ikke kjøres med `Sites.Selected`, og runbooken må kunne koble til områder som ikke fantes da tilgangen ble gitt. `AddGuestToSite` bruker den til å lese gjesteforespørselen i `Guest Requests`, og til å lese eiere, grupper og tillatelser på målområdet før gjesten får tilgang. Dette er også tilgangen som muliggjør ad hoc-/lokale tilpasninger i runbooks mot provisjonerte områder. |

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

## Kompenserende kontroll: Azure RBAC på ressursgruppen

Managed identities har ingen credential som kan lekke — den reelle angrepsflaten for de brede tilgangene (`Sites.FullControl.All` på begge identitetene) er **hvem som kan redigere Logic Apps og runbooks** og dermed kjøre vilkårlig kode som identitetene. Begrens derfor hvem som har `Contributor`, `Logic App Contributor` eller `Automation Contributor` på løsningens ressursgruppe, og behandle disse rollene som tilsvarende SharePoint-administrator-tilgang i tilgangsstyringen.
