# Oppgradere Bestillingsportalen

Denne veiledningen forklarer hvordan du oppgraderer en eksisterende Bestillingsportalen-installasjon for å få den nyeste funksjonaliteten og feilrettinger uten å bygge opp miljøet på nytt eller miste eksisterende data.

## Oversikt

Oppgraderingsprosessen lar deg:

- Anvende de nyeste PnP-mal-oppdateringene (feltdefinisjoner, content types, views osv.)
- Oppdatere alle Logic App-ene med de nyeste arbeidsflyt-forbedringene, pekt på områdets faktiske URL og liste-ID-er
- Bygge og publisere SPFx-løsninger (f.eks. `InviteGuests`-webdelen) til tenant app-katalog
- Registrere installasjonen i tenant-registeret `bp_ProvisionUrls` (storage entity) som webdelene og Teams-appen bruker til å finne området — eksisterende miljøer uten registeret får det opprettet ved første re-deploy; frem til da gjelder standard-URL-en `/sites/bestillingsportalen` som før. Skrivingen krever at NoScript er av på app-katalogen, så `deploy.ps1` slår det midlertidig av og på igjen etterpå. Feiler registreringen likevel, skriver skriptet ut en `WARNING` med kommandoene for manuell registrering
- Beholde alle eksisterende listedata (provisioning types, innstillinger, bestillinger osv.)
- Minimere nedetid og konfigurasjonsendringer

## Oppgradere til 1.3.2: egen Teams-kanal per områdetype

Fra 1.3.2 brukes kolonnen `Teams Channel ID` i `Provisioning Types`. Har en type en verdi der, går godkjenningskortet for bestillinger av typen til den kanalen, og ikke til `TeamsChannelID` i `Provisioning Request Settings`. Kolonnen har ligget i malen siden før 1.0.0 uten å være i bruk.

**Før oppgraderingen:** Se på `Teams Channel ID` på typene. Tøm feltet på typer som skal bruke standardkanalen. Er feltet tomt på alle typer, endrer oppgraderingen ingenting.

`./deploy.ps1 -Upgrade` deployer den nye versjonen av `ProcessApprovalRequest`. Den legger også til kolonnen `Teams Team ID` når du svarer `y` på spørsmålet om å anvende malen. Uten kolonnen må kanalene ligge i teamet i `TeamsTeamID`.

**Hadde dere tilpasset Power Automate-flyten med kanal per type?** Slo flyten opp `Teams Channel ID` i `Provisioning Types`, dekker 1.3.2 det samme. Flyten kan ha brukt `InternalTitle`. `ProcessApprovalRequest` bruker både tittelen og `InternalTitle`, så hver type må ha sin egen verdi i `Teams Channel ID`.

Kjør `Test-Installation.ps1` etterpå. Punktet `SharePoint: approval channels per type` viser kanalene som er i bruk. Se [Godkjenningsflyt](./Approval-flow.md#egen-kanal-per-områdetype).

## Oppgradere til 1.3.0: bare godkjente bestillinger provisjoneres

1.3.0 retter sikkerhetsmeldingen GHSA-hqv3-3828-74v5. En bruker som kunne sende inn bestillinger, kunne få et område eller team opprettet uten godkjenning ved å sette status til `Approved` direkte i `Provisioning Requests`. Fra 1.3.0 provisjoneres bare bestillinger som `ProcessApprovalRequest` eller en eier av området har godkjent i listen (innholdsgodkjenning). Se [Godkjenningsflyt](./Approval-flow.md#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres).

`./deploy.ps1 -Upgrade` gjør dette:

- Slår på innholdsgodkjenning på `Provisioning Requests`, med utkast synlige for alle som kan lese listen. Dette skjer også når du svarer `n` på spørsmålet om å anvende malen, og med `-SkipSharepointSite`. Uten innholdsgodkjenning provisjonerer `ProcessProvisionRequest` ingen bestillinger.
- Slår på elementnivåtillatelser: alle med tilgang kan lese alle bestillinger, men bare redigere og slette sine egne.
- Bytter `Edit` (Redigere) ut med `Contribute` (Bidra) på listen for alle unntatt eierne og medlemmene av området. Det gjelder bare når listen har egne tillatelser, slik [Konfigurasjonsveiledningen, Steg 2](./Configuration-guide.md#steg-2-dele-sharepoint-området) beskriver. Tillatelser over `Edit`, for eksempel `Full Control`, endres ikke, men gir `WARNING` i oppsummeringen.
- Deployer de nye versjonene av `ProcessApprovalRequest` og `ProcessProvisionRequest`, og webdelen. Webdelen sender inn med status `Submitted` også når `EnableAutoApproval` er på.

Dette blir ikke endret:

- **Eksisterende bestillinger.** Skriptet skriver ikke til noen bestilling. Når innholdsgodkjenning slås på, får elementene som alt er i listen, godkjenningsstatus Godkjent. Bestillinger med status `Space Created`, `Space Creation Failed` eller `Rejected` blir stående som de er.
- Områder og team som alt er opprettet.

Gjør dette etter oppgraderingen:

1. **Se oppsummeringen** etter linjen `Provisioning Requests: content approval and permissions`. Står den som `FAILED`, er innholdsgodkjenning ikke slått på. Slå den på for hånd: Listeinnstillinger → Versjonsinnstillinger → «Krev innholdsgodkjenning for innsendte elementer» = Ja, og «Hvem skal se utkastelementer» = alle som kan lese elementer. Står linjen som `WARNING`, ser du hvem som har tillatelser over `Contribute`.
2. **Godkjenninger som var i gang.** En godkjenningskjøring som startet før oppgraderingen, kjører ferdig med den gamle versjonen av `ProcessApprovalRequest`. Den setter status `Approved`, men godkjenner ikke bestillingen i listen, så bestillingen blir ikke provisjonert. Skriptet sier fra hvis det sto bestillinger i `Submitted` eller `Pending Approval`. Gjør ett av dette for hver av dem:
   - Sett bestillingen tilbake til `Submitted`. Da starter en ny godkjenningsrunde.
   - Vent til godkjenneren har godkjent den, og godkjenn den deretter i listen: merk bestillingen, velg **Godkjenn/avvis** og **Godkjent**.
3. **Kjør `Test-Installation.ps1`.** Den sjekker innholdsgodkjenning, elementnivåtillatelser og tillatelsene til sluttbrukerne. Den lister også bestillinger som har status `Approved`, men ikke er godkjent i listen. Se på versjonshistorikken før du godkjenner en slik bestilling: bestilleren kan selv ha satt status `Approved`.
4. **`EnableAutoApproval` og eldre webdel.** En nettleser som fortsatt har den gamle webdelen, sender inn bestillinger med status `Approved` når `EnableAutoApproval` er på. De blir ikke provisjonert. Sett dem til `Submitted`, så godkjenner `ProcessApprovalRequest` dem automatisk.
5. **Arver listen tillatelsene fra området?** Da endrer ikke skriptet tillatelsene. Følg [Konfigurasjonsveiledningen, Steg 2](./Configuration-guide.md#steg-2-dele-sharepoint-området), og gi sluttbrukerne `Contribute` på listen.
6. **Teams-maler.** `ProcessProvisionRequest` slår nå opp malen i `Teams Templates` og bruker raden derfra, ikke verdien på bestillingen. Er raden en Admin Center-mal, opprettes teamet fra malen. Ellers klones teamet med `Template Id` på raden. En bestilling med en mal som ikke står i listen, får status `Space Creation Failed`. Sjekk at malene for kloning står i listen med gruppe-ID-en til teamet i `Template Id` og `Admin Center Template` = Nei. Se [Teams Templates](./Teams-templates.md).

## Oppgradere til 1.3.0: det som ikke brukes, fjernes

1.3.0 fjerner innstillinger, kolonner og en liste som ingen del av løsningen leser. Malen kan ikke fjerne noe fra en installasjon som finnes. Derfor kjører `deploy.ps1` skriptet `Source/Scripts/PostDeploy/1.3.0.ps1` til slutt i oppgraderingen. Det kjører når installasjonen er stemplet med en eldre versjon enn 1.3.0, eller ikke er stemplet.

Skriptet fjerner dette:

- 19 rader i `Provisioning Request Settings`. Se [Fjernet i 1.3.0](./Configuration-guide.md#merknad-fjernet-i-130) for hva du bruker i stedet.
- Kolonner som ingen leser eller skriver, i `Provisioning Request Settings`, `Provisioning Requests`, `Provisioning Types`, `Site Templates`, `Hub Sites` og `Teams Templates`.
- Listen `Business Units` og kolonnen `BusinessUnit` på bestillingene. Godkjenning per forretningsenhet er fjernet. Ved godkjenning per e-post går forespørselen nå alltid til adressene i `ApproverEmail`.

Den fullstendige listen står i `Source/Scripts/PostDeploy/1.3.0.psd1`.

**Før oppgraderingen:** Sjekk om listen `Business Units` har rader. Webdelen har aldri satt forretningsenhet, så listen er tom i de fleste installasjoner. Har dere lagt inn godkjennere der, noter dem og legg dem inn i `ApproverEmail` etter oppgraderingen. De finnes også i sikkerhetskopien som skriptet lager.

**Sikkerhetskopi:** Skriptet lagrer alt det fjerner i `Source/Scripts/logs/postdeploy-1.3.0-<tidspunkt>/`:

- `Provisioning Request Settings.csv`: radene som fjernes, med verdi og beskrivelse.
- `<liste> - <kolonne>.csv`: verdiene i kolonnen, én fil per kolonne. Filen lages bare når kolonnen har verdier.
- `Business Units.csv`: hele listen, når den finnes.

Radene og listen havner også i papirkurven på området. En kolonne kan ikke gjenopprettes fra papirkurven, så verdiene finnes bare i CSV-filen.

**Resultatet** står i oppsummeringen til slutt i kjøringen, på linjer som begynner med `Post-deploy 1.3.0`. Feiler en del, stemples ikke installasjonen med 1.3.0, og skriptet kjører igjen ved neste oppgradering. Skriptet fjerner bare det det finner, så det er trygt å kjøre flere ganger.

**Med `-SkipSharepointSite`** fjerner skriptet ingenting. Oppsummeringen viser en advarsel, og `Test-Installation.ps1` sier fra under «SharePoint: removed in 1.3.0». Installasjonen stemples likevel, så du må kjøre skriptet alene etterpå. `-SharePointOnly` kjører ikke skriptet. Det gjør den fullstendige kjøringen etterpå.

**Kjøre skriptet alene:** Skriptet trenger PnP.PowerShell. Kjør det først med `-WhatIf` for å se hva som blir fjernet:

```powershell
cd Source/Scripts/PostDeploy
$site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
./1.3.0.ps1 -SiteConnection $site -BackupFolder ../logs -WhatIf
```

Kjør samme kommando uten `-WhatIf` for å fjerne det. `<pnpAppId>` finner du i `parameters.json`.

## Oppgradere til 1.3.0: bare eiere kan invitere gjester

Fra 1.3.0 kontrollerer `AddGuestToSite` hver gjesteforespørsel før gjesten blir invitert. Bare eiere av et område kan invitere gjester til det, og gjester kan ikke få Full kontroll. Innstillingen «Hvem kan invitere gjester» i webdelen Gjesteinvitasjon er fjernet. Se [endringsloggen](./CHANGELOG.md#sikkerhet).

1. Gi beskjed til medlemmer som inviterer gjester i dag. Etter oppgraderingen ser bare eierne av området webdelen.
2. Kjør `./deploy.ps1 -Upgrade`. Runbooken `AddGuestToSite` og Logic Appen `ProcessGuestRequest` må oppgraderes i samme kjøring, fordi de utveksler nye parametere. Den nye runbooken avviser forespørsler fra en eldre Logic App. Skriptet setter også elementnivåtillatelser på `Guest Requests`, så brukerne bare kan endre egne elementer.
3. Sjekk resultatet med `./Test-Installation.ps1` og samme parameterfil. Linjen «SharePoint: Guest Requests item-level permissions» skal være OK.
4. Gå gjennom elementene i `Guest Requests`, slik [endringsloggen](./CHANGELOG.md#sikkerhet) beskriver under «Etter oppgradering». Fjern tilgang gjester ikke skal ha.

En gjesteforespørsel som er under behandling mens skriptet kjører, kan få status `Failed`. Eieren kan prøve på nytt fra webdelen.

Oppgraderer du uten SharePoint-administrator (se [under](#oppgradere-runbooker-og-logic-app-er-uten-sharepoint-administrator)), blir runbooken, Logic Appen og elementnivåtillatelsene oppdatert. Webdelen blir ikke oppdatert før en SharePoint-administrator kjører en vanlig `-Upgrade`. Fram til da kan den gamle webdelen vises for medlemmer, men runbooken avviser forespørsler fra andre enn eiere.

## Oppgradere til 1.2.0: godkjenningsflyten erstattes

I versjoner før 1.2.0 ble bestillinger godkjent av Power Automate-flyten `Provisioning Request Approval`, som ble importert manuelt i tjenestekontoens Power Platform-miljø. Fra 1.2.0 godkjennes de av Logic Appen **`ProcessApprovalRequest`**, som `deploy.ps1` deployer. Se [Godkjenningsflyt](./Approval-flow.md).

> [!WARNING]
> **Egne tilpasninger av flyten blir ikke med.** `ProcessApprovalRequest` er bygd på nytt fra standardflyten. Har dere endret `Provisioning Request Approval` selv, for eksempel e-posttekster, godkjennerlogikk, ekstra steg eller integrasjoner mot andre systemer, finnes ingen av endringene i Logic Appen etter oppgraderingen. Kartlegg tilpasningene **før** dere oppgraderer, og avgjør om de skal bygges inn i `Source/ARMTemplates/LogicApps/processapprovalrequest.json` etterpå. Standardflyten finnes i [v1.1.0](https://github.com/Puzzlepart/bestillingsportalen/blob/v1.1.0/Source/Flows/Bestillingsportalen-Flows_unmanaged.zip) (også i installasjonspakken i [1.1.0-releasen](https://github.com/Puzzlepart/bestillingsportalen/releases/tag/v1.1.0)), så dere kan sammenligne den med flyten i miljøet.

Dette er uendret: innstillingene i `Provisioning Request Settings` (`ApproverEmail`, `PostToTeams`, `TeamsTeamID`/`TeamsChannelID`, påminnelser, `EnablePublicSpaceApprovalOnly`, `EnableAutoApproval`) og statusene bestillingene går gjennom. Forretningsenhetene ble fjernet i 1.3.0, se [Oppgradere til 1.3.0](#oppgradere-til-130-det-som-ikke-brukes-fjernes).

Dette er annerledes:

- Godkjenning per e-post sendes med Outlook-connectorens «Send approval email» i stedet for Approvals. E-posten har Approve/Reject-knapper, men **ikke kommentarfelt**. Trenger dere begrunnelse fra godkjenneren, bruk Teams-metoden, som fortsatt har kommentarfelt. Approvals-appen i Teams brukes ikke lenger.
- `DisableApprovalNotifications` har ingen funksjon lenger. Raden ble fjernet i 1.3.0.
- `EnableAutoApproval` slår nå av godkjenningen også for bestillinger som kommer inn som `Submitted` utenom webdelen.

**Flyten og Logic Appen starter begge når en bestilling får `Status = Submitted`.** Kjører begge samtidig, får godkjennerne doble godkjenningsforespørsler, og statusen kan bli overskrevet. Følg derfor denne rekkefølgen:

1. **Før oppgraderingen:** Kartlegg tilpasninger av flyten (se advarselen over). Logg inn på make.powerautomate.com som tjenestekontoen, og åpne flyten `Provisioning Request Approval` i løsningen «Bestillingsportalen Flows», klar til å skru den av. La den stå på: bestillinger som sendes inn mens skriptet kjører, godkjennes da som før.
2. Kjør `./deploy.ps1 -Upgrade`. `ProcessApprovalRequest` deployes aktivert og bruker de eksisterende API-tilkoblingene, så ingen ny autorisering trengs. Er installasjonen eldre enn 1.2.0, minner skriptet om forberedelsene rett før spørsmålet «Continue with this deployment?», og spørsmålet venter til du er klar.
3. **Straks oppgraderingen er ferdig:** Skru AV flyten. Skriptet minner om det i slutten av kjøringen. Fra Logic Appen er deployet et stykke ut i kjøringen til flyten er av, kan en bestilling som sendes inn, få to godkjenningsforespørsler, så hold den tiden kort.
4. **Bestillinger som står i `Pending Approval`** ventet i flytkjøringer som nå er stoppet. Åpne `Provisioning Requests`-listen, filtrer på `Status = Pending Approval`, og sett statusen tilbake til `Submitted`. Logic Appen plukker dem opp innen et minutt og sender nye godkjenningsforespørsler.
5. **Når én bestilling er godkjent og provisjonert:** Slett flyten og løsningen `BestillingsportalenFlows` fra Power Platform-miljøet. Tjenestekontoens tilkoblinger i Power Platform (Approvals, Outlook, SharePoint, Teams) kan også fjernes. Tilkoblingene i Azure skal beholdes.

**Ble flyten aldri importert** (det finnes ingen løsning «Bestillingsportalen Flows» i tjenestekontoens standardmiljø), hopper du over punkt 1, 3, 4 og 5. Vær da oppmerksom på to ting:

- **Godkjenningen begynner å virke etter oppgraderingen.** Uten flyten ble ingen bestillinger godkjent, med mindre `EnableAutoApproval` var slått på. Sjekk derfor `ApproverEmail`, Teams-innstillingene og `EnableAutoApproval` i `Provisioning Request Settings` **før** du oppgraderer, slik at godkjenningsforespørslene går til riktig sted. Se [Konfigurasjonsveiledningen, Steg 1](./Configuration-guide.md#steg-1-konfigurere-godkjenningsprosess).
- **Bestillinger som allerede står som `Submitted`, blir ikke plukket opp av seg selv.** Logic Appen ser bare endringer etter at den er deployet. Skal de behandles, endrer du et felt på bestillingen, for eksempel `Comments`, mens statusen fortsatt er `Submitted`.

Etter migreringen trenger ikke tjenestekontoen lenger Power Automate-lisens, System Customizer-rollen i standardmiljøet eller Power Platform Administrator-rollen.

## Oppgradering til 1.0.0 i tenanter med Prosjektportalen 365 — rekkefølgen er obligatorisk

Fra og med 1.0.0 følger bestillings-webdelen (ProjectProvision, komponent-id `e88cea29-09a0-4ce4-a38c-e0d74b65f619`) med `bp-provision-web-parts.sppkg`. Til og med Prosjektportalen 365 1.14 fulgte samme komponent med PP365-pakken `pp-portfolio-web-parts`. Tenant app-katalogen tillater ikke to pakker som registrerer samme komponent-id, så i tenanter som også kjører Prosjektportalen 365 **må** oppgraderingen gjøres i denne rekkefølgen, helst i samme vedlikeholdsvindu:

1. **Oppgrader Prosjektportalen 365** til en versjon der webdelen er fjernet fra `pp-portfolio-web-parts`. Eksisterende `Bestillingsportalen.aspx`-sider viser nå «finner ikke komponenten» — det er forventet.
2. **Distribuer denne løsningen** (1.0.0 eller nyere) med `deploy.ps1`. Sidene og Teams-appen virker igjen umiddelbart — komponent-id-en er beholdt, og sidene refererer bare til id-en.
3. **Oppdater Teams-appen og verifiser at den åpner i Teams.** `deploy.ps1` produserer Teams-app-pakken (`sharepoint/solution/bestillingsportalen-teams-app.zip`) og forsøker å publisere den til Teams-appkatalogen via Graph — men det krever delegert `AppCatalog.ReadWrite.All` på PnP-appen, som de fleste tenanter ikke gir. **Regn med å laste opp zip-en manuelt** i Teams admin center (skriptet minner om det på slutten av kjøringen): fantes appen fra PP365-synkroniseringen, åpne den og bruk `Last opp fil`; ellers `Administrer apper` → `Last opp ny app`. Se [Teams-appen](Deployment-guide.md#teams-appen) i installasjonsveiledningen. Ikke bruk `Sync to Teams`-knappen i SharePoint-appkatalogen — den er upålitelig (deaktivert eller «failed to sync» i mange tenanter).

Omvendt rekkefølge er ikke mulig: distribusjon av `bp-provision-web-parts` 1.0.0 feiler i appkatalogen så lenge en PP365-pakke med komponenten fortsatt er distribuert. Tenanter **uten** Prosjektportalen 365 oppgraderer som normalt uten ekstra steg.

## Når du skal bruke oppgraderingsmodus

Bruk oppgraderingsmodus når du vil:

- Oppdatere en eksisterende Bestillingsportalen-installasjon til en nyere versjon
- Anvende mal-endringer uten å nullstille listedata
- Oppdatere Logic App-ene
- Få ny funksjonalitet eller feilrettinger uten en full nyinstallasjon

**IKKE bruk oppgraderingsmodus for:**

- Førstegangs installasjon (bruk standard installasjonsprosess)
- Større breaking changes som krever datamigrering
- Komplette miljørebygginger
- **Migrering til managed identity** – installasjoner fra før managed identity-migreringen (1.0.0) må kjøre én full `deploy.ps1` (uten `-Upgrade`) først, slik at managed identityen, tilgangene og API-tilkoblingene opprettes. Oppgraderingsmodus feiler med en tydelig melding hvis managed identityen ikke finnes. Re-autoriser deretter de fire delegerte API-tilkoblingene med tjenestekontoen (`Authorize-ApiConnections.ps1`) — en redeploy av tilkoblingsressursene kan nullstille autoriseringen — og rydd bort restene fra den gamle modellen, se [Manuell opprydding](#manuell-opprydding-etter-oppgradering-key-vault-og-entra-id-appen) nedenfor. **Skal du oppgradere et slikt miljø, følg [Oppgradere fra versjoner før 1.0](Upgrade-from-pre-1.0.md)** — den dekker kartlegging, tilganger, parametermigrering, kjøreplan og opprydding for dette tilfellet spesielt.

## Hva som blir oppdatert

### ✅ Oppdateres i oppgraderingsmodus

1. **Anvendelse av PnP-mal** (valgfritt — se prompt-beskrivelsen lenger ned)
   - Site columns og content types
   - Liste-skjema og feltdefinisjoner (legger til nye lister som `Guest Removals`, nye felter osv.)
   - Views og forms. Standardvisningen i hver liste lages på nytt, se [Listevisninger](#listevisninger-én-standardvisning-per-liste)
   - Web parts og side-layouts
   - **Venstremenyen beholdes:** I oppgraderingsmodus brukes ikke `-ClearNavigation`, så egne lenker i venstremenyen blir stående
   - **Toppmenyen tømmes:** Bestillingsområdet har ingen toppmeny fra 1.3.0. Malen fjerner alle lenker i toppmenyen hver gang den anvendes, også lenker dere har lagt inn selv. Legg egne lenker i venstremenyen

2. **Logic Apps** — alle elleve deployes på nytt, ikke bare de som behandler bestillinger. Unntaket er `ProcessGuestRemoval`, som hoppes over til listen `Guest Removals` finnes
   - `ProcessProvisionRequest` — hovedflyten for områdeprovisjonering
   - `ProcessGuestRequest` — wrapper-flyten som lytter på `Guest Requests`-listen, lar `AddGuestToSite` kontrollere forespørselen og kaller `ProcessGuests`. Oppgraderes sammen med runbooken `AddGuestToSite`, se [Oppgradere til 1.3.0](#oppgradere-til-130-bare-eiere-kan-invitere-gjester)
   - `ProcessGuests` — selve invitasjonsflyten mot Graph. Oppgraderes sammen med kalleren, siden de to utveksler felter (f.eks. bestilleren som skal registreres som gjestens sponsor)
   - `ProcessGuestRemoval` — fjerner gjester via runbooken `RemoveGuestFromSite`, se [Fjerning av gjester](#fjerning-av-gjester-ny-liste-og-logic-app)
   - `ProcessApprovalRequest` — godkjenningen av bestillinger. Erstatter Power Automate-flyten fra 1.2.0, se [Oppgradere til 1.2.0](#oppgradere-til-120-godkjenningsflyten-erstattes)
   - `GetHubSites`, `GetSiteTemplates`, `GetTeamsTemplates`, `SyncGroupSettings`, `SyncLabels` og `CheckSiteExists` — ARM-malene tar områdets URL og liste-ID-ene som parametere, så hver deploy peker dem på det området og de listene kjøringen leste. Tidligere lot oppgraderingen disse stå; etter en rettet `requestsSiteAlias` pekte de da fortsatt på det gamle området
   - Komplett erstatning av arbeidsflytene med nyeste versjon, oppdatert feilhåndtering

3. **Runbooks** — `runbooks.bicep` deployes ALLTID, også med `-SkipBicepDeploy`
   - De repo-eide runbookene (`ConfigureSpace`, `GetSiteTemplates`, `AddGuestToSite`, `RemoveGuestFromSite`, `CreateGroupWithLanguage`) + PowerShell 7.4-runtime-miljøet opprettes/oppdateres
   - **Runbook-innholdet lastes opp direkte fra `Source/Runbooks/` og publiseres** — alltid i sync med repoet. Merk: endringer gjort direkte i Azure Portal overskrives ved hver deploy/upgrade; tilpasninger skal gjøres i repoet.
   - `CustomerSpecific` opprettes hvis den mangler, men **overskrives aldri** (organisasjonens eget innhold — tilpasninger legges der)

4. **SPFx-løsninger** (med mindre `-SkipSPFxDeploy` brukes)
   - Alle løsninger under `Source/SharePointFramework/*/` med `config/package-solution.json`
   - Den ferdig bygde `.sppkg` i `sharepoint/solution/` lastes opp til tenant app-katalog via `Add-PnPApp -Overwrite -Publish`. Installasjonspakken har den på plass. Bare en klone uten bygd pakke, eller `-BuildSPFx`, kjører `npm install` og `npm run build`
   - Eksempel: `InviteGuests`-webdel for invitasjon av gjester

### ❌ Oppdateres IKKE i oppgraderingsmodus

1. **Listedata** – Alle eksisterende elementer beholdes uendret:
   - Provisioning Request Settings
   - Provisioning Types (egne typer du har lagt til)
   - Site Templates
   - Hub Sites
   - Teams Templates
   - Time Zones
   - Locales
   - IP Labels
   - Eksisterende provisioning requests

   **Merk:** PnP-malen seeder standardelementer via `<pnp:DataRows>` med `UpdateBehavior="Skip"`. Eksisterende elementer røres aldri, men **manglende standardelementer legges til** når malen anvendes — det er slik nye innstillinger i en release når oppgraderte miljøer. To konsekvenser: standardelementer som bevisst er slettet (f.eks. en fjernet områdetype) kommer tilbake ved oppgradering (sett heller `Allowed` til `false`), og standardelementer må ikke gis nytt navn — `Title` er nøkkelen som avgjør om elementet finnes (unntatt Time Zones, som bruker `TimeZoneId`), så et omdøpt element re-opprettes som duplikat. Fra 1.3.0 seedes ikke `Teams Templates` lenger. Den listen fylles bare av Logic Appen `GetTeamsTemplates`, og rader som synkroniseringen har slettet, kommer ikke tilbake ved oppgradering.

2. **Ressurser (bilder/ikoner):**
   - Bilder for Provisioning Types
   - Ikoner for Provisioning Types
   - Andre opplastede filer

3. **Andre Azure-ressurser:**
   - Azure Automation Account
   - Innholdet i `CustomerSpecific`-runbooken (organisasjonens eget utvidelsespunkt — overskrives aldri; de repo-eide runbookene oppdateres derimot alltid fra `Source/Runbooks/`)
   - User-assigned managed identity (app-rollene synkroniseres likevel – `AssignUamiPermissions` kjøres også i oppgraderingsmodus)
   - API Connections

## Listevisninger: én standardvisning per liste

Hver liste på området har én visning fra malen: standardvisningen. Den har samme navn som standardvisningen SharePoint lager på områdets språk, og ligger på adressen `AllItems.aspx`, som lenken i menyen går til:

| Områdets språk | Listene | Biblioteket `PnP Templates` |
|--|--|--|
| Norsk | Alle elementer | Alle dokumenter |
| Engelsk og andre språk | All Items | All Documents |

Malen finner visningen på området etter navnet. Finnes det en visning med samme navn, sletter malen den og lager den på nytt med kolonnene i malen. Andre visninger lar malen være. Derfor erstatter malen SharePoints egen standardvisning i stedet for å legge til en visning til. På et område med et annet språk enn norsk og engelsk heter SharePoints visning noe annet, og den blir stående ved siden av malens.

Standardvisningen hører til malen. Endringer dere gjør i den, blir overskrevet neste gang malen anvendes. Lag en egen visning med et annet navn hvis dere vil ha andre kolonner, et filter eller en annen sortering.

### Tidligere versjoner ga listene flere visninger

Tidligere versjoner av malen ga visningen et annet navn enn SharePoint: `AllItems` fra januar 2026, `Alle elementer` fra mars 2025 til januar 2026 og `All Items` før det. Malen la derfor til sin visning ved siden av SharePoints, og listene fikk to eller flere visninger, for eksempel «Alle elementer» og «AllItems». Testversjoner av 1.3.0 kunne også lage kopier som heter «Alle elementer (tilpasset)» eller «Alle elementer (tilpasset) 2».

### Dette gjør `deploy.ps1` når malen anvendes

`deploy.ps1` kjører `Source/Scripts/ListViews.ps1` hver gang malen anvendes, ved ny installasjon og ved oppgradering:

1. Skriptet setter navnet på standardvisningen ut fra språket på området.
2. Rett før malen fjerner skriptet de andre visningene med et standardnavn: `AllItems`, `All Items`, `Alle elementer`, `All Documents` og `Alle dokumenter`, og kopiene med «(tilpasset)» eller «(customized)» i navnet. Visningen med navnet malen bruker, fjerner malen selv. Da blir adressen `AllItems.aspx` ledig, og malen lager standardvisningen der.
3. Rett etter malen sjekker skriptet at hver liste har én standardvisning, at den er standardvisningen i listen, og at den ligger på `AllItems.aspx`.

Visninger dere har laget selv med andre navn, røres ikke.

**Resultatet** står i oppsummeringen til slutt i kjøringen, på linjer som begynner med `List views`. Visningene som er fjernet, står samlet på én linje med `OK`. Er noe galt etter malen, gir sjekken en `WARNING` for listen. Kjør oppgraderingen på nytt. Står den fortsatt, retter dere visningene i listen for hånd.

**Sikkerhetskopi:** Visninger havner ikke i papirkurven. Skriptet lagrer hver visning det fjerner, i `Source/Scripts/logs/listviews-<tidspunkt>/<liste> - <visning> - <id>.json`. Filen har kolonnene, spørringen, antall elementer per side, visningsformateringen og hele visningsskjemaet. Slik lager du en fjernet visning på nytt, med et annet navn:

```powershell
$view = Get-Content '<fil>.json' -Raw | ConvertFrom-Json
Add-PnPView -List $view.List -Title 'Mitt utvalg' -Fields $view.Fields -Query $view.Query -RowLimit $view.RowLimit -Paged
```

**Kjøre skriptet alene:** Skriptet trenger PnP.PowerShell. Kjør det med `-WhatIf` for å se hvilke visninger neste oppgradering fjerner:

```powershell
cd Source/Scripts
$site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
./ListViews.ps1 -Action BeforeTemplate -SiteConnection $site -WhatIf
```

Kjør det uten `-WhatIf` bare rett før du anvender malen selv. Ellers mangler listene standardvisningen til malen er anvendt.

## Forsiden: ny side, og `Home.aspx` blir stående

Fra 1.3.0 lager `deploy.ps1` siden `SitePages/Bestillingsportalen.aspx` etter SPFx-pakkene. Siden blir alltid forside, også ved oppgradering og når den finnes fra før. En side som finnes, blir ikke skrevet over. Bare innstillingen for forside endres.

`Home.aspx` blir aldri endret eller slettet. Det gjelder også siden som var forside før oppgraderingen. Vil dere ha en annen side som forside, setter dere den igjen etter hver oppgradering:

```powershell
Set-PnPHomePage -RootFolderRelativeUrl SitePages/<side>.aspx
```

Siden og visningen «Enkel visning» i `Provisioning Requests` lages én gang. Ikke slett visningen: listen «Siste bestillinger» på forsiden bruker den.

Har området siden fra før i et eldre design, og ingen har redigert den, bytter `deploy.ps1` den ut med det nye designet. Har dere redigert den, blir den stående, og oppsummeringen viser en `INFO` om `FrontPage.ps1 -Replace`. Se [Forsiden](./Configuration-guide.md#merknad-forsiden).

**Resultatet** står i oppsummeringen til slutt i kjøringen, på linjer som begynner med `Front page`. Se [Forsiden](./Configuration-guide.md#merknad-forsiden) for innholdet, reglene og hvordan du kjører `FrontPage.ps1` alene.

## Bestillergruppen: én gruppe for dem som bestiller

Fra 1.3.0 lager `deploy.ps1` SharePoint-gruppen `Bestillingsportalen-bestillere` på bestillingsområdet. Gruppen har Lese på området og Bidra på `Provisioning Requests` og `Guest Requests`. Forsiden lenker til den under «Hvem kan bestille?».

Tilgangene dere har gitt brukerne fra før, blir stående. Skriptet legger ingen inn i gruppen. Etter oppgraderingen kan dere legge brukerne inn i gruppen og fjerne de gamle tilgangene. Se [Steg 2](./Configuration-guide.md#steg-2-gi-brukerne-tilgang-til-å-bestille).

Gruppen lages bare når du svarer `y` på spørsmålet om å anvende malen. Resultatet står på linjen `Requesters group` i oppsummeringen.

## Fjerning av gjester: ny liste og Logic App

Versjonen etter 1.3.2 kan fjerne gjester fra webdelen Gjesteinvitasjon. **Funksjonen er slått av etter oppgraderingen**, og webdelen ser ut som før.

Listen `Guest Removals` og de to innstillingene kommer med PnP-malen. Kjør derfor en vanlig `./deploy.ps1 -Upgrade`, og svar `y` på spørsmålet om å anvende malen. Svarer du `n`, eller bruker du `-Force` eller `-SkipSharepointSite` før listen finnes, skjer dette:

- Listen og innstillingene mangler, og webdelen viser ikke «Gjester med tilgang».
- `ProcessGuestRemoval` blir ikke deployet. Oppsummeringen viser `WARNING` på linjen `Logic App: ProcessGuestRemoval`.

Finnes listen, blir Logic Appen og tillatelsene på listen oppdatert også uten malen.

Gjør dette etter oppgraderingen:

1. Se etter linjene `Logic App: ProcessGuestRemoval` og `Guest Removals: users add items but do not change them` i oppsummeringen. Står en av dem som `WARNING`, se [Tillatelsene på Guest Removals](./Configuration-guide.md#tillatelsene-på-guest-removals) eller punktene over.
2. Vil dere ta funksjonen i bruk, følg [Fjerning av gjester](./Configuration-guide.md#merknad-fjerning-av-gjester). Prøv den i en testtenant først.

Oppgraderingen trenger ingen nye app-roller og ingen ny autorisering av API-tilkoblingene.

## Manuell opprydding etter oppgradering: Key Vault og Entra ID-appen

Fra denne versjonen har løsningen **ingen Key Vault, ingen client secret og ingen egen Entra ID-app-registrering**. Sensitivitetsmerker settes app-only med Automation-kontoens managed identity, så ROPC-flyten som krevde en tjenestekonto uten MFA er borte. Se [Sensitivitetsmerker](./Sensitivity-labels.md).

**ARM sletter ikke ressurser som fjernes fra en mal.** Disse blir derfor liggende igjen etter oppgradering og må ryddes manuelt:

| Rest | Handling |
|--|--|
| Key Vault (`kv-…`) med secrets `appid`, `appSecret`, `sausername`, `sapassword` | Slett Key Vault-en. Den brukes ikke av noe lenger. |
| API-tilkoblingen `bestillingsportalen-kv` | Slett tilkoblingen (ingen Logic App refererer til den). |
| Entra ID-app-registreringen (`Bestillingsportalen`) med client secret | Slett app-registreringen. Merk: **ikke** PnP-appen (`pnpAppId`), som er en annen app og brukes under installasjon. |
| `appName` og `keyVaultName` i `parameters.json` | Fjern nøklene – de leses ikke lenger. |

**Roter tjenestekontoens passord.** Har miljøet kjørt med `enableSensitivity = true` på en tidligere versjon, har passordet, client secret-en og et delegert Graph-token ligget lesbart i `ProcessProvisionRequest`s kjørehistorikk. Oppgraderingen fjerner kilden, men sletter ikke historikken. Roter passordet, og re-autoriser deretter de fire delegerte API-tilkoblingene (`Authorize-ApiConnections.ps1`).

MFA kan nå slås på for tjenestekontoen. Den brukes fortsatt som områdeeier, til de delegerte API-tilkoblingene og til å poste velkomstmeldingen i Teams – men ingen av disse krever at MFA er avslått.

### Den interaktive `Site already exists`-prompten

Når scriptet oppdager at Bestillingsportalen-området allerede finnes, spørres du:

```text
Do you wish to re-apply the PnP provisioning template?
  y = re-apply template (updates lists, fields and settings on the existing site)
  n = skip template apply, but continue with Logic Apps / SPFx / other deploy steps
```

- **Svar `y`** når oppgraderingen inneholder skjema-endringer (nye lister, nye felter) — f.eks. ved å rulle ut `Guest Requests`-listen første gang. PnP-template applyes idempotent, og eksisterende listeelementer beholdes.
- **Svar `n`** når du kun vil oppdatere Logic Apps / SPFx uten å røre lister og felter — f.eks. ved hotfixes som kun endrer arbeidsflyt eller webdel-kode.

## Hvilken versjon kjører miljøet?

`deploy.ps1` stempler versjonen inn i miljøet ved hver kjøring, så du ikke trenger å
gjette hva et miljø står på. Den kan leses av på to steder:

- **SharePoint:** listen «Provisioning Request Settings» på Bestillingsportalen-området
  har radene `InstalledVersion` og `InstalledDate`. Disse settes automatisk — ikke
  rediger dem manuelt.
- **Azure:** ressursgruppa har taggene `BestillingsportalenVersion` og
  `BestillingsportalenDeployed`.

Installatøren ser i tillegg versjonen i konsollen under kjøringen: pre-flight-sjekklista
har en `Solution version`-linje som også viser hva miljøet står på fra før, PRE-FLIGHT
SUMMARY viser `Version: <ny> (installed: <gammel>)` før du bekrefter, og DEPLOYMENT
SUMMARY bekrefter overgangen med en `Version stamp`-linje.

Alt dette lagres også i en loggfil per kjøring i `Source/Scripts/logs/`, så en tidligere
oppgraderings pre-flight og summary kan leses igjen i ettertid.

Er begge stedene tomme, er miljøet installert før versjonsstemplingen ble innført
(1.0.0). Merk at `InstalledVersion` **ikke** oppdateres hvis en kjøring hadde
komponenter som feilet — den gamle verdien beholdes med vilje, slik at en halvferdig
oppgradering ikke framstår som fullført.

## Forutsetninger

Før du starter oppgraderingen:

1. **Sikkerhetskopier miljøet ditt**
   - Eksporter kritiske listedata (spesielt egendefinerte Provisioning Types)
   - Dokumenter eventuelle tilpasninger du har gjort
   - Ta skjermbilder av viktige konfigurasjoner

2. **Gjennomgå release notes**
   - Sjekk hva som er nytt i versjonen du oppgraderer til
   - Gjennomgå breaking changes eller migreringssteg
   - Forstå ny funksjonalitet som legges til

3. **Verifiser tilganger**
   - Samme tilganger som ved første installasjon
   - Site Collection Administrator på Bestillingsportalen-området
   - Azure Owner-rolle på ressursgruppen/abonnementet (bicep-malen oppretter RBAC-tildelinger)
   - Rettighet til å tildele app-roller til managed identities – oppgraderingen kjører `AssignManagedIdentityPermissions` og `AssignUamiPermissions`, som krever Global Administrator, ev. Privileged Role Administrator + Cloud Application Administrator

4. **Ha parameterne klare**
   - Bruk samme parameterfil som ved første installasjon (`-ParametersPath` hvis den heter noe annet enn `parameters.json`)
   - Verifiser at alle verdiene fortsatt er gyldige
   - **Verifiser `requestsSiteAlias` mot områdets faktiske URL** hvis du regenererer parameterfila. Parameteren er ny i 1.0, og står den utfylt utledes ikke aliaset lenger fra `requestsSiteName`. Standardverdien `bestillingsportalen` treffer den vanlige URL-en (`/sites/bestillingsportalen`), men ligger området et annet sted, sett aliaset til det faktiske URL-segmentet — eller la parameteren stå tom, som gir gammel oppførsel. Feil verdi peker oppgraderingen på et annet område enn det du har i drift.

5. **Forutsetninger for SPFx-deploy** (kan hoppes over med `-SkipSPFxDeploy`)
   - Node.js installert (se `Source/SharePointFramework/ProvisionWebParts/.nvmrc` for versjon) – bare hvis SPFx-pakken skal bygges, altså fra en klone eller med `-BuildSPFx`. Installasjonspakken har den ferdig bygd
   - Tenant app-katalog må være opprettet i SharePoint Admin Center
   - PnP-appen må ha delegert `AllSites.FullControl` for å publisere til app-katalogen (interaktiv pålogging — kontoen som kjører skriptet må være SharePoint-administrator)

## Oppgraderingsprosess

### Steg 1: Forbered miljøet

1. Gå til `Source/Scripts`-mappen:

   ```bash
   cd Source/Scripts
   ```

2. Sørg for at `parameters.json` er oppdatert med gjeldende miljøinnstillinger.

3. Gjennomgå nyeste endringer i repositoriet for å forstå hva som vil bli oppdatert.

### Steg 2: Kjør oppgraderingen

#### Alternativ A: Automatisk oppgradering (anbefalt)

Kjør deploy-skriptet med `-Upgrade`-flagget:

```powershell
./deploy.ps1 -Upgrade
```

Du kan kombinere med andre skip-flagg ved behov:

```powershell
# Eksempel: Hopp over opprettelse av ressursgruppe
./deploy.ps1 -Upgrade -SkipCreateResourceGroup

# Eksempel: Hopp over SPFx-bygg/publisering (nyttig hvis du allerede har bygget manuelt
# eller kun vil oppdatere Logic Apps)
./deploy.ps1 -Upgrade -SkipSPFxDeploy
```

##### Uovervåket kjøring med `-Force`

Ved gjentatte kjøringer (typisk under utvikling og testing) blir promptene fort i veien:

```powershell
./deploy.ps1 -Upgrade -Force
```

`-Force` gjør tre ting:

| | |
|--|--|
| Gjenbruker cachede Az/Azure CLI-sesjoner | Uten å spørre (samme som `-SkipConfirmation`) |
| Hopper over pre-flight-bekreftelsen | Samme som `-SkipConfirmation` |
| Svarer **nei** på «apply PnP-template?» | Områdets skjema/views endres ikke |

Template-svaret er bevisst `nei`: en uovervåket kjøring skal ikke endre områdets skjema som bieffekt. Merk at `y` uansett aldri nullstiller listeinnhold — malens DataRows bruker `UpdateBehavior="Skip"`, så eksisterende elementer røres ikke og kun manglende standardrader legges til. Trenger du en skjemaendring anvendt, kjør interaktivt og svar `y`.

> **`-Force` betyr «ikke stopp og spør meg», ikke «svar ja på alt».** De tre destruktive promptene — tømme en slettet site fra papirkurven, tømme en slettet Microsoft 365-gruppe, eller permanent slette en **aktiv** gruppe med tilhørende site — blir *ikke* auto-godkjent. De avbryter med en melding i stedet, siden de er irreversible og kan slette et reelt område. Treffer du en av dem, kjør uten `-Force` og ta stilling.

#### Alternativ B: Manuell Logic App-oppdatering

Hvis du foretrekker å oppdatere Logic Apps manuelt (nyttig for å gjennomgå endringer før de anvendes), kan du deploye ARM-malene direkte med Azure CLI i stedet for å kjøre hele skriptet. Bruk `--what-if` først for å se endringene:

1. Finn parameterverdiene malen trenger (liste-ID-er m.m.) – se hvilke parametre `deploy.ps1` sender i `DeployARMTemplates`-funksjonen, eller les dem ut av eksisterende Logic App i Azure Portal.

2. Forhåndsvis endringene:

   ```powershell
   az deployment group what-if --resource-group <ressursgruppe> --template-file ../ARMTemplates/LogicApps/processprovisionrequest.json --parameters <parametre...>
   ```

3. Deploy når du er fornøyd (bytt `what-if` med `create`).

4. Hvis du brukte alternativ B, må du fortsatt anvende PnP-malen manuelt:

   ```powershell
   # Koble til med PnP-appen (interaktiv nettleserinnlogging)
   Connect-PnPOnline -Url "https://yourtenant.sharepoint.com/sites/bestillingsportalen" -ClientId <your-pnp-app-id> -Interactive
   Invoke-PnPSiteTemplate -Path "../Templates/Bestillingsportalen.xml" -ClearNavigation -Parameters @{ SPOManagedPath = "sites" }
   ```

   Malen seeder også standard listeelementer (eksisterende røres aldri, manglende legges til). `SPOManagedPath` styrer verdien på den tilsvarende innstillingen for *nye* elementer — sett den til `teams` hvis tenanten bruker den administrerte banen (utelates parameteren brukes `sites`).

   I praksis er **Alternativ A anbefalt** – skriptet henter liste-ID-er og øvrige parametre automatisk.

### Steg 3: Hva som skjer under oppgraderingen

Skriptet vil:

1. **Validere parametere** – Sjekke `parameters.json`-konfigurasjonen
2. **Koble til tjenester** – Logge inn på Azure, Azure CLI og PnP PowerShell
3. **Prompt om PnP-mal** – Hvis området finnes, spør om template skal anvendes (se «Den interaktive prompten» over)
4. **Anvende PnP-mal** – (Hvis valgt) Oppdatere områdestrukturen uten å endre eksisterende listeelementer (manglende standardelementer legges til). Rett før og rett etter malen ordner `ListViews.ps1` visningene i listene, se [Listevisninger](#listevisninger-én-standardvisning-per-liste)
5. **Hente liste-ID-er** – Hente nødvendige liste-identifikatorer for Logic App-konfigurasjon (inkl. `Guest Requests` og den nye listen `Guest Removals`)
6. **Oppdatere runbooks og runtime environment** – `runbooks.bicep` oppretter/oppdaterer PowerShell 7.4-runtime-miljøet (`bestillingsportalen-ps74` med PnP.PowerShell 3.2), og runbook-innholdet lastes opp fra `Source/Runbooks/` og publiseres automatisk.
7. **Installere Logic Apps** – Erstatte alle elleve Logic App-ene med nyeste versjon, pekt på områdets URL og liste-ID-ene fra steg 5
8. **Publisere SPFx-pakker** – (Med mindre `-SkipSPFxDeploy`) Last opp den ferdig bygde `.sppkg` til tenant app-katalog. Bygges først (`npm install`/`npm run build`) bare når pakka mangler, som i en klone, eller med `-BuildSPFx`
   - **Forsiden** – `FrontPage.ps1` lager `SitePages/Bestillingsportalen.aspx` hvis den mangler, se [Forsiden](#forsiden-ny-side-og-homeaspx-blir-stående)
9. **Kjøre post-deploy-skript** – Kjøre skriptene i `Source/Scripts/PostDeploy/` som er nyere enn den installerte versjonen. Fra før 1.3.0 er det `1.3.0.ps1`, se [Oppgradere til 1.3.0](#oppgradere-til-130-det-som-ikke-brukes-fjernes)
10. **Fullføre** – Stemple versjonen og vise deployment summary

### Steg 4: Verifisering etter oppgradering

Når oppgraderingen er fullført:

1. **Verifiser områdetilgang**
   - Gå til Bestillingsportalen-området ditt
   - Bekreft at området lastes korrekt

2. **Sjekk listedata**
   - Åpne Provisioning Types-listen – verifiser at alle egendefinerte typer fortsatt finnes
   - Sjekk Provisioning Request Settings – bekreft at innstillingene er beholdt (nye standardinnstillinger fra releasen kan ha kommet til)
   - Fra før 1.3.0: sjekk resultatet av `Post-deploy 1.3.0` i oppsummeringen. `Test-Installation.ps1` sier fra under «SharePoint: removed in 1.3.0» hvis noe av det som skulle fjernes, er igjen
   - Gjennomgå pågående eller fullførte provisioning requests

3. **Test arbeidsflyten**
   - Opprett en test-bestilling (bruk en enkel områdetype)
   - Godkjenn den med godkjennings-e-post eller Teams-kort, avhengig av konfigurasjonen
   - Overvåk Logic App-kjøringene i Azure Portal
   - Verifiser at området opprettes korrekt

4. **Gjennomgå Logic Apps**
   - Gå til Azure Portal → Ressursgruppe → `ProcessProvisionRequest` Logic App
   - Sjekk kjørehistorikken og verifiser at den bruker nyeste definisjon
   - Gjenta for `ProcessGuestRequest` og `ProcessApprovalRequest`. En `ProcessApprovalRequest`-kjøring står som `Running` mens den venter på godkjenneren, og det er normalt
   - **Husk:** SharePoint-koblingen (`bestillingsportalen-spo`) må kanskje re-autoriseres i Azure Portal etter oppgradering

5. **Verifiser SPFx-løsninger** (hvis ikke `-SkipSPFxDeploy`)
   - Gå til tenant app-katalog (`https://<tenant>.sharepoint.com/sites/appcatalog`)
   - Bekreft at `bp-provision-web-parts.sppkg` står som «Deployed»
   - Legg `InviteGuests`-webdelen på en testside og test gjeste-flyten:
     1. Sett `guestRequestSiteUrl` til Bestillingsportalen-området i property pane
     2. Inviter en test-gjest
     3. Verifiser at raden vises i `DataGrid` med `Status=Pending`
     4. Etter at `ProcessGuestRequest` har kjørt, refresh og se at status oppdateres til `Invited`

6. **Sjekk ny funksjonalitet**
   - Gjennomgå hva som er nytt i denne versjonen
   - Test eventuell ny funksjonalitet
   - Oppdater dokumentasjonen din ved behov

## Vanlige oppgraderingsscenarier

### Anvende hotfixes

For mindre feilrettinger:

1. Hent siste endringer fra repositoriet
2. Kjør med `-Upgrade`
3. Verifiser at fiksen er anvendt

### Legge til ny funksjonalitet

Når ny funksjonalitet legges til i malen:

1. PnP-malen legger til nye felt/lister automatisk
2. Du må kanskje konfigurere nye provisioning types manuelt
3. Oppdater Bestillingsportalen webdel eller Teams app hvis grensesnitt-endringer er nødvendig

### Oppgradere runbooker og Logic App-er uten SharePoint-administrator

Har du ikke rollen SharePoint-administrator, kan du likevel oppgradere Azure-delen. Du må være eier av Bestillingsportalen-området og ha Owner eller Contributor på ressursgruppen.

```powershell
./deploy.ps1 -ParametersPath ./parameters-<kunde>.json -Upgrade -SkipSharepointSite -SkipSPFxDeploy -SkipAppRoles
```

Med `-Upgrade -SkipSharepointSite -SkipSPFxDeploy` leser skriptet bare liste-ID-ene fra området og deployer runbookene og Logic App-ene. Svarer ikke tenant-admin-API-et, prøver skriptet å lese området direkte. Går det, står «SharePoint admin access» som `WARNING` i sjekklista, og kjøringen fortsetter.

Dette blir ikke gjort i en slik kjøring:

- PnP-malen anvendes ikke, så nye lister og felt kommer ikke med. Uten listen `Guest Removals` blir heller ikke `ProcessGuestRemoval` deployet.
- SPFx-pakken og Teams-appen publiseres ikke.
- Instansregisteret `bp_ProvisionUrls` røres ikke.
- App-roller tildeles ikke med `-SkipAppRoles`. Skriptet skriver ut kommandoen en Global Administrator kan kjøre.

Krever versjonen du oppgraderer til endringer i malen eller webdelen, må en SharePoint-administrator kjøre en vanlig `-Upgrade` etterpå.

## Feilsøking

### Problem: «List not found»-feil

**Årsak:** Listestrukturen matcher ikke forventet skjema.

**Løsning:**

1. Verifiser at du kjører mot riktig område
2. Sjekk at første installasjon ble fullført korrekt
3. Du må kanskje anvende hele malen på nytt uten `-Upgrade`

### Problem: Logic App-installasjon feiler

**Årsak:** Manglende parametere eller endrede ressursnavn.

**Løsning:**

1. Verifiser at `parameters.json` har korrekte verdier
2. Sjekk at Automation Account-navnet matcher (standard: `bestillingsportalen-auto`)
3. Sørg for at liste-ID-er hentes korrekt

### Problem: Anvendelse av PnP-mal feiler

**Årsak:** Tilgangsproblemer eller konflikter med tilpasninger.

**Løsning:**

1. Bekreft at du er Site Collection Administrator
2. Sjekk om det finnes konfliktende tilpasninger
3. Gjennomgå PnP PowerShell-tilkobling og tilganger

### Problem: Eksisterende bestillinger slutter å fungere

**Årsak:** Oppdatering av Logic App kan ha introdusert breaking changes.

**Løsning:**

1. Sjekk Logic App-kjørehistorikken for spesifikke feil
2. Gjennomgå [CHANGELOG.md](CHANGELOG.md) for breaking changes
3. Du må kanskje oppdatere runbooks eller API connections
4. Sjekk at alle parametere er konfigurert korrekt

## Tilbakerullingsprosedyre

Hvis oppgraderingen skaper problemer:

### Tilbakerull Logic App-en

1. Gå til Azure Portal → Ressursgruppe → `ProcessProvisionRequest` Logic App
2. Klikk `Versions` i venstre meny
3. Velg forrige fungerende versjon
4. Klikk `Promote` for å gjøre den aktiv

### Tilbakerull PnP-malen

Dessverre kan PnP-mal-endringer ikke enkelt tilbakerulles. Alternativer:

1. **Manuell tilbakeføring:**
   - Identifiser hva som ble endret
   - Tilbakefør felt/views osv. manuelt

2. **Gjenopprett fra sikkerhetskopi:**
   - Hvis du har en sikkerhetskopi, gjenopprett den
   - Du vil miste eventuelle bestillinger opprettet siden sikkerhetskopien

3. **Anvend forrige versjon på nytt:**
   - Sjekk ut tidligere git commit
   - Kjør `./deploy.ps1 -Upgrade` med den eldre malen

## Beste praksis

1. **Test først**
   - Hvis mulig, test oppgraderingen i et dev/test-miljø
   - Verifiser at alt fungerer før du oppgraderer produksjon

2. **Planlegg vedlikeholdsvindu**
   - Varsle brukere om oppgraderingen
   - Utfør utenom arbeidstid hvis mulig
   - Planlegg for 30–60 minutters arbeid

3. **Hold parametere oppdatert**
   - Vedlikehold `parameters.json`-filen
   - Dokumenter eventuelle egendefinerte verdier

4. **Overvåk etter oppgradering**
   - Følg Logic App-kjøringer de første timene
   - Vær tilgjengelig for å adressere brukerspørsmål
   - Sjekk for eventuelle feilvarsler

5. **Dokumenter tilpasningene dine**
   - Hold oversikt over egendefinerte provisioning types
   - Noter mal-modifikasjoner
   - Spor manuelle konfigurasjonsendringer

## Sjekkliste for oppgradering

Bruk denne sjekklisten ved oppgradering:

- [ ] Sikkerhetskopier nåværende miljø
- [ ] Gjennomgå release notes og changelog
- [ ] Oppdater lokalt repository til nyeste versjon
- [ ] Verifiser at `parameters.json` er oppdatert
- [ ] Verifiser at tenant app-katalog finnes (hvis SPFx skal deployes)
- [ ] Verifiser at Node.js er installert (bare hvis SPFx-pakken skal bygges – installasjonspakken har den ferdig bygd)
- [ ] Varsle brukere om vedlikeholdsvindu
- [ ] Fra før 1.2.0: kartlegg egne tilpasninger av Power Automate-flyten `Provisioning Request Approval`, og ha den åpen i make.powerautomate.com som tjenestekontoen, klar til å skru av (se [Oppgradere til 1.2.0](#oppgradere-til-120-godkjenningsflyten-erstattes))
- [ ] Kjør `./deploy.ps1 -Upgrade` (og svar på «Site already exists»-prompten — eller bruk `-Force`, som svarer nei)
- [ ] Fra før 1.2.0: skru AV Power Automate-flyten straks oppgraderingen er ferdig
- [ ] Fra før 1.3.0: sjekk at `Post-deploy 1.3.0` gikk OK, og legg eventuelle godkjennere fra `Business Units` inn i `ApproverEmail` (se [Oppgradere til 1.3.0](#oppgradere-til-130-det-som-ikke-brukes-fjernes))
- [ ] Verifiser at området lastes korrekt
- [ ] Sjekk at alle lister og data er intakte (inkl. de nye listene, som `Guest Removals`)
- [ ] Fra før 1.2.0: sett bestillinger som sto i `Pending Approval` tilbake til `Submitted`
- [ ] Fra før 1.3.0: se på bestillinger som sto i `Submitted` eller `Pending Approval` under oppgraderingen, og kjør `Test-Installation.ps1` (se [Oppgradere til 1.3.0](#oppgradere-til-130-bare-godkjente-bestillinger-provisjoneres))
- [ ] Test `ProcessApprovalRequest` og `ProcessProvisionRequest` med en eksempel-bestilling (send inn, godkjenn, verifiser provisjonering)
- [ ] Fra før 1.2.0: slett Power Automate-flyten og løsningen `BestillingsportalenFlows` når godkjenningen er verifisert
- [ ] Test `ProcessGuestRequest` ved å invitere en gjest via webdelen
- [ ] Sjekk linjene for `Guest Removals` og `ProcessGuestRemoval` i oppsummeringen (se [Fjerning av gjester](#fjerning-av-gjester-ny-liste-og-logic-app))
- [ ] Gjennomgå Logic Apps-kjørehistorikk for alle tre
- [ ] Re-autoriser API Connections i Azure Portal hvis nødvendig
- [ ] Verifiser at SPFx-pakken vises som «Deployed» i app-katalog
- [ ] Test ny funksjonalitet (hvis aktuelt)
- [ ] Oppdater dokumentasjon
- [ ] Varsle brukere om at oppgraderingen er fullført

## Få hjelp

Hvis du møter problemer under oppgraderingen:

1. Sjekk [Error-handling.md](Error-handling.md)-dokumentasjonen
2. Gjennomgå Logic App-kjørehistorikken i Azure Portal
3. Sjekk [CHANGELOG.md](CHANGELOG.md) for kjente problemer
4. Konsulter [README.md](README.md) for generell veiledning
5. Opprett et issue i repositoriet med:
   - Versjon du oppgraderer fra/til (se [Hvilken versjon kjører miljøet?](#hvilken-versjon-kjører-miljøet))
   - Feilmeldinger
   - Steg for å reprodusere
   - Skjermbilder hvis aktuelt

## Neste steg

Etter en vellykket oppgradering:

1. **Gjennomgå ny funksjonalitet** – Sjekk changelog for hva som er nytt
2. **Oppdater dokumentasjonen din** – Noter det nye versjonsnummeret (`InstalledVersion` i innstillingslista bekrefter hva som faktisk ble installert)
3. **Lær opp brukere** – Hvis det er endringer i UI eller arbeidsflyt
4. **Planlegg neste oppgradering** – Hold deg oppdatert på fremtidige releases
5. **Bidra tilbake** – Del tilbakemeldinger og forbedringer

---

**Relatert dokumentasjon:**

- [README.md](README.md) – Hoveddokumentasjon
- [Upgrade-from-pre-1.0.md](Upgrade-from-pre-1.0.md) – Oppgradering av miljøer fra før managed identity-migreringen
- [Deployment-guide.md](Deployment-guide.md) – Full installasjonsprosess (den skriptede delen)
- [Configuration-guide.md](Configuration-guide.md) – Konfigurasjon og verifisering etter installasjon
- [CHANGELOG.md](CHANGELOG.md) – Versjonshistorikk
- [Error-handling.md](Error-handling.md) – Feilsøkingsveiledning
