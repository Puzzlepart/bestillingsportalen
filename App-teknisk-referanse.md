# Teknisk referanse for Bestillingsportalen-appen

Dette dokumentet beskriver SPFx-løsningen `ProvisionWebParts`: komponentene som kjører i SharePoint og Teams, dataene de leser og skriver, koblingen til resten av Bestillingsportalen og grensene mellom brukerens sikkerhetskontekst og bakgrunnsprosessene i Azure.

Dokumentet er rettet mot utviklere, løsningsforvaltere og tekniske administratorer. Sluttbrukerflyten er beskrevet i [brukerveiledningen](./App-brukerveiledning.md). Den samlede Azure-arkitekturen og alle driftstillatelser er beskrevet i [Teknisk løsningsbeskrivelse](./Teknisk-losningsbeskrivelse.md) og [Datatilgang og sikkerhet](./Data-access-security.md).

## 1. Omfang og kildekode

SPFx-pakken ligger i [`Source/SharePointFramework/ProvisionWebParts`](./Source/SharePointFramework/ProvisionWebParts) og inneholder tre webdeler:

| Komponent          | Formål                                                   | SharePoint | Teams                                                                                             |
| ------------------ | -------------------------------------------------------- | ---------- | ------------------------------------------------------------------------------------------------- |
| `ProjectProvision` | Bestille og følge samarbeidsområder                      | Webdel     | Personlig app                                                                                     |
| `InviteGuests`     | Invitere eksterne gjester til et eksisterende område     | Webdel     | Støtter Teams-hosting i SPFx-manifestet, men inngår ikke som egen fane i den leverte Teams-pakken |
| `ExternalParties`  | Samarbeidsparter: parter og tilgang på et prosjektområde | Webdel     | Nei. Kan også brukes som fullsidesapp i SharePoint                                                |

Den autoritative implementasjonen ligger under [`src`](./Source/SharePointFramework/ProvisionWebParts/src). Disse mappene er genererte byggartefakter og skal ikke redigeres direkte:

- `lib`
- `lib-commonjs`
- `dist`
- `release`
- `sharepoint`
- `temp`
- `jest-output`

### Plattform og sentrale avhengigheter

| Komponent            | Versjon eller rolle                         |
| -------------------- | ------------------------------------------- |
| SharePoint Framework | 1.23.2                                      |
| React                | 17.0.1                                      |
| Fluent UI            | v9                                          |
| PnPjs                | 4.13                                        |
| TypeScript           | 5.8                                         |
| Node.js              | `>=22.14.0 <23.0.0`; `.nvmrc` angir 22.14.0 |
| Byggsystem           | Heft med SPFx-riggen                        |

Pakkedefinisjonen finnes i [`package.json`](./Source/SharePointFramework/ProvisionWebParts/package.json), og SPFx-løsningen i [`config/package-solution.json`](./Source/SharePointFramework/ProvisionWebParts/config/package-solution.json).

## 2. Overordnet arkitektur

Klientappen oppretter ikke områder eller gjester direkte. Den validerer input og skriver forespørsler til SharePoint. Godkjenning og provisjonering utføres asynkront av Azure Logic Apps og Azure Automation.

```mermaid
flowchart LR
    U[Bruker i SharePoint eller Teams] --> SPFX[ProvisionWebParts]
    SPFX -->|Brukerens SharePoint-kontekst| CFG[(Konfigurasjonslister)]
    SPFX -->|Ny bestilling| PR[(Provisioning Requests)]
    SPFX -->|Ny gjesteforespørsel| GR[(Guest Requests)]
    SPFX -->|Fjerning av gjest| GREM[(Guest Removals)]
    SPFX -->|Delegert User.ReadBasic.All| GRAPHLOOKUP[Microsoft Graph brukeroppslag]

    PR --> PA[ProcessApprovalRequest]
    PA --> PPR[ProcessProvisionRequest]
    PPR -->|User-assigned managed identity| GRAPH[Microsoft Graph og SharePoint REST]
    PPR --> AUTO[Azure Automation]
    AUTO --> CONFIGURE[ConfigureSpace]
    CONFIGURE --> CUSTOM[CustomerSpecific]

    GR --> PGR[ProcessGuestRequest]
    PGR --> PG[ProcessGuests]
    PG -->|User-assigned managed identity| GRAPH
    PGR --> ADDGUEST[AddGuestToSite]
    ADDGUEST -->|System-assigned managed identity| TARGET[Målområde og grupper]

    GREM --> PGREM[ProcessGuestRemoval]
    PGREM -->|User-assigned managed identity| GRAPH
    PGREM --> REMOVEGUEST[RemoveGuestFromSite]
    REMOVEGUEST -->|System-assigned managed identity| TARGET
```

### Kjørekontekster

| Del                                   | Identitet                                           | Konsekvens                                                                      |
| ------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------- |
| SPFx mot SharePoint                   | Innlogget bruker via SPFx/PnPjs                     | Brukeren kan bare lese og skrive det SharePoint-tillatelsene gir adgang til.    |
| SPFx mot Microsoft Graph              | Innlogget bruker, delegert `User.ReadBasic.All`     | Brukes bare til å finne eksisterende brukere ved gjesteinvitasjon.              |
| Godkjenning og connector-varsler      | Tjenestekonto                                       | SharePoint-, e-post- og Teams-connectorene kjører som den autoriserte kontoen.  |
| Logic Apps mot Graph og SharePoint    | User-assigned managed identity                      | Utfører tenantoperasjoner uten secret eller sertifikat.                         |
| Automation-runbooks                   | Automation-kontoens systemtildelte managed identity | Utfører PnP PowerShell-operasjoner mot tenant og målområder.                    |

SPFx-klienten er ikke en sikkerhetsgrense. Skjulte felt og menyvalg forbedrer brukeropplevelsen, men SharePoint-tillatelser, managed identity-app-roller og Azure RBAC håndhever den faktiske tilgangen.

## 3. Oppstart og valg av instans

### `ProjectProvision`

Startpunktet er [`src/webparts/projectProvision/index.ts`](./Source/SharePointFramework/ProvisionWebParts/src/webparts/projectProvision/index.ts).

Ved oppstart:

1. opprettes en PnPjs-klient med gjeldende SPFx-kontekst
2. Teams-kontekst oppdages
3. tilgjengelige Bestillingsportalen-instanser leses fra tenant storage entity `bp_ProvisionUrls`
4. mål-URL og brukerens tilgang kontrolleres
5. eventuell `SiteAssets/TeamsAppConfig.json` lastes i Teams
6. provisjoneringstyper lastes

URL-en løses i denne rekkefølgen:

| Kjøring    | Prioritet                                                                                                |
| ---------- | -------------------------------------------------------------------------------------------------------- |
| SharePoint | `provisionUrl` i webdelen, standardinstansen i `bp_ProvisionUrls`, deretter `/sites/bestillingsportalen` |
| Teams      | Tilgjengelige instanser fra `bp_ProvisionUrls`, filtrert på brukerens lesetilgang                        |

Hvis Teams-brukeren har tilgang til flere instanser, vises en instansvelger. Valget lagres i `localStorage`. Registeret mellomlagres i `sessionStorage`.

### `InviteGuests`

Startpunktet er [`src/webparts/inviteGuests/index.ts`](./Source/SharePointFramework/ProvisionWebParts/src/webparts/inviteGuests/index.ts).

Webdelen arbeider mot to områder:

- **gjeldende område**, der grupper, gruppetilknytning og brukerens tilgang leses
- **Bestillingsportalen-området**, der `Guest Requests` og `Guest Removals` lagres

`guestRequestSiteUrl` vinner dersom egenskapen er satt. Ellers brukes standardinstansen i `bp_ProvisionUrls`, med `/sites/bestillingsportalen` som siste fallback.

## 4. `ProjectProvision`-arkitektur

### Komponentstruktur

| Område                                                                                                                                              | Ansvar                                                                      |
| --------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [`ProjectProvision.tsx`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProjectProvision.tsx)                       | Rotkomponent, meny, lastetilstander, tilgangsfeil og context provider.      |
| [`useProjectProvisionDataFetch.ts`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/useProjectProvisionDataFetch.ts) | Leser innstillinger, typer, maler, merker og bestillinger.                  |
| [`useEditableColumn.ts`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/useEditableColumn.ts)                       | Forvalter skjemaverdier, transformasjoner og typeavhengige standardverdier. |
| [`ProvisionDrawer`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProvisionDrawer)                                 | Navigasjon, feltvisning, validering og innsending.                          |
| [`ProvisionStatus`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProvisionStatus)                                 | Søk, sortering, statusvisning og tillatt sletting.                          |
| [`ProvisionSettings`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProvisionSettings)                             | Visning av globale innstillinger. Redigering er ikke implementert.          |
| [`ProvisionService.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/ProvisionService.ts)                                            | Alle SharePoint-operasjoner for bestillingsflaten.                          |

`ProjectProvisionContext` deler props, tilstand, skjemakolonner og oppdateringsfunksjoner mellom komponentene. Klienttilstanden er definert i [`types.ts`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/types.ts).

### Data som lastes

Etter tilgangskontroll lastes følgende parallelt fra valgt Bestillingsportalen-instans:

- globale innstillinger
- tillatte provisjoneringstyper
- områdemaler
- Teams-maler
- sensitivitetsmerker for område og bibliotek
- oppbevaringsmerker
- brukerens egne bestillinger

En bestilling vises i statusflaten når brukeren er oppretter (`Author`) eller er registrert i `RequestedBy`.

### Feltmodell

Standardfeltene defineres i [`getDefaultFields.ts`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/getDefaultFields.ts). Hvert felt har:

- rekkefølge
- internt feltnavn
- visningsnavn og eventuell beskrivelse
- datatype
- ikon
- skjult, deaktivert og obligatorisk tilstand
- nivå i skjemaet

[`FieldRenderer`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProvisionDrawer/FieldRenderer/FieldRenderer.tsx) renderer tekst, notat, valg, bryter, person, gjest og bilde fra samme feltmodell. Feltspesifikk dynamikk ligger i [`useFieldConfigs.tsx`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProvisionDrawer/FieldRenderer/useFieldConfigs.tsx).

Typekonfigurasjoner i [`getFieldsForType.ts`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/getFieldsForType.ts) kan:

- endre visningsnavn, beskrivelse og placeholder
- legge til skjulte felt
- legge til obligatoriske felt

De kan ikke eksplisitt gjøre et felt synlig eller valgfritt dersom grunnkonfigurasjonen allerede har satt `hidden: true` eller `required: true`.

### Viktige standardverdier

- gjeldende bruker settes normalt som eier
- personvern er privat med mindre områdetypen angir offentlig
- standardverdien i payloaden for Teams-mal er `standard`; brukergrensesnittet kan vise den som **Standard**
- språk og tidssone kommer fra `DefaultLCID` og `DefaultTimeZone`, med 1044 og 4 når en verdi mangler eller ikke er et positivt heltall ([`regionalSettings.ts`](./Source/SharePointFramework/ProvisionWebParts/src/utils/regionalSettings.ts))
- Teams-mal-feltet er skjult med mindre `showTeamTemplateField` er aktivert
- intern kanal er skjult og deaktivert i standard feltdefinisjon
- auto-godkjenning er av med mindre den globale innstillingen aktiverer den

### Dynamisk feltlogikk

| Felt eller funksjon                             | Betingelse                                                                                                               |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| Teamify                                         | Tvunget på for typen `Microsoft Teams Team`; ellers type- eller brukerstyrt.                                             |
| Teams-mal                                       | Vises når Teams er aktivert og `showTeamTemplateField` er sann.                                                          |
| Ekstern deling                                  | Krever at valgt type tillater ekstern deling.                                                                            |
| Gjester                                         | Vises når ekstern deling er valgt og feltet ikke er skjult. Gjestene sendes bare når feltet vises.                       |
| Sensitivitets-, bibliotek- og oppbevaringsmerke | Krever tilhørende globale aktiveringsinnstilling.                                                                        |
| Utløpsdato                                      | Krever `EnableExpirationDate`.                                                                                           |
| Lesetilgangsgruppe                              | Krever `EnableReadOnlyGroup` og en feltdefinisjon som ikke er skjult.                                                    |
| Intern kanal                                    | Krever `EnableInternalChannel`, en feltdefinisjon som ikke er skjult/deaktivert, og kan avhenge av `readOnlyGroupLogic`. |
| Hub                                             | Vises når valgt type krever hub-tilknytning.                                                                             |
| Språk og tidssone                               | Viser verdiene som sendes. Låst, unntatt når `allowRegionalChoice` er sann og `Locales`/`Time Zones` kan leses.          |
| Klassifisering                                  | Krever klasser i `SiteClassifications` og kolonnen `Classification` i `Provisioning Requests`; ellers skjult.             |

### Validering og duplikatkontroll

Før innsending kontrollerer klienten:

- obligatoriske synlige felt
- minimum antall eiere fra `MinimumOwners`
- samme person i eier- og medlemsfelt
- uløste personer
- eksisterende URL eller gruppealias
- aktive bestillinger med samme alias
- mislykket hub-oppslag
- pågående innsending, slik at dobbeltklikk ikke oppretter duplikater

URL- og bestillingskontroll utføres både mens brukeren skriver og på nytt rett før lagring.

### Opprettelse av bestilling

[`useProvisionDrawer.ts`](./Source/SharePointFramework/ProvisionWebParts/src/components/ProjectProvision/ProvisionDrawer/useProvisionDrawer.ts) bygger et `IProvisionRequestItem` og kaller `ProvisionService.addProvisionRequests`.

Payloaden omfatter blant annet:

- visningsnavn, alias, URL, beskrivelse og begrunnelse
- intern og ekstern områdetype
- eiere, medlemmer og bestiller
- Teams-valg og Teams-mal
- personvern, konfidensialitet, ekstern deling og gjester
- sensitivitets- og oppbevaringsmerker
- klassifisering (`Classification`), bare når feltet vises og en klasse er valgt
- PnP-mal og områdetittel for mal
- hub, forelderområde og metadata
- utløpsdato, språk og tidssone
- lesetilgangsgruppe og intern kanal
- `RequestKey`, `Status` og `Stage`

Personfeltene fjernes fra det første `add`-kallet og skrives etterpå med `validateUpdateListItem`, slik at SharePoint løser principalene. Feiler dette, forsøker tjenesten å slette det ufullstendige elementet og returnerer en egen brukeroppløsningsfeil.

`Status` og `Stage` settes alltid til `Submitted`, også når `EnableAutoApproval` er aktivert. Da godkjenner `ProcessApprovalRequest` bestillingen automatisk. Før 1.3.0 satte klienten `Approved` selv. Det gjør den ikke lenger, fordi bare `ProcessApprovalRequest` og eierne av området kan godkjenne en bestilling i listen (sikkerhetsmeldingen GHSA-hqv3-3828-74v5). Se [Godkjenningsflyt](./Approval-flow.md#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres).

## 5. Innstillinger brukt av bestillingsflaten

`ProvisionService.getProvisionRequestSettings` leser `Provisioning Request Settings` og konverterer tekstverdiene `true` og `false` til boolske verdier.

| Nøkkel                           | Bruk i SPFx-klienten                                                        |
| -------------------------------- | --------------------------------------------------------------------------- |
| `EnableSensitivityLabels`        | Viser eller skjuler områdemerke.                                            |
| `DefaultSensitivityLabel`        | Global fallback for standard områdemerke.                                   |
| `EnableSensitivityLabelsLibrary` | Viser eller skjuler bibliotekmerke.                                         |
| `DefaultSensitivityLabelLibrary` | Global fallback for standard bibliotekmerke.                                |
| `EnableRetentionLabels`          | Viser eller skjuler oppbevaringsmerke.                                      |
| `DefaultRetentionLabel`          | Global fallback for standard oppbevaringsmerke.                             |
| `EnableExpirationDate`           | Viser eller skjuler utløpsdato.                                             |
| `EnableReadOnlyGroup`            | Gater feltet for lesetilgangsgruppe.                                        |
| `EnableInternalChannel`          | Gater feltet for intern kanal.                                              |
| `SPOManagedPath`                 | Brukes når foreslått URL bygges.                                            |
| `MinimumOwners`                  | Minimum antall eiere; ugyldig verdi faller tilbake til 1.                   |
| `UseNamingConventions`           | `true`: Teams-mal, type, global; prefiks og suffiks også i visningsnavnet.  |
| `NamingConvention`               | Global prefiks- og suffikstekst. Attributtkolonnene brukes ikke.            |
| `EnableExternalSharingByDefault` | Standard for ekstern deling, bare for typer med `External Sharing` = Yes.   |
| `DefaultLCID`                    | `LCID` i bestillingen. Mangler eller ugyldig verdi gir 1044.                |
| `DefaultTimeZone`                | `TimeZoneId` i bestillingen. Mangler eller ugyldig verdi gir 4.             |
| `SiteClassifications`            | Kommaseparerte klasser for feltet Klassifisering; tom verdi skjuler feltet. |

Andre rader vises bare i innstillingsflaten. Klienten bruker dem ikke. Språk og tidssone sendes alltid som `LCID: 1044` og `TimeZoneId: 4`, og `DefaultLCID` og `DefaultTimeZone` leses ikke. Se [Fjernet i 1.3.0](./Configuration-guide.md#merknad-fjernet-i-130) for radene som er fjernet.

`ProjectProvision` bruker PnPjs session-cache for innstillinger, provisjoneringstyper, maler og merker. En endring i SharePoint kan derfor kreve ny fane eller nettleserøkt før den leses på nytt. Gjesteforespørsler og `TeamsAppConfig.json` omfattes ikke av denne cachen.

## 6. SharePoint-kontrakter

### Lister lest av `ProjectProvision`

| Liste                           | Bruk                                                                 |
| ------------------------------- | -------------------------------------------------------------------- |
| `Provisioning Request Settings` | Globale nøkkel/verdi-innstillinger og navnekonvensjon.               |
| `Provisioning Types`            | Tillatte typer, synlighet, standardverdier, maler, hub og målgruppe. |
| `Site Templates`                | Tilgjengelige SharePoint- og PnP-maler.                              |
| `Teams Templates`               | Tilgjengelige Teams-maler og template-ID-er.                         |
| `IP Labels`                     | Sensitivitetsmerker for område og bibliotek.                         |
| `Retention Labels`              | Oppbevaringsmerker.                                                  |
| `Locales`                       | Språknavn, og valgene når `allowRegionalChoice` er på.               |
| `Time Zones`                    | Tidssonenavn, og valgene når `allowRegionalChoice` er på.            |
| `Provisioning Requests`         | Opprettelse, duplikatkontroll og status for brukerens bestillinger.  |

Når metadataoppsett krever det, kan klienten også skrive prosjektinformasjon til `Prosjektdata` på et hub- eller forelderområde. Primitive felt, URL-, bruker-, taksonomi- og innholdstypefelt behandles særskilt. Lookup-felt hoppes over med vilje.

Fullt listeskjema finnes i [Datalagre](./Data-stores.md) og PnP-definisjonene under [`Source/Templates/Objects/Lists`](./Source/Templates/Objects/Lists).

### Bestillingsstatus

Klienten kjenner statusene:

- `Not Submitted`
- `Submitted`
- `Approved`
- `Rejected`
- `Pending Approval`
- `Space Creation Failed`
- `Space Already Exists`
- `Team Requested`
- `Space Creation`
- `Space Created`

Statusflaten tilbyr søk og sortering. Filterkommandoen er synlig i kildekoden, men deaktivert og ikke implementert. Sletting tillates bare for utvalgte terminale eller ikke-innsendte tilstander.

### Innstillingsflaten

`ProvisionSettings` viser konfigurasjonsrader, men redigeringshandlingen er deaktivert. Flaten skal derfor behandles som en lesevisning, ikke som primært administrasjonsverktøy. Innstillinger vedlikeholdes i SharePoint-listene eller gjennom webdelens egenskaper.

Knappen for innstillingsflaten i bestillingsskjemaet vises bare for brukere med `ManageWeb` (Full kontroll) på Bestillingsportalen-området (`isProvisionSiteAdmin`). Menyvalget i webdelen vises for alle, med mindre `hideSettingsMenu` er slått på. Da vises det bare når `legacyPageContext.isSiteAdmin` er sann. Innstillingen `AdminGroupId` ble fjernet i 1.3.0.

Synlighet i klienten er ikke tilgangskontroll. Beskytt innstillingslistene med SharePoint-tillatelser.

### Tillatelser for sluttbrukere

Klienten kjører som innlogget bruker, så bestilleren trenger SharePoint-tillatelser på Bestillingsportalen-området. Ingen Entra ID- eller Graph-roller er nødvendige utover det SPFx gir; provisjoneringen utføres av managed identity og tjenestekontoen (se [Datatilgang og sikkerhet](./Data-access-security.md)). `deploy.ps1` lager SharePoint-gruppen `Bestillingsportalen-bestillere` (`Bestillingsportalen Requesters` på engelske områder) med tillatelsene i de tre første radene. Brukerne legges inn i den, se Steg 2 i [Konfigurasjonsveiledningen](./Configuration-guide.md).

| Hvor                                                     | Minste tillatelse | Hvorfor                                                                                                                                                                                                                             |
| -------------------------------------------------------- | ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Bestillingsportalen-området                              | Lese              | Tilgangskontrollen ved oppstart krever `ViewListItems`, og Teams-appen viser bare instanser brukeren kan lese. Innstillings-, type-, mal- og merkelistene leses.                                                                     |
| `Provisioning Requests`                                  | Bidra             | `items.add` oppretter bestillingen, `validateUpdateListItem` setter personfeltene på det nye elementet (krever redigering), og elementet slettes ved brukeroppløsningsfeil og når brukeren sletter en bestilling i statusflaten. Bare den som opprettet bestillingen, kan redigere og slette den. |
| `Guest Requests` (kun `InviteGuests`)                    | Bidra             | Nye forespørsler legges til, og **Prøv på nytt** oppretter et nytt element og sender det gamle til papirkurven. Listen har elementnivåtillatelser, så brukerne kan bare endre og slette sine egne elementer.                           |
| `Guest Removals` (kun `InviteGuests`)                    | Legg til uten å endre | Webdelen legger til og leser elementer, men endrer dem aldri. Nivået er Lese pluss Legg til elementer, og `deploy.ps1` lager det. Se [Tillatelsene på Guest Removals](./Configuration-guide.md#tillatelsene-på-guest-removals). |
| `Prosjektdata` på hub-/forelderområdet (kun ved metadata) | Bidra             | Skrives når typen har `DefaultMetadata` eller `parentMode` er aktivert. Personfelt løses med `web.ensureUser` mot hub-området, som krever mer enn lesetilgang der.                                                               |

`Legg til` alene er ikke tilstrekkelig på `Provisioning Requests`: opprettelsen lykkes, men oppdateringen av personfeltene feiler, og et element uten eiere blir liggende igjen fordi oppryddingen heller ikke har rettighet til å slette. Gi ikke `Rediger`: det gir også rett til å administrere listen, og da gjelder ikke elementnivåtillatelsene.

Listene arver tillatelser fra området, med unntak av `PnP Templates`, `Provisioning Requests`, `Guest Requests` og `Guest Removals`. `deploy.ps1` bryter arven på de tre siste med en kopi av områdets tillatelser. Bestillergruppen får Bidra på `Provisioning Requests` og `Guest Requests`, og **Legg til uten å endre** på `Guest Removals`. Navnet på gruppen står i `RequestersGroup` i `Source/Scripts/FrontPage.psd1`, og funksjonene er `EnsureRequestersGroup` og `EnsureGuestRemovalsPermissions` i `deploy.ps1`. `Provisioning Requests` har elementnivåtillatelser og innholdsgodkjenning fra 1.3.0:

- Alle med lesetilgang kan lese alle bestillinger. Statusflaten filtrerer på bestiller i klienten, og duplikatkontrollen leser bestillinger fra alle brukere.
- Brukere med Bidra kan bare redigere og slette bestillinger de har opprettet selv. En bestilling som er registrert på vegne av en annen (`RequestedBy`), kan derfor bare slettes av den som opprettet den.
- Bare eiere og områdesamlingsadministratorer kan godkjenne en bestilling i listen. `ProcessProvisionRequest` provisjonerer bare godkjente bestillinger. Se [Godkjenningsflyt](./Approval-flow.md#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres).
- Bestillinger som venter på godkjenning, er synlige for alle som kan lese listen.

`Guest Requests` har også elementnivåtillatelser: brukerne kan bare endre og slette elementer de har opprettet selv. `deploy.ps1` setter innstillingen. Alle med lesetilgang kan fortsatt lese alle gjesteforespørsler, slik at eierne av et område ser hverandres forespørsler. Bidra på `Guest Requests` gir ikke tilgang til andre områder: `AddGuestToSite` gir bare tilgang når den som opprettet forespørselen, eier målområdet. Se [Kontroll på serversiden](#kontroll-på-serversiden).

## 7. Godkjenning og provisjonering

```mermaid
sequenceDiagram
    participant User as Bruker
    participant App as ProjectProvision
    participant List as Provisioning Requests
    participant Flow as ProcessApprovalRequest
    participant Logic as ProcessProvisionRequest
    participant Auto as ConfigureSpace
    participant Custom as CustomerSpecific

    User->>App: Sender bestilling
    App->>List: Oppretter Submitted
    List->>Flow: Ny eller endret Submitted-bestilling
    Flow->>List: Approved eller Rejected
    Flow->>List: Godkjenner bestillingen i listen (ved Approved)
    List->>Logic: Approved og godkjent bestilling oppdages
    Logic->>List: Space Creation
    Logic->>Auto: Etterkonfigurer området
    Auto-->>Logic: Stegresultat
    Logic->>Custom: Kjør kundetilpasning
    Logic->>List: Space Created eller feilstilling
```

Godkjenningen er ikke en del av React-appen. Den utføres av Logic Appen `ProcessApprovalRequest` og er beskrevet i [Godkjenningsflyt](./Approval-flow.md).

[`ProcessProvisionRequest`](./Source/ARMTemplates/LogicApps/processprovisionrequest.json) poller etter godkjente bestillinger. Den oppretter grupper, team, områder eller fellesskap, oppdaterer status og kaller [`ConfigureSpace.ps1`](./Source/Runbooks/ConfigureSpace.ps1) for PnP-baserte ettersteg. Automation-jobbens faktiske status kontrolleres eksplisitt fordi connectoren kan returnere HTTP 200 selv om runbook-jobben feilet.

[`CustomerSpecific.ps1`](./Source/Runbooks/CustomerSpecific.ps1) kjøres etter `ConfigureSpace` og er det støttede utvidelsespunktet for kundespesifikke handlinger. Standardfilen er en no-op. Deploy oppretter den én gang og overskriver den ikke ved senere oppgraderinger.

### Intern kanal

`InternalChannel` lagres bare som `true` når:

1. feltet er gjort synlig og aktivt i webdelkonfigurasjonen
2. `EnableInternalChannel` er sann
3. `readOnlyGroupLogic` er aktivert
4. brukeren har valgt lesetilgangsgruppe
5. brukeren slår på intern kanal

Hvis betingelsene ikke er oppfylt, tvinger klienten verdien til `false` ved innsending.

Logic App-en videresender `InternalChannel` til `ConfigureSpace` og `CustomerSpecific`, men standardimplementasjonen i `ConfigureSpace.ps1` bruker ikke parameteren. Standardløsningen oppretter eller fjerner derfor ingen Teams-kanal. Funksjonen må implementeres i `CustomerSpecific` eller i en annen kundetilpasning dersom den skal ha effekt.

## 8. `ProjectProvision`-egenskaper

Webdelen konfigureres fra SharePoint property pane. I Teams kan site admins i tillegg vedlikeholde JSON-konfigurasjonen `SiteAssets/TeamsAppConfig.json`.

### Generelt og visning

| Egenskap                                    | Betydning                                     |
| ------------------------------------------- | --------------------------------------------- |
| `buttonLabel`                               | Tekst på knappen som åpner skjemaet.          |
| `autoOwner`                                 | Legger inn gjeldende bruker som eier.         |
| `renderMode`                                | `button` eller `inline`. Teams bruker inline. |
| `parentMode`                                | Aktiverer flyt for forelderområde.            |
| `drawerSize`                                | `medium` eller `full`.                        |
| `siteTypeRenderMode`                        | Presentasjon av områdetypevalg.               |
| `expirationDateMode`                        | Dato eller månedsvalg for utløp.              |
| `level0Header` til `level2Header`           | Overskrifter for skjemanivåene.               |
| `level0Description` til `level2Description` | Beskrivelser for skjemanivåene.               |
| `footerDescription`                         | Tekst i skjemafoten.                          |

### Feltlogikk og tilgang

| Egenskap                    | Betydning                                                            |
| --------------------------- | -------------------------------------------------------------------- |
| `hideStatusMenu`            | Skjuler statusmenyen.                                                |
| `hideSettingsMenu`          | Skjuler innstillingsmenyen for vanlige brukere.                      |
| `defaultExpirationDate`     | Standard antall måneder i månedsmodus.                               |
| `readOnlyGroupLogic`        | Knytter intern kanal til valgt lesetilgangsgruppe.                   |
| `showTeamTemplateField`     | Viser Teams-mal når Teams er aktivert.                               |
| `allowRegionalChoice`       | Lar brukeren velge språk og tidssone. Av som standard.               |
| `requireProvisionAccess`    | Krever medlemskap i en SharePoint-gruppe på siden der webdelen står. |
| `provisionAccessGroupTitle` | Gruppenavn for tilgangskravet; standard er `Bestillingsportalen`.    |
| `excludedTypes`             | Områdetyper som webdelen ikke skal vise.                             |

### Avansert konfigurasjon

| Egenskap                                 | Betydning                                                                           |
| ---------------------------------------- | ----------------------------------------------------------------------------------- |
| `provisionUrl`                           | Absolutt URL til Bestillingsportalen-instansen. Tom verdi bruker tenant-registeret. |
| `fields`                                 | Full feltkonfigurasjon, inkludert rekkefølge, etiketter og synlighet.               |
| `typeFieldConfigurations`                | Typeavhengige etiketter, skjulte og obligatoriske felt.                             |
| `debugMode`                              | Klientens debugmodus.                                                               |
| `disabled`, `appearance`, `size`, `icon` | Knappens tilstand og utseende.                                                      |

Teams-editoren validerer at konfigurasjonen er gyldig JSON, men validerer ikke egenskaper eller verdier mot et skjema.

## 9. `InviteGuests`-arkitektur

### Komponenter og tjenester

| Område                                                                                                            | Ansvar                                                                                  |
| ----------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| [`InviteGuests.tsx`](./Source/SharePointFramework/ProvisionWebParts/src/components/InviteGuests/InviteGuests.tsx) | Rotkomponent, tilgangsgating, context og statusflate.                                   |
| [`InviteDrawer`](./Source/SharePointFramework/ProvisionWebParts/src/components/InviteGuests/InviteDrawer)         | E-post, profil, rolle, SharePoint-gruppe, validering og sammendrag.                     |
| [`InviteStatus`](./Source/SharePointFramework/ProvisionWebParts/src/components/InviteGuests/InviteStatus)         | Status, søk, retry og kopiering av innløsningslenke.                                    |
| [`GuestAccess`](./Source/SharePointFramework/ProvisionWebParts/src/components/InviteGuests/GuestAccess)           | «Gjester med tilgang», dialogen for fjerning og «Fjernede gjester».                     |
| [`GuestRequestService.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/GuestRequestService.ts)    | Leser, oppretter og prøver gjesteforespørsler på nytt.                                  |
| [`GuestAccessService.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/GuestAccessService.ts)      | Leser gjestene i brukerlisten på området.                                               |
| [`GuestRemovalService.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/GuestRemovalService.ts)    | Leser innstillingene og `Guest Removals`, og oppretter fjerninger.                      |
| [`guestRows.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/guestRows.ts)                        | Setter sammen radene i «Gjester med tilgang».                                           |
| [`SiteService.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/SiteService.ts)                    | Leser gruppetilknytning, SharePoint-grupper, tillatelsesnivåer og brukerens områdenivå. |
| [`GraphService.ts`](./Source/SharePointFramework/ProvisionWebParts/src/services/GraphService.ts)                  | Slår opp eksisterende brukere via Microsoft Graph.                                      |

### Klientflyt

1. Webdelen kontrollerer at brukeren eier området: administrator for områdesamlingen eller medlem av eiergruppen.
2. Ved åpning lastes målområdets kontekst og tilgjengelige SharePoint-grupper.
3. E-postadresser valideres og slås opp i Graph.
4. Felles eller per-gjest profil- og rolleverdier bygges.
5. UI-handlingen `Preset` normaliseres til `AddToExisting`.
6. Ett `Pending`-element opprettes i `Guest Requests` per gjest.

Brukere som ikke eier området, ser ikke webdelen. Det er bare brukergrensesnitt. Selve tilgangskontrollen gjør `AddGuestToSite`, se [Kontroll på serversiden](#kontroll-på-serversiden).

### Roller og SharePoint-grupper

Nye forespørsler kan bruke M365-rollene:

- `Member`, vist som **Gjest** i brukergrensesnittet
- `None`

Nye forespørsler kan bare bruke `Member` eller `None`. Eldre rader kan inneholde `Visitor` eller `Owner`. Retry bevarer `Visitor`, mens `Owner` konverteres til `Member`; backend avviser nye forsøk på å gjøre en ekstern gjest til eier.

SharePoint-gruppehandlingene er:

- `None`
- `AddToExisting`
- `CreateNew`
- `Preset`, som er et UI-valg for en fast eksisterende gruppe

En ny gruppe kan få tillatelsesnivået `Read`, `Contribute` eller `Edit`. Gjester kan ikke få Full kontroll. Eiergruppen og grupper med Full kontroll eller rett til å administrere tillatelser på området vises ikke i gruppevalget, og backend avviser dem. Eldre rader kan inneholde `Full Control`. Retry endrer det til `Edit`.

Administrator kan styre synlighet, rekkefølge, standardhandling, standardgruppe, Visitors-gruppe, tillatelsesnivå, låsing og allow-/deny-lister for grupper.

### Standardverdier

| Egenskap                      | Standard         |
| ----------------------------- | ---------------- |
| Visningsmodus                 | Dialog           |
| Invitasjonsmodus              | Flere gjester    |
| Profil per gjest              | Valgfritt        |
| Rolle per gjest               | Valgfritt        |
| M365-rolle                    | Gjest (`Member`) |
| SharePoint-gruppehandling     | Ingen            |
| Tillatelsesnivå for ny gruppe | `Read`           |
| Auto-velg Visitors-gruppe     | På               |
| Tilgangsforhåndsvisning       | På               |
| Statussammendrag              | På               |
| Kopier innløsningslenke       | På               |
| Prøv på nytt                  | På               |

### Gjesteforespørsel og backend

Webdelen skriver blant annet:

- gjestens e-postadresse i `Title`
- målområdets URL og tittel
- `Pending` status
- profilfelter
- M365-rolle
- SharePoint-gruppehandling, gruppenavn og tillatelsesnivå
- bestiller i `RequestedBy`

```mermaid
sequenceDiagram
    participant User as Bruker
    participant App as InviteGuests
    participant List as Guest Requests
    participant Logic as ProcessGuestRequest
    participant Guests as ProcessGuests
    participant Runbook as AddGuestToSite

    User->>App: Sender én eller flere gjester
    loop Én rad per gjest
        App->>List: Opprett Pending
    end
    List->>Logic: Ny Pending-rad oppdages
    Logic->>Runbook: Kontroller forespørselen (authorizeOnly)
    Runbook-->>Logic: Godkjent, eller Failed med årsak
    Logic->>Guests: Inviter eller finn gjest
    Guests->>List: GuestId og InviteRedeemUrl
    Logic->>Runbook: Tildel valgt tilgang
    Runbook-->>Logic: Jobbstatus og hva gjesten kan åpne
    Logic->>List: Invited eller Failed
    Logic->>User: E-post til gjesten, tilpasset tilgangen
```

[`ProcessGuestRequest`](./Source/ARMTemplates/LogicApps/processguestrequest.json) poller nye elementer. Først kjører den [`AddGuestToSite.ps1`](./Source/Runbooks/AddGuestToSite.ps1) med `authorizeOnly = true`. Deretter kaller den [`ProcessGuests`](./Source/ARMTemplates/LogicApps/processguests.json) og kjører `AddGuestToSite` på nytt for å gi tilgangen. Den som opprettet forespørselen (`Author`), registreres som sponsor i Entra ID.

#### Kontroll på serversiden

Managed identityen til `AddGuestToSite` har `Sites.FullControl.All` og `Group.ReadWrite.All`. Alle som kan legge til elementer i `Guest Requests`, styrer hva et element inneholder, også utenom webdelen. Runbooken stoler derfor ikke på elementet. Den får liste-ID og element-ID fra Logic Appen, leser elementet selv og avviser forespørselen når ett av disse punktene ikke stemmer:

| Kontroll | Hva runbooken krever |
| --- | --- |
| Elementet er uendret | Gjest, område, rolle, gruppe og tillatelsesnivå i elementet er de samme som Logic Appen leste. |
| Den som opprettet elementet, eier området | `Author` er administrator for områdesamlingen, medlem av eiergruppen eller eier av Microsoft 365-gruppen. Medlemskap via en Entra ID-gruppe teller. «Alle» og «Alle unntatt eksterne brukere» teller ikke. |
| `RequestedBy` er samme person | `RequestedBy` er tomt eller den som opprettet elementet. Feltet blir gjestens sponsor og vises som bestiller. |
| Målområdet er et vanlig område | Ikke OneDrive, SharePoint-administrasjonssenteret, en app-katalog eller Bestillingsportalen-området. |
| Ingen administrative rettigheter | Ikke `Full Control` eller et annet tillatelsesnivå med rett til å administrere tillatelser, området eller underområder. Ikke eiergruppen eller en gruppe med slike rettigheter på området eller på en liste med egne tillatelser. Mapper og filer med egne tillatelser kontrolleres ikke. |

Logic Appen kjører kontrollen før gjesten inviteres. En avvist forespørsel oppretter derfor ingen gjestekonto. Elementet får status `Failed`, `ErrorMessage` viser årsaken, og Logic App-kjøringen avsluttes som `Failed`. Runbooken gjentar alle kontrollene når den gir tilgangen. Logic Appen godtar bare jobbstatus `Completed`, både for kontrollen og for tildelingen.

Dersom deployment-parameteren `guestEntraGroup` er satt, legger `AddGuestToSite` hver invitert gjest til i den angitte Entra ID-gruppen. Verdien kan være gruppens objekt-ID eller et entydig visningsnavn. Feil ved gruppeoppslag eller medlemskap gjør gjesteforespørselen mislykket.

#### E-posten til gjesten

E-posten skal stemme med tilgangen gjesten har fått. `AddGuestToSite` avslutter derfor med å finne ut hva gjesten kan åpne, og skriver resultatet som JSON etter `##RESULT##` på siste utdatalinje:

```json
{ "siteAccess": false, "links": [{ "title": "Tegninger", "url": "https://contoso.sharepoint.com/sites/prosjekt/Tegninger" }] }
```

| Felt         | Betydning                                                                                             |
| ------------ | ----------------------------------------------------------------------------------------------------- |
| `siteAccess` | `true` når gjesten kan åpne selve området: medlemskap i Microsoft 365-gruppen, eller en SharePoint-gruppe med rettigheter på området. |
| `links`      | Bibliotek og lister med egne rettigheter der gruppen har en rettighet. Fylles bare ut når `siteAccess` er `false`. |

«Begrenset tilgang» (`RoleTypeKind` 1 og 9) teller ikke som tilgang, fordi SharePoint legger den til automatisk på overordnede nivåer. Skjulte lister og `_catalogs` tas ikke med. Innhold som er delt på mappe- eller filnivå, listes ikke.

`ProcessGuestRequest` henter jobbens utdata og velger e-post:

| Resultat                              | Handling                                                                                   |
| ------------------------------------- | ------------------------------------------------------------------------------------------ |
| `siteAccess` er `true`, ny gjest      | `Send_guest_invitation_email` med innløsningslenken, som sender gjesten videre til området. |
| `siteAccess` er `true`, kjent gjest   | `Send_site_access_email` med lenke til området.                                            |
| `siteAccess` er `false`, `links` fylt | `Send_library_access_email` med lenke til hvert bibliotek.                                 |
| `siteAccess` er `false`, `links` tom  | Ingen e-post.                                                                              |

I e-posten med biblioteklenker brukes ikke innløsningslenken, fordi den sender gjesten til områdets forside. En ny gjest godtar i stedet gjestetilgangen ved første innlogging via en av biblioteklenkene. Innløsningslenken ligger fortsatt i `InviteRedeemUrl` og kan kopieres fra statuslisten.

Finner ikke Logic Appen `##RESULT##` i utdataene, for eksempel fordi runbooken er eldre enn Logic Appen, lenker e-posten til området som før.

Retry oppretter en ny `Pending`-rad med `GuestId` fra den gamle, og flytter den mislykkede raden til SharePoint-papirkurven. Dette er nødvendig fordi Logic App-triggeren reagerer på nye elementer, men betyr at den opprinnelige raden ikke blir liggende i aktiv listehistorikk.

### Fjerning av gjester

«Gjester med tilgang» lar eieren se og fjerne gjester. Fjerningen følger samme mønster som invitasjonen: webdelen skriver et element, og en Logic App og en runbook gjør arbeidet. Oppsettet står i [Konfigurasjonsveiledningen](./Configuration-guide.md#merknad-fjerning-av-gjester), og kolonnene i [Datalagre](./Data-stores.md#guest-removals).

#### Når listen vises

Webdelen viser listen når alt dette stemmer:

- Brukeren eier området.
- Egenskapen `showGuestAccess` er på, og siden ligger ikke på et underområde.
- `EnableGuestRemoval` er `true` i `Provisioning Request Settings`.
- Brukeren kan lese `Guest Removals`.

Ellers er webdelen som før, uten feilmelding. Innstillingene leses uten cache, så en endring gjelder neste gang siden lastes.

#### Hvor gjestene kommer fra

- **Brukerlisten på området** (`siteusers`) er hovedkilden. En bruker med `#ext#` i brukernavnet er en gjest. Brukerlisten gir også SharePoint-gruppene.
- **`Guest Requests`** gir selskap, «Invitert» og «Invitert av», og hvem som er invitert til Microsoft 365-gruppen. Inviterte gjester som ikke står i brukerlisten ennå, vises også.
- **`Guest Removals`** gir resultatet av fjerningene. En gjest som er borte fra området, men der den siste fjerningen ikke er fullført, har en rad i 30 dager.

Alle som kan bestille, kan skrive elementer i begge listene, også om områder og gjester de ikke har noe med å gjøre. Radene, resultatet og **Prøv igjen** bygger derfor bare på elementer som sist er endret av en annen enn den som opprettet dem, eller som brukeren selv har opprettet. På et element som er behandlet, er det Logic Appen som har endret det sist. En fjerning en annen eier har bedt om, vises derfor på raden først når den er ferdig. «Fjernede gjester» viser alle elementene.

Webdelen leser ikke medlemmene i Microsoft 365-gruppen, fordi det krever en ny Graph-tillatelse. En gjest som er lagt til i Teams og aldri har åpnet området, vises derfor ikke.

#### Flyten ved fjerning

```mermaid
sequenceDiagram
    participant User as Eier
    participant App as InviteGuests
    participant List as Guest Removals
    participant Logic as ProcessGuestRemoval
    participant Runbook as RemoveGuestFromSite
    participant Graph as Microsoft Graph

    User->>App: Velger gjest og omfang
    App->>List: Opprett Pending
    List->>Logic: Ny Pending-rad oppdages
    Logic->>Graph: Hent gruppene til gjesten
    Logic->>Runbook: Start med element-ID og grupper
    Runbook->>Runbook: Kontroller, fjern og les tilgangen tilbake
    Runbook-->>Logic: Resultat og deleteAccount
    opt deleteAccount er true
        Logic->>Graph: Slett kontoen
    end
    Logic->>List: Removed, PartiallyRemoved eller Failed
```

[`ProcessGuestRemoval`](./Source/ARMTemplates/LogicApps/processguestremoval.json) poller nye elementer hvert minutt. Den henter gruppene med `transitiveMemberOf`, så grupper gjesten er i via en annen gruppe, kommer med. Feiler oppslaget, fortsetter fjerningen med gruppene som ukjente. Da beholder runbooken den felles gjestegruppen og kontoen.

Webdelen leser listen på nytt hvert 30. sekund mens en fjerning venter på svar. Etter en time uten svar viser webdelen fjerningen som mislykket, og eieren kan prøve igjen. Statusen i `Guest Removals` er da fortsatt `Pending`.

#### Hva som fjernes

| `RemovalScope` | Valg i webdelen | Hva [`RemoveGuestFromSite.ps1`](./Source/Runbooks/RemoveGuestFromSite.ps1) fjerner |
| --- | --- | --- |
| `SPGroup` | Fra gruppen «…» | Medlemskapet i SharePoint-gruppen i `SPGroupName`. |
| `M365Group` | Fra Microsoft 365-gruppen | Medlemskapet i områdets Microsoft 365-gruppe, både som medlem og eier. |
| `Site` | Fra hele området | Medlemskapet i Microsoft 365-gruppen, medlemskapet i gruppene for delingslenker (`SharingLinks.*`) og brukeren på området med alle grupper og direkte tillatelser. Deretter den felles gjestegruppen, se [under](#den-felles-gjestegruppen). |
| `Account` | Fra hele virksomheten | Som `Site`, på alle kjente områder. Deretter resten av gruppene, og til slutt kontoen. Stemmer ikke [vilkårene](#når-kontoen-kan-slettes), er dette det samme som `Site`. |

Har ikke gjesten tilgangen fra før, blir resultatet `Removed`. En fjerning kan derfor kjøres flere ganger.

Det er ikke prøvd i en tenant at personlige delingslenker slutter å virke. Se [begrensningene](./Data-access-security.md#kjente-begrensninger-ved-fjerning-av-gjester).

#### Kontroll før fjerningen

Runbooken stoler ikke på elementet, av samme grunn som `AddGuestToSite`. Den leser det selv og avviser fjerningen når ett av disse punktene ikke stemmer:

| Kontroll | Hva runbooken krever |
| --- | --- |
| Funksjonen er slått på | `EnableGuestRemoval` er `true`. For `Account` må også `EnableGuestAccountDeletion` være `true`. Mangler raden, eller finnes den to ganger med ulik verdi, er funksjonen av. |
| Elementet er uendret | Område, gjest, omfang og gruppe er de samme som Logic Appen leste. |
| Den som opprettet elementet, eier området | Samme eierkontroll som i `AddGuestToSite`, se [Kontroll på serversiden](#kontroll-på-serversiden). |
| Målområdet er et vanlig område | Ikke OneDrive, SharePoint-administrasjonssenteret, en app-katalog, Bestillingsportalen-området eller et underområde. |
| Brukeren er gjest | `userType` er `Guest` i Entra ID. Interne brukere kan aldri fjernes. |
| Tittelen er gjesten | `Title` er en adresse til kontoen: `mail`, en av `otherMails`, UPN-en eller adressen UPN-en er laget av. En gjest som er invitert med et alias, godtas også når aliaset er `Title` på et element i `Guest Requests` med status `Invited`, riktig `GuestId` og en annen `Editor` enn `Author`. Ellers avvises fjerningen med `does not match the guest account`. Uten denne kontrollen kunne et forfalsket element vise én gjest og få eieren til å fjerne en annen. |
| Gruppen kan velges | Gruppen i `SPGroupName` finnes på området. Gruppene SharePoint selv lager for delingslenker og begrenset tilgang, avvises. |

En avvist fjerning får status `Failed` med årsaken i `ResultMessage`. Da er ingenting fjernet.

Finnes ikke kontoen lenger i Entra ID, kan ikke gjesten kontrolleres. Runbooken fjerner da ingenting. Den svarer `Removed` når området ikke har noen bruker med innloggingen eller adressen til gjesten, og ellers `PartiallyRemoved` med henvisning til administrator. Det gjelder bare når Graph svarer at brukeren ikke finnes. Andre feil i oppslaget gir `Failed`.

#### Den felles gjestegruppen

Er `guestEntraGroup` satt, legges alle inviterte gjester i en felles gruppe. Med omfanget `Site` tar runbooken gjesten ut av den bare når den ikke finner annen tilgang. Gjesten blir værende i gruppen når ett av disse punktene stemmer:

- Gjesten har tilgang til et annet område i `Guest Requests` med status `Invited`, eller `Failed` med ID-en til gjesten. En forespørsel kan feile etter at gjesten har fått tilgang. Runbooken sjekker tilgangen på området, ikke bare i listen.
- Gjesten er med i en annen Microsoft 365-gruppe.
- Et av områdene, eller gruppene til gjesten, kunne ikke leses.
- En invitasjon til gjesten er under behandling, til dette området eller et annet. Det er elementer i `Guest Requests` med status `Pending` og `GuestId` eller en adresse til gjesten. Et element som har vært `Pending` i mer enn et døgn, regnes som forlatt.
- Gjesten har fått en ny invitasjon mens fjerningen pågikk. Runbooken leser `Guest Requests` på nytt etter fjerningen.
- Noe av tilgangen til området er ikke fjernet.

Resultatet sier da at gjesten fortsatt har fellestilgang, og hvorfor. Det hindrer ikke status `Removed`. Med omfangene `SPGroup` og `M365Group` vurderer ikke runbooken gruppen. Er gjesten i gruppen bare via en annen gruppe, kan ikke runbooken gjøre noe med det, og resultatet henviser til administrator. Ett unntak: er `guestEntraGroup` områdets egen Microsoft 365-gruppe, fjernes gjesten fra den når eieren velger `M365Group` eller `Site` der.

#### Når kontoen kan slettes

Runbooken gjør alle kontrollene før den fjerner noe, og ser etter nye invitasjoner på nytt etterpå. Kontoen slettes bare når alt dette stemmer:

- Eieren eier alle de kjente områdene gjesten har tilgang til, også dem gjesten bare når via Microsoft 365-gruppen på området eieren står på. Kjente områder er de som står i `Guest Requests` med status `Invited`, eller `Failed` med ID-en til gjesten. Alle må kunne kontrolleres, og ingen av dem kan være et område runbooken aldri behandler, for eksempel OneDrive eller Bestillingsportalen-området.
- Gruppene til gjesten kunne leses, og `guestEntraGroup` viser til nøyaktig én gruppe når den er satt.
- Ingen invitasjon til gjesten er under behandling, og ingen ny er kommet mens fjerningen pågikk, se [over](#den-felles-gjestegruppen).
- Eieren eier alle Microsoft 365-gruppene gjesten er med i, eller områdene de hører til.
- Gjesten er ikke med i noen annen gruppe i Entra ID enn den felles gjestegruppen. Medlemskap via en annen gruppe teller. En dynamisk gruppe, for eksempel «alle gjester», stopper derfor også slettingen.
- Ingen annen gjestebruker på områdene har samme e-postadresse.
- Bestillingsportalen opprettet kontoen. En konto som fantes fra før, slettes aldri. Beviset er et element i `Guest Requests` der alt dette stemmer:
  - `Status` er `Invited`, og `GuestId` er ID-en til gjesten.
  - `InviteRedeemUrl` har en verdi.
  - Elementet er sist endret av en annen enn den som opprettet det. På et ekte element er det Logic Appen.
  - Kontoen ble opprettet etter elementet, og innen ett døgn.

Stemmer ikke alt, fjernes gjesten bare fra området eieren står på. Status blir `PartiallyRemoved`. `ResultMessage` sier hvorfor kontoen ikke er slettet, og ber eieren kontakte administrator. Begrunnelsen nevner ikke navn på områder eller grupper, fordi eieren kanskje ikke kjenner til dem.

Stemmer alt, fjerner runbooken gjesten fra områdene og gruppene, og leser tilgangen tilbake. Bare når ingenting er igjen, svarer den `deleteAccount: true`. Logic Appen sletter da kontoen med ID-en runbooken kontrollerte, aldri med en verdi fra elementet.

#### Resultatet av fjerningen

Runbooken skriver resultatet som JSON etter `##RESULT##` på siste utdatalinje. Logic Appen leser bare den siste linjen, og bare når jobben har status `Completed`.

| Status | Når |
| --- | --- |
| `Removed` | Tilgangen er lest tilbake og er borte. |
| `PartiallyRemoved` | Noe er igjen eller kunne ikke kontrolleres, eller kontoen ble ikke slettet. |
| `Failed` | Fjerningen ble avvist, jobben stoppet, eller den ga ikke noe resultat. |

Meldingen starter med adressen til kontoen som ble behandlet, så eieren ser hvem det gjelder. Den sier også fra om dette, uten at det endrer statusen:

- En invitasjon til området er under behandling og kan gi tilgangen tilbake.
- Området er delt med «Alle» (`c:0(.s|true`). Det gjelder omfangene `Site` og `Account`. «Alle unntatt eksterne brukere» omfatter ikke gjester og gir ingen melding.

Slutter `ResultMessage` med «Kontakt administrator.», kan ikke et nytt forsøk hjelpe. Webdelen viser da ikke **Prøv igjen**. Knappen lager et nytt element, og det gamle blir stående som logg.

## 10. `InviteGuests`-egenskaper

### Generelt

| Egenskap                | Betydning                                |
| ----------------------- | ---------------------------------------- |
| `title`, `description`  | Webdelens overskrift og introduksjon.    |
| `displayMode`           | `inline`: listen «Invitasjoner» er åpen når siden åpnes. `dialog`: listen er lukket. |
| `inviteMode`            | Én eller flere gjester.                  |
| `guestRequestSiteUrl`   | Området som inneholder `Guest Requests`. |
| `guestRequestListTitle` | Listenavn; standard er `Guest Requests`. |
| `showGuestAccess`       | Viser «Gjester med tilgang». Standard er på, men listen vises bare når `EnableGuestRemoval` er `true`. |

Egenskapen `inviteAccessLevel` er fjernet i 1.3.0. Bare eiere av området kan invitere gjester. Andre brukere av området ser en melding om det i stedet for skjemaet. Feiler tilgangssjekken, for eksempel for en gjest, viser webdelen ingenting. Sider som har lagret en annen verdi for `inviteAccessLevel`, oppfører seg på samme måte.

### Profil og rolle

| Egenskap                   | Betydning                                           |
| -------------------------- | --------------------------------------------------- |
| `perGuestProfileMode`      | Per-gjest profil deaktivert, valgfri eller påkrevd. |
| `perGuestRoleMode`         | Per-gjest rolle deaktivert, valgfri eller påkrevd.  |
| `defaultM365GroupRole`     | `Member` eller `None`.                              |
| `lockM365GroupRole`        | Hindrer brukerendring.                              |
| `showM365GroupRoleSection` | Viser eller skjuler M365-rolle.                     |

### SharePoint-grupper

| Egenskap                                  | Betydning                                                      |
| ----------------------------------------- | -------------------------------------------------------------- |
| `defaultSpGroupAction`                    | Standard gruppehandling.                                       |
| `defaultSpGroupName`, `presetSpGroupName` | Standard eller låst gruppenavn.                                |
| `showSpActionNone`                        | Viser valget Ingen.                                            |
| `showSpActionAddToExisting`               | Viser eksisterende gruppe.                                     |
| `showSpActionCreateNew`                   | Viser opprett ny gruppe.                                       |
| `showSpActionPreset`                      | Viser forhåndsvalgt gruppe.                                    |
| `spGroupActionOrder`                      | Rekkefølge for gruppehandlingene.                              |
| `defaultSpPermissionLevel`                | Tillatelsesnivå for ny gruppe.                                 |
| `autoSelectVisitorGroup`                  | Bruker områdets Visitors-gruppe som standard.                  |
| `lockSpGroupAction`                       | Hindrer brukerendring.                                         |
| `showSPGroupSection`                      | Viser eller skjuler SharePoint-gruppevalg.                     |
| `hiddenSpGroups`, `allowedSpGroups`       | Deny-/allow-lister for tilgjengelige grupper. Skjuling vinner. |
| `fixedRoleGroups`                         | Faste roller som vises øverst i gruppevalget, f.eks. `Ekstern prosjektleder`. |

Gruppevalget viser navnene uten prefikset «<områdetittel> – ». Når området har faste roller eller parter, deles listen i seksjonene «Faste roller», «Samarbeidsparter» og «Andre grupper». Parter er grupper med markøren `Samarbeidspart: <type>.` fra Samarbeidsparter, og typen vises ved navnet. Rollen «Begrenset tilgang» (Limited Access) vises ikke, uansett språk.

URL-parameteren `?inviteGroup=<gruppe-ID>` åpner panelet med gruppen valgt, hvis den er blant gruppene i valget. Samarbeidsparter bruker den i knappen «Inviter gjester».

### Status og forhåndsvisning

| Egenskap                      | Betydning                               |
| ----------------------------- | --------------------------------------- |
| `showAccessPreview`           | Viser beregnet tilgang før innsending.  |
| `showStatusSummary`           | Viser merker for venter og feilet ved overskriften «Invitasjoner». |
| `showCopyRedeemUrl`           | Tillater kopiering av innløsningslenke. |
| `showRetryButton`             | Tillater ny forespørsel ved feil.       |
| `showColumnM365Role`          | Viser M365-rolle i status.              |
| `showColumnSPGroupAction`     | Viser gruppehandling i status.          |
| `showColumnSPGroupName`       | Viser gruppenavn i status.              |
| `showColumnSPPermissionLevel` | Viser tillatelsesnivå i status.         |
| `showColumnRequestedBy`       | Viser hvem som sendte invitasjonen i status. Standard er på. |
| `showColumnCreated`           | Viser når invitasjonen ble sendt i status. Standard er på. |

### Kolonner i «Gjester med tilgang»

Alle unntatt `showGuestColumnCompany` er på som standard, også på sider som er lagret før egenskapene kom. Gjesten og «Fjern» vises alltid.

| Egenskap                   | Betydning                             |
| -------------------------- | ------------------------------------- |
| `showGuestColumnCompany`   | Viser selskapet. Standard er av.      |
| `showGuestColumnAccess`    | Viser hva gjesten har tilgang via.    |
| `showGuestColumnInvited`   | Viser når gjesten ble invitert.       |
| `showGuestColumnInvitedBy` | Viser hvem som inviterte gjesten.     |

## 11. `ExternalParties`-arkitektur (Samarbeidsparter)

Samarbeidsparter gir eierne av et prosjektområde oversikt over eksterne parter og tilgangen de har. Webdelen lar også eierne opprette parter og gi tilgang. Tilgangsmodellen er beskrevet i [stavanger-havn-pp365](https://github.com/Puzzlepart/stavanger-havn-pp365), og PowerShell-prototypene i `Demo/Tilgangsmodell` gjør de samme operasjonene. Grupper som er laget med prototypene, gjenkjennes av webdelen.

Komponent-ID er `f99f57c7-00f4-4324-9f0b-5c4d81fbdc65`, og bundelen heter `external-parties-web-part`.

### Modell

| Begrep               | I SharePoint                                                                                                                                                                                                                                              |
| -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Part                 | SharePoint-gruppe `<områdetittel> – <navn>` med beskrivelsen `Samarbeidspart: <type>. …`. Prefikset styres av `groupPrefix`.                                                                                                                              |
| Fast rolle (valgfri) | Gruppen `<prefiks><externalProjectManager>`, f.eks. Ekstern prosjektleder. Settes av malen. Webdelen viser rollen bare når gruppen finnes, og endrer bare tilgangen ved å gi gruppen Lese der en part gis tilgang og gruppen ellers ville mangle tilgang. |
| Eget bibliotek       | Dokumentbibliotek med URL fra `libraryUrl` (f.eks. `Lev{code}`), tittel fra `libraryTitle` og mappene typen har (`folders`). Beskrivelsen har samme markør som gruppen.                                                                                   |
| Tilgang              | Rolle (`Bidra` eller `Lese`) på et bibliotek eller en mappe på første nivå. Aldri på enkeltfiler og aldri til enkeltpersoner.                                                                                                                             |
| Beskyttet bibliotek  | Bibliotek i `protectedLibraries`. Vises, men kan ikke deles.                                                                                                                                                                                              |
| Hele området         | Rolletildeling på selve området (`kind: 'web'`). Gjelder alt som arver. Brytes aldri: et område som arver tilgangen (et underområde), kan ikke velges.                                                                                                    |

### Komponenter og tjenester

| Fil                                                                                                           | Ansvar                                                                                                                                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [`webparts/externalParties`](./Source/SharePointFramework/ProvisionWebParts/src/webparts/externalParties)     | Webdelsklassen: konfigurasjon med standardverdier, tjenester, property pane og Tabster-polyfill.                                                                                                                                             |
| [`components/ExternalParties`](./Source/SharePointFramework/ProvisionWebParts/src/components/ExternalParties) | `PartsOverview` (tabell), `PartyDrawer` og `EplDrawer` (lesing), `GrantDrawer` (Gi tilgang), `NewPartWizard` (Ny part), `AccessTree`, `AccessPreview` og `OperationProgress`. Alle paneler vises i én `OverlayDrawer` som alltid er montert. |
| `services/parties/PartiesService`                                                                             | Eiersjekk (`ManagePermissions` og `ManageLists`), områdeinfo og parter med antall medlemmer.                                                                                                                                                 |
| `services/parties/AccessReaderService`                                                                        | Biblioteker etter `librariesFilter`, mapper på første nivå og rolletildelinger der arven er brutt og på områdenivå. Tildelingene leses i batcher på 50.                                                                                      |
| `services/parties/accessModel`                                                                                | Rene funksjoner for effektiv tilgang (eget nivå, så biblioteket, så området).                                                                                                                                                                |
| `services/parties/accessPlanner`                                                                              | Ren funksjon som sammenligner tilgangen i dag med ønsket tilgang og lager endringer og steg.                                                                                                                                                 |
| `services/parties/partyOperations`                                                                            | Steg for ny part og for en tilgangsplan. Hvert steg sjekker tilstanden først.                                                                                                                                                                |
| `services/parties/operationRunner`                                                                            | Kjører stegene i rekkefølge, stopper ved første feil og rapporterer status per steg.                                                                                                                                                         |
| `services/parties/PartiesProvisioningService`                                                                 | SharePoint-kallene som skriver.                                                                                                                                                                                                              |
| `services/parties/ActivityLogService`                                                                         | Skjult aktivitetslogg.                                                                                                                                                                                                                       |

### Operasjoner

**Ny part:**

1. Navn og adresse kontrolleres: gruppen og biblioteket kan ikke finnes fra før uten markøren, og ingen andre biblioteker kan ha samme tittel.
2. Gruppen opprettes med `siteGroups.add`. Bare medlemmer ser medlemslisten, og den som oppretter gruppen, tas ut av den. Eiergruppen settes som eier med et CSOM-kall til `_vti_bin/client.svc/ProcessQuery` (`Group.Owner` og `Update`), og eieren leses tilbake etterpå. REST-kallet `SetUserAsOwner` brukes ikke: det svarer OK, men endrer ikke eieren når den nye eieren er en gruppe. Finnes gruppen fra før, får den eiergruppen som eier hvis den har en annen.
3. Hvis parten skal ha eget bibliotek:
   1. Biblioteket opprettes med `lists.add(<url>, …, 101)`. Deretter settes tittel og beskrivelse, og standardmappene lages. Finnes biblioteket fra før med adressen som tittel, stoppet en tidligere kjøring mellom de to kallene, og tittelen settes. En annen tittel beholdes.
   2. Arven brytes med kopi.
   3. Parten får sin rolle.
   4. Den faste rollen, hvis den finnes, får Lese hvis gruppen mangler tilgang.
   5. Lenken legges under `navigationHeading` i hurtigstartmenyen. Har parten et ikon, står det foran tittelen på lenken, for eksempel «🚚 Leverandør A (Leverandør)». Bibliotekets tittel og URL får ikke ikonet. Overskriften lages uten lenke (`http://linkless.header/`) hvis den mangler.
4. Tilgangene som er valgt i steg 2 i veiviseren, gis som i Gi tilgang under.

**Gi tilgang:** `planAccessChanges` gir stegene `breakInheritance`, `add`, `change`, `remove` og `ensureExternalProjectManager`.

- **Arv:** Valg på mål som arver fra et annet valgt mål (en mappe under et valgt bibliotek, eller et bibliotek når hele området er valgt), fjernes før planleggingen (`pruneInheritedDesired`). Treet viser dem som «Arver fra …». Arven brytes derfor bare der parten trenger egen tilgang.
- **Området:** Tilgang på området legges til, endres og fjernes uten brudd på arv og uten steg for den faste rollen.

- **Arv:** Arven brytes alltid med kopi (`breakroleinheritance(true,false)`). Den direkte Full kontroll-tildelingen SharePoint gir den som bryter arven, fjernes, med mindre brukeren har direkte tilgang på nivået over.
- **Endre:** En endring fjerner partens tildeling og legger til den nye rollen.
- **Fjerne:** En fjerning fjerner bare partens tildeling. Arven gjenopprettes ikke.

Stegene kan kjøres på nytt: det som allerede er gjort, rapporteres som «Var allerede på plass».

### Aktivitetslogg

`ActivityLogService` oppretter listen `activityLogUrl` (standard `Lists/ActivityLog`, tittel «Aktivitetslogg») første gang noe endres:

- Listen er skjult og indekseres ikke (`Hidden`, `NoCrawl`).
- Arven er brutt uten kopi, og bare eiergruppen har tilgang (Full kontroll).
- Feltene er generiske: `LogSource`, `LogAction`, `LogStatus`, `LogTargetUrl`, `LogTargetType`, `LogPrincipal`, `LogRole`, `LogDetails` og `LogCorrelationId`.
- Hvem som gjorde endringen og når, er elementets Opprettet av og Opprettet.

Feil i loggen stopper aldri operasjonen og vises ikke i webdelen.

### Tillatelser

Alle kall går til SharePoint som innlogget bruker, gjennom SPFx-konteksten. Webdelen trenger ingen API-tillatelser og ingen Azure-ressurser. Brukere som ikke er eiere, får en melding om at webdelen bare er for eiere.

Dette er en annen modell enn `InviteGuests`, som legger forespørsler i `Guest Requests` og lar Logic Apps gjøre arbeidet. Gjester inviteres fortsatt med `InviteGuests`, og det gjøres til partens gruppe. For at bare partenes grupper og Ekstern prosjektleder skal kunne velges i `InviteGuests`, settes `allowedSpGroups` til gruppeprefikset med tankestrek (`<områdetittel> – `). Filteret gir treff når gruppenavnet inneholder teksten. Bare områdets tittel ville også gitt treff på standardgruppene «<område> Owners/Members/Visitors». Se [konfigurasjonsveiledningen](./Configuration-guide.md#merknad-webdelen-samarbeidsparter).

## 12. `ExternalParties`-egenskaper

Standardverdiene er nøytrale, så webdelen virker på alle områder. En egenskap som mangler, får standardverdien. En tom verdi slår av funksjonen der det står «Tom».

| Egenskap                 | Standard                                                                             | Betydning                                                                                                                                                                                                      |
| ------------------------ | ------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `title`, `description`   | «Samarbeidsparter»                                                                   | Overskrift og introduksjon.                                                                                                                                                                                    |
| `groupPrefix`            | `{sitename} – `                                                                      | Prefiks for gruppenavn. `{sitename}` byttes med områdets tittel.                                                                                                                                               |
| `externalProjectManager` | tom                                                                                  | Fast rolle: navnet på en gruppe uten prefiks, f.eks. `Ekstern prosjektleder`. Gruppen får Lese der parter får tilgang. Tom betyr ingen fast rolle. Gruppen opprettes ikke av webdelen.                         |
| `partTypes`              | Konsulent (`Kon{code}`), Leverandør (`Lev{code}`), Intern (`Int{code}`), uten mapper | JSON med typer: `key`, `label`, `libraryTitle` (`{name}`, standard `{name} (<type>)`), `libraryUrl` (`{code}`), `folders`, `ownLibraryRole` (`Contributor` eller `Reader`) og `icon` (emoji som foreslås for nye parter av typen, valgfri). Ugyldig JSON gir standardtypene. Redigeres i en JSON-editor. |
| `protectedLibraries`     | tom                                                                                  | Biblioteker som aldri kan deles, med tittel eller URL-navn, skilt med komma, semikolon eller linjeskift.                                                                                                       |
| `librariesFilter`        | Dokumentbiblioteker unntatt kataloger, applister og skjemamaler                      | OData-filter for bibliotekene som vises.                                                                                                                                                                       |
| `navigationHeading`      | `Samarbeidsparter`                                                                   | Overskriften i hurtigstartmenyen der lenken til partens bibliotek legges. Opprettes hvis den mangler. Tom betyr ingen lenke.                                                                                   |
| `guestInvitationUrl`     | tom                                                                                  | Siden med `InviteGuests`. Lenken vises bare når siden finnes. Tom skjuler lenken.                                                                                                                              |
| `allowSiteAccess`        | på                                                                                   | Viser «Hele området» nederst i treet, slik at en part kan få Lese eller Bidra på området. Tilgangen gjelder alt som arver. Av skjuler valget, men eksisterende tilgang på området vises og kan fjernes.         |
| `allowIcons`             | på                                                                                   | Lar eierne velge et ikon (emoji) for en part i «Ny part» og med «Endre ikon». Av skjuler valget, og nye parter får ikke ikon, heller ikke det typen foreslår. Ikoner som finnes fra før, vises fortsatt. |
| `activityLogUrl`         | `Lists/ActivityLog`                                                                  | Områderelativ URL til aktivitetsloggen.                                                                                                                                                                        |

## 13. Caching og konsistens

| Cache               | Innhold                                                  | Levetid                                |
| ------------------- | -------------------------------------------------------- | -------------------------------------- |
| PnPjs `SPFI`-map    | Én klient per absolutt mål-URL                           | Webdelinstansens levetid               |
| PnPjs session-cache | `ProjectProvision`-innstillinger, typer, maler og merker | Nettleserøkt                           |
| `sessionStorage`    | `bp_ProvisionUrls`                                       | Nettleserøkt                           |
| `localStorage`      | Valgt Teams-instans                                      | Til brukeren bytter eller data slettes |

Bestillinger, gjesteforespørsler og fjerninger av gjester session-caches ikke. De hentes på nytt ved eksplisitt oppdatering eller refetch. Fjerninger som venter på svar, hentes også hvert 30. sekund. `TeamsAppConfig.json` lastes separat fra SharePoint og omfattes heller ikke av tabellen.

Backend bruker polling, normalt med ett minutts intervall. UI og backend er derfor eventual consistent: en ny eller endret rad kan bruke tid før neste prosess starter.

## 14. Feilhåndtering og observabilitet

Klienten bruker lokaliserte feiltekster og toast-varsler for tilgangsfeil, navnekonflikt, brukeroppløsning og generell lagringsfeil. Ufullstendige bestillingsrader forsøkes ryddet bort når personfelt ikke kan løses.

Logic Apps skriver terminale feilstatuser og `StatusReason`, `ErrorMessage` eller `ResultMessage` tilbake til SharePoint. `ConfigureSpace` registrerer `Succeeded`, `Skipped` eller `Failed` for hvert konfigurasjonssteg og samler feil før jobben avsluttes.

Det finnes ingen Application Insights-integrasjon eller strukturert klienttelemetri. Klientdiagnostikk er i hovedsak `console.log`, `console.warn` og `console.error`. `RequestKey` opprettes, men eksponeres ikke som en samlet korrelasjons-ID i brukergrensesnittet.

Operativ feilsøking er beskrevet i [Feilhåndtering](./Error-handling.md) og [`Source/Diagnostics/README.md`](./Source/Diagnostics/README.md).

## 15. Bygg, test og pakking

Kjør fra `Source/SharePointFramework/ProvisionWebParts`:

```sh
nvm use
npm install
npm start
npm test
npm run lint:check
npm run prettier:check
npm run build
```

| Kommando                 | Resultat                                            |
| ------------------------ | --------------------------------------------------- |
| `npm start`              | Starter Heft-utviklingsserveren på HTTPS port 4321. |
| `npm test`               | Kjører Heft/Jest-testene.                           |
| `npm run lint:check`     | Kjører ESLint uten å endre filer.                   |
| `npm run prettier:check` | Kontrollerer formatering.                           |
| `npm run build`          | Ren produksjonstest og `package-solution`.          |

Pakken bygges til:

```text
Source/SharePointFramework/ProvisionWebParts/sharepoint/solution/bp-provision-web-parts.sppkg
```

Løsningen bruker `skipFeatureDeployment: true` og kan distribueres tenant-wide. Den ber SharePoint om den delegerte Graph-tillatelsen `User.ReadBasic.All`.

Testdekningen er begrenset til et lite antall rene hjelpefunksjoner, blant annet instansoppløsning, minimum antall eiere og aliasberegning. React-flyter, tjenester, Logic App-kontrakter og runbook-grenser har ikke tilsvarende enhetstestdekning. Repoet har ingen CI; releasebygg og tenantverifisering utføres manuelt.

Se [CONTRIBUTING](./CONTRIBUTING.md) for lokal utvikling.

## 16. Distribusjon

[`deploy.ps1`](./Source/Scripts/deploy.ps1) finner SPFx-prosjekter under `Source/SharePointFramework`, kjører produksjonsbygg og publiserer `.sppkg` til tenantens appkatalog med overwrite, publish og tenant-wide deployment.

Viktige forhold:

- Node.js kreves dersom `-SkipSPFxDeploy` ikke brukes.
- Byggfeil registreres, men øvrig Azure-deploy kan fortsette. Kontroller derfor deploy-oppsummeringen.
- Teams-pakken bygges som `bestillingsportalen-teams-app.zip`. `deploy.ps1` bygger den for hver tenant: plassholderen `{sharePointHost}` i `validDomains` i `teams/manifest.json` byttes ut med tenantens SharePoint-vert. Teams admin center godtar ikke jokertegn der. Pakken er ikke med i installasjonspakken.
- Automatisk publisering til Teams krever `AppCatalog.ReadWrite.All`; ellers lastes zip-filen opp manuelt.
- Teams-manifestet inneholder `ProjectProvision`, ikke en egen `InviteGuests`-app.
- SPFx-pakkens, Teams-manifestets og repoets versjonsverdier har ulike kilder. Deploy-skriptet setter Teams-versjonen fra solution-versjonen ved pakking.

Full installasjon er beskrevet i [Installasjonsveiledningen](./Deployment-guide.md), og oppsett etter installasjon i [Konfigurasjonsveiledningen](./Configuration-guide.md).

## 17. Tilpasningspunkter

| Tilpasning                               | Plassering                                                          |
| ---------------------------------------- | ------------------------------------------------------------------- |
| Globale funksjonsflagg og standarder     | `Provisioning Request Settings`                                     |
| Områdetyper, målgrupper og typeverdier   | `Provisioning Types`                                                |
| Globale felt og rekkefølge               | `fields` i webdelkonfigurasjonen                                    |
| Typeavhengige feltetiketter og krav      | `typeFieldConfigurations`                                           |
| Teams-konfigurasjon                      | `SiteAssets/TeamsAppConfig.json`                                    |
| SharePoint-spesifikk webdelkonfigurasjon | Property pane på siden                                              |
| Kundespesifikke provisjoneringssteg      | `CustomerSpecific`-runbooken i Azure                                |
| Lokalisering                             | [`src/loc`](./Source/SharePointFramework/ProvisionWebParts/src/loc) |
| PnP-maler og listeskjema                 | [`Source/Templates`](./Source/Templates)                            |

Rediger alltid TypeScript-kilden under `src`, ikke genererte JavaScript-filer.

## 18. Kjente begrensninger og vedlikeholdspunkter

Følgende punkter beskriver dagens implementasjon, ikke bare planlagt funksjon:

1. **Intern kanal har ingen standard backend-handling.** Flagget videresendes, men `ConfigureSpace` oppretter eller fjerner ingen kanal.
2. **Intern kanal er skjult og deaktivert som standard.** Både feltdefinisjon, globale innstillinger og `readOnlyGroupLogic` må harmonere for at brukeren skal kunne velge den.
3. **Statusfilter er ikke implementert.** Søk og sortering fungerer, men filterkommandoen er deaktivert.
4. **Innstillingsredigering er ikke implementert.** `ProvisionSettings` er i praksis skrivebeskyttet.
5. **Typekonfigurasjon er additiv.** Den kan skjule og kreve flere felt, men ikke oppheve `hidden` eller `required` fra grunnfeltet.
6. **Teams-konfigurasjon valideres bare syntaktisk.** Ukjente eller ugyldige egenskaper kan lagres så lenge JSON-en er gyldig.
7. **Graph-oppslagsfeil tolkes som ikke funnet.** Tillatelses- eller tjenestefeil i gjesteoppslaget kan derfor se ut som en ny bruker.
8. **Status er ikke sanntid.** SharePoint-triggerne poller og gir forsinkelse.
9. **Gjeste-retry flytter originalen til papirkurven.** Dette kan påvirke hvordan aktiv listehistorikk leses. Har en annen eier sendt originalen, blir den liggende, fordi brukerne bare kan slette egne elementer.
10. **Klienttelemetri er begrenset.** Det finnes ingen sentral klientlogging eller Application Insights-korrelasjon.
11. **Automatisert testdekning er smal.** De viktigste integrasjonsgrensene verifiseres primært gjennom reelle tenanttester.
12. **Statuskolonnenes wrapper-defaults avviker fra komponent-defaults.** Manglende lagrede egenskaper for enkelte gjestekolonner tolkes som `false` av webpart-wrapperen.
13. **`InviteGuests` leveres ikke som egen Teams-appfane.** SPFx-manifestet støtter Teams-hosting, men den pakkede personlige Teams-appen eksponerer bare `ProjectProvision`.
14. **Fjerning av gjester ser ikke all tilgang.** Den bygger på kjente områder og grupper. Se [begrensningene](./Data-access-security.md#kjente-begrensninger-ved-fjerning-av-gjester).

Tekniske feil bør vurderes opp mot [Feilhåndtering](./Error-handling.md), mens sikkerhetsendringer alltid må vurderes mot [Datatilgang og sikkerhet](./Data-access-security.md).

## 19. Relatert dokumentasjon

- [Brukerveiledning for appen](./App-brukerveiledning.md)
- [Teknisk løsningsbeskrivelse](./Teknisk-losningsbeskrivelse.md)
- [Datalagre](./Data-stores.md)
- [Datatilgang og sikkerhet](./Data-access-security.md)
- [Installasjonsveiledning](./Deployment-guide.md)
- [Konfigurasjonsveiledning](./Configuration-guide.md)
- [Godkjenningsflyt](./Approval-flow.md)
- [Feilhåndtering](./Error-handling.md)
- [Retningslinjer for bidrag](./CONTRIBUTING.md)
