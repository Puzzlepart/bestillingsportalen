# Mal for oppstartsmøte

En mal for det første tekniske møtet med en kunde som skal installere Bestillingsportalen. Malen har spørsmålene som må avklares, gruppert etter tema. For hvert spørsmål står det hvorfor vi spør, hvor svaret havner i løsningen, og om svaret blokkerer installasjonen.

Slik bruker du malen:

- Kopier alt under streken til et eget dokument per kunde. Utfylte kundedokumenter lagres utenfor repoet, i kundens eller prosjektets mappe.
- Punktene som blokkerer installasjonen, har ofte ledetid. Send dem gjerne til kunden før møtet, slik at de riktige personene er med.
- Fyll ut **Svar**, **Eier hos kunden** og **Status** i møtet.
- Skillen `bp-oppstartsmote` i [`.claude/skills/`](./.claude/skills/bp-oppstartsmote/SKILL.md) lager en agenda fra malen før møtet. Etter møtet fyller den ut malen fra notater eller transkripsjon.
- Lenkene i malen er fullstendige GitHub-adresser, så de virker også i en kopi.

**Blokkerer** har tre verdier:

- **Installasjonen:** svaret må være klart før `deploy.ps1` kjøres. Det går inn i parameterfila, bestemmer en bryter eller er en forutsetning som forhåndssjekken kontrollerer.
- **Åpning:** installasjonen kan kjøres. Løsningen kan åpnes for brukerne først når punktet er på plass.
- **Nei:** punktet kan avklares eller endres etter installasjonen.

Står det «hvis» etter verdien, gjelder den når betingelsen er oppfylt. Er betingelsen ukjent, regn punktet som blokkerende til den er avklart.

**Status** har fire verdier:

- **Åpen:** svaret mangler eller er usikkert.
- **Tiltak:** svaret er kjent, og noen må gjøre noe før punktet er på plass. Eksempler er å oppgradere Prosjektportalen eller sende en ID.
- **Avklart:** svaret er kjent, og ingenting gjenstår.
- **Gjelder ikke:** punktet er uaktuelt for kunden, også når et annet svar utelukker det. Skriv grunnen i **Svar**.

**Ledetid** står der noe tar tid utenfor vår kontroll. Eksempler er at en Global Administrator må kjøre et skript, eller at Microsoft bruker opptil et døgn på å ta i bruk en endring.

Malen gjelder versjon 1.2.0. Der en senere versjon endrer svaret, står versjonen ved punktet. Under **Merk** står det vi har funnet i koden for 1.2.0, der den avviker fra det dokumentasjonen beskriver.

---

## Om møtet

- **Kunde:** <kunde>
- **Dato:** <dato>
- **Fra kunden:** <navn og rolle>
- **Fra oss:** <navn og rolle>
- **Versjon som installeres:** <versjon>
- **Dette vet vi fra før:** <for eksempel eksisterende bestillingsløsning og versjon av Prosjektportalen>

Disse rollene bør være med eller kunne svare:

- systemeier
- Global Administrator
- eier av Azure-abonnementet
- SharePoint-administrator
- Teams-administrator
- den som skal godkjenne bestillinger
- den som skal forvalte løsningen

## 1. Godkjenning

Dokumentasjon: [Godkjenningsflyt](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Approval-flow.md), [Konfigurasjonsveiledningen, Steg 1](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#steg-1-konfigurere-godkjenningsprosess) og [Forretningsenheter](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Business-units.md).

### 1.1 Skal bestillinger godkjennes?

- **Hvorfor:** Uten godkjenning går alle bestillinger rett til provisjonering. Med godkjenning må 1.2 og 1.3 være avklart før brukerne slipper til.
- **Havner i:** Innstillingen `EnableAutoApproval` i `Provisioning Request Settings`. `true` slår av godkjenningen. Standard er `false`.
- **Blokkerer:** Åpning.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 1.2 Skal godkjenningen skje per e-post eller i en Teams-kanal?

- **Hvorfor:** Godkjennings-e-posten har knappene Godkjenn og Avvis og mangler kommentarfelt. I Teams-kanalen kan alle med tilgang til kanalen svare og legge inn en kommentar. Private kanaler støttes ikke.
- **Havner i:** `PostToTeams` i `Provisioning Request Settings`, `true` for Teams. For Teams også `TeamsTeamID` og `TeamsChannelID`.
- **Blokkerer:** Åpning.
- **Ledetid:** For Teams må teamet og kanalen finnes, og tjenestekontoen må være medlem av teamet.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 1.3 Hvem godkjenner?

- **Hvorfor:** Godkjennerne må få e-posten eller ha tilgang til kanalen. Med flere godkjennere på e-post avgjør første svar utfallet.
- **Havner i:** E-post: `ApproverEmail`, med e-post eller UPN til én bruker eller én Microsoft 365-gruppe. Teams: medlemmene av teamet i `TeamsTeamID`.
- **Blokkerer:** Åpning.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 1.4 Skal godkjenningen skje per forretningsenhet?

- **Hvorfor:** Med forretningsenheter får hver enhet egne godkjennere. Funksjonen virker bare med godkjenning per e-post.
- **Havner i:** `EnableBusinessUnits` og `EnableBusinessUnitsApproval` i `Provisioning Request Settings`. Listen `Business Units`, kolonnene `Title` og `Approvers`. `PostToTeams` må være `false`.
- **Blokkerer:** Nei.
- **Merk:** Logic Appen henter godkjennerne fra feltet `Business Unit` på bestillingen. Bestillingswebdelen i 1.2.0 fyller ikke ut feltet. Avklar med produktteamet før kunden planlegger med funksjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 1.5 Skal godkjennerne få påminnelser?

- **Hvorfor:** Logic Appen venter på svar i opptil 60 dager. Påminnelsene sendes bare med godkjenning per e-post.
- **Havner i:** `EnableApprovalReminderEmails` (standard `true`) og `ApprovalReminderInterval` i dager (standard `5`). Se [Påminnelser om godkjenning](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Approval-flow.md#påminnelser-om-godkjenning).
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 1.6 Skal bare offentlige områder godkjennes?

- **Hvorfor:** Noen organisasjoner regner private områder som lavere risiko. Med innstillingen på godkjennes bestillinger av private områder automatisk.
- **Havner i:** `EnablePublicSpaceApprovalOnly` (standard `false`). Se [Godkjenning kun av Public-områder](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Approval-flow.md#godkjenning-kun-av-public-områder).
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 1.7 Skal godkjenneren varsles når området er opprettet?

- **Hvorfor:** Varselet er nyttig når godkjenneren skal sette opp området etterpå, for eksempel med oppsettveiviseren i Prosjektportalen.
- **Havner i:** `NotifyApproverOnSpaceCreated` (standard `false`).
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 2. Tilganger og roller

Dokumentasjon: [Installasjonsveiledningen, Forutsetninger](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#forutsetninger) og [Teknisk løsningsbeskrivelse, kapittel 3](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Teknisk-losningsbeskrivelse.md#3-tilganger-som-kreves-for-installasjon).

### 2.1 Hvem kjører installasjonen, og med hvilken konto?

- **Hvorfor:** Kontoen som kjører `deploy.ps1`, trenger rollene i 2.3 til 2.8. Kjører en konsulent installasjonen, må det avklares hvilken konto konsulenten bruker i kundens tenant.
- **Havner i:** Innloggingen i nettleseren under kjøringen.
- **Blokkerer:** Installasjonen.
- **Ledetid:** Kontoen og rollene må være tildelt. Bruker kunden PIM, må rollene aktiveres før kjøringen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.2 Hvilken maskin kjøres installasjonen fra?

- **Hvorfor:** Installasjonen krever Windows med PowerShell 7.4 eller nyere, Azure CLI og modulene PnP.PowerShell 3.2 eller nyere, Az og WriteAscii. `az login` må virke gjennom brannmuren og proxyen hos kunden.
- **Havner i:** Maskinen. `deploy.ps1 -Preflight` kontrollerer det meste uten å endre noe.
- **Blokkerer:** Installasjonen.
- **Ledetid:** Krever kunden at installasjonen kjøres fra deres maskin, må modulene installeres og brannmuren åpnes på forhånd.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.3 Hvem kan tildele app-roller til managed identity?

- **Hvorfor:** Tildelingen krever Global Administrator, eller Privileged Role Administrator sammen med Cloud Application Administrator. Uten disse rollene kjører vi `deploy.ps1 -SkipAppRoles`, og en Global Administrator kjører `AssignPermissionsToManagedIdentity.ps1` etterpå.
- **Havner i:** Bryteren `-SkipAppRoles` til `deploy.ps1`. Skriptet skriver ut kommandoen Global Administrator skal kjøre. Se [Kjøre uten Global Administrator](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#kjøre-uten-global-administrator--skipapproles).
- **Blokkerer:** Åpning. Logic Appene får 401/403 til rollene er tildelt.
- **Ledetid:** En Global Administrator må kjøre skriptet. Etter tildelingen kan det ta opptil et døgn før alle kall virker, fordi Azure mellomlagrer tokenene.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.4 Skal vi bruke PnP-appen fra Prosjektportalen eller registrere en ny?

- **Hvorfor:** `deploy.ps1` logger inn i SharePoint med en app-registrering for PnP PowerShell. Har tenanten Prosjektportalen, finnes appen normalt fra før. En ny app krever admin consent fra Global Administrator.
- **Havner i:** Parameteren `pnpAppId`. Standardverdien er appen til Prosjektportalen. Se [PnP PowerShell App Registration](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#pnp-powershell-app-registration).
- **Blokkerer:** Installasjonen.
- **Ledetid:** En Global Administrator registrerer en ny app med `Register-PnPEntraIDAppForInteractiveLogin`.
- **Merk:** Uten den delegerte tillatelsen `AppCatalog.ReadWrite.All` på appen lastes Teams-appen opp for hånd (se 2.9). De fleste tenanter gir ikke tillatelsen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.5 Hvem godkjenner API-tilgangen `User.ReadBasic.All`?

- **Hvorfor:** SPFx-pakken ber om den delegerte Graph-tillatelsen `User.ReadBasic.All`. Gjesteinvitasjonen bruker den til å finne brukere som finnes i Entra ID. Uten godkjenning tolker webdelen oppslaget som at brukeren ikke finnes.
- **Havner i:** API-tilgang i SharePoint admin center, etter at `deploy.ps1` har publisert pakken.
- **Blokkerer:** Nei. Tillatelsen gjelder bare gjesteinvitasjon.
- **Ledetid:** En administrator som kan gi admin consent, må godkjenne forespørselen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.6 Hvilket Azure-abonnement skal brukes, og hvilken tilgang får vi?

- **Hvorfor:** Løsningen trenger et fakturerbart abonnement i samme tenant som Microsoft 365. Med Owner på abonnementet oppretter `deploy.ps1` ressursgruppen selv. Får vi bare tilgang til ressursgruppen, oppretter kunden den på forhånd.
- **Havner i:** Parametrene `subscriptionId`, `resourceGroupName` og `region` (standard `norwayeast`). Regionen må støtte Automation og Logic Apps. Bruk bryteren `-SkipCreateResourceGroup` når kunden har opprettet ressursgruppen, så stopper forhåndssjekken hvis navnet eller abonnementet er feil.
- **Blokkerer:** Installasjonen. Med SharePoint-administrator alene kan SharePoint-delen installeres først, se [`-SharePointOnly`](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#installere-sharepoint-delen-først--sharepointonly).
- **Ledetid:** Kontoen trenger Owner på abonnementet, eller Owner (alternativt Contributor og User Access Administrator) på ressursgruppen. En `ReadOnly`-lås på abonnementet eller ressursgruppen stopper installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.7 Er resource providers registrert i abonnementet?

- **Hvorfor:** Deployen feiler med `MissingSubscriptionRegistration` når `Microsoft.Automation`, `Microsoft.ManagedIdentity`, `Microsoft.Logic` eller `Microsoft.Web` mangler. I et nytt abonnement er de vanligvis ikke registrert.
- **Havner i:** Abonnementet. Forhåndssjekken registrerer dem når kontoen har rettigheter på abonnementsnivå.
- **Blokkerer:** Installasjonen.
- **Ledetid:** Har vi bare tilgang til ressursgruppen, må en administrator for abonnementet kjøre `az provider register` for hver av dem. Registreringen tar et par minutter.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.8 Hvem er SharePoint-administrator, og finnes app-katalogen?

- **Hvorfor:** `deploy.ps1` oppretter bestillingsområdet og publiserer SPFx-pakken til app-katalogen i tenanten. Begge deler krever SharePoint-administrator.
- **Havner i:** Kontoen som kjører installasjonen. App-katalogen opprettes i SharePoint admin center.
- **Blokkerer:** Installasjonen.
- **Ledetid:** Mangler app-katalogen, må den opprettes før installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 2.9 Hvem er Teams-administrator?

- **Hvorfor:** Teams-appen lastes normalt opp for hånd i Teams admin center. Teams-administrator bestemmer også hvem som ser appen, og om den skal festes i app-linjen.
- **Havner i:** Teams admin center. Bruk bryteren `-SkipTeamsApp` hvis kunden ikke skal bruke Teams-appen. Se [Teams-appen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#teams-appen) og [Aktivere Teams-appen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#merknad-aktivere-teams-appen-for-bestillingsportalen).
- **Blokkerer:** Åpning, hvis brukerne skal bestille fra Teams.
- **Ledetid:** Endringer i hvem som ser appen, kan ta opptil 24 timer. Festing i app-linjen kan ta noen timer.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 3. Tjenestekonto

Dokumentasjon: [Installasjonsveiledningen, Detaljer](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#detaljer), [Autorisere API-tilkoblinger](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#autorisere-api-tilkoblinger) og [Teknisk løsningsbeskrivelse, 4.3](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Teknisk-losningsbeskrivelse.md#43-tjenestekontoen).

### 3.1 Hvilken konto blir tjenestekonto, og har den riktig lisens?

- **Hvorfor:** Logic Appene sender e-post, poster i Teams og leser og skriver i listene som tjenestekontoen. Kontoen er en vanlig bruker uten adminroller, med lisens for SharePoint Online, Exchange Online og Teams. E- og F-lisenser fungerer begge, og kontoen kan ha MFA.
- **Havner i:** Parameteren `serviceAccountUPN`. Kontoen blir eier av bestillingsområdet.
- **Blokkerer:** Installasjonen. `-SharePointOnly` kan kjøres uten kontoen.
- **Ledetid:** Kontoen og lisensen må finnes før installasjonen.
- **Merk:** Kontoen kan ikke ha samme navn som aliaset til bestillingsområdet (se 6.5). Noen lisenser selges uten Teams, for eksempel «Microsoft 365 E3 (no Teams)». Da trenger kontoen en Teams-lisens i tillegg.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 3.2 Hvem logger inn som tjenestekontoen?

- **Hvorfor:** De 4 delegerte API-tilkoblingene autoriseres ved at noen logger inn som tjenestekontoen. Innloggingen kan ikke automatiseres. Endres passordet senere, må tilkoblingene autoriseres på nytt, så avklar også om passordet utløper.
- **Havner i:** `Authorize-ApiConnections.ps1`, som kjøres etter `deploy.ps1`.
- **Blokkerer:** Åpning.
- **Ledetid:** Personen må ha passordet og eventuelt MFA-enheten tilgjengelig på installasjonsdagen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 3.3 Bruker andre løsninger kontoen i dag?

- **Hvorfor:** E-postene og Teams-kortene fra Bestillingsportalen kommer fra tjenestekontoen, så navnet er synlig for brukerne. Deler kontoen passord eller postboks med andre løsninger, kan en endring der stoppe Bestillingsportalen.
- **Havner i:** Valget av konto i 3.1.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 4. Det som finnes fra før

Dokumentasjon: [Oppgraderingsveiledningen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Upgrade.md), [Oppgradere fra versjoner før 1.0](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Upgrade-from-pre-1.0.md) og [Begrense opprettelse av områder](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Restrict-site-creation.md).

### 4.1 Finnes det en bestillingsløsning som skal fases ut?

- **Hvorfor:** Det den gamle løsningen gjør, må enten bygges inn i oppsettet eller legges bort med vilje. Gå gjennom godkjenning, navn, maler, metadata, integrasjoner og etteroppsett av områdene. Avklar også når den slås av, og hva som skjer med bestillinger som er i gang.
- **Havner i:** Avhenger av funksjonen. Etteroppsett som Bestillingsportalen mangler, legges i runbooken `CustomerSpecific`.
- **Blokkerer:** Nei, med mindre den gamle løsningen er en eldre Bestillingsportalen (se 4.2).
- **Ledetid:** Kartleggingen av den gamle løsningen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 4.2 Har kunden en eldre versjon av Bestillingsportalen?

- **Hvorfor:** Miljøer fra før 1.0 bruker Key Vault og client secret og må gjennom én full installasjon før `-Upgrade` virker. Før 1.2.0 lå godkjenningen i Power Automate, og egne tilpasninger av flyten blir ikke med til Logic Appen.
- **Havner i:** Valget mellom full installasjon og `deploy.ps1 -Upgrade`. Versjonen står i `InstalledVersion` i `Provisioning Request Settings`. Se [Oppgradere til 1.2.0](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Upgrade.md#oppgradere-til-120-godkjenningsflyten-erstattes).
- **Blokkerer:** Installasjonen.
- **Ledetid:** Tilpasninger av godkjenningsflyten må kartlegges før oppgraderingen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 4.3 Har kunden Prosjektportalen, og hvilken versjon?

- **Hvorfor:** Til og med Prosjektportalen 1.14 fulgte bestillingswebdelen med pakken til Prosjektportalen, med samme komponent-ID. App-katalogen tillater ikke to pakker med samme komponent. Prosjektportalen må da oppgraderes før Bestillingsportalen installeres.
- **Havner i:** Rekkefølgen på installasjonen. Se [Oppgradering i tenanter med Prosjektportalen 365](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Upgrade.md#oppgradering-til-100-i-tenanter-med-prosjektportalen-365--rekkefølgen-er-obligatorisk). PnP-appen til Prosjektportalen kan gjenbrukes (2.4), og eldre porteføljer kan ha tilgangsgruppen fra 5.3.
- **Blokkerer:** Installasjonen, når Prosjektportalen er 1.14 eller eldre.
- **Ledetid:** Et vedlikeholdsvindu der Prosjektportalen oppgraderes først. Sidene med bestillingswebdelen viser «finner ikke komponenten» til Bestillingsportalen er installert.
- **Merk:** Finnes appen Bestillingsportalen i Teams admin center fra før, lastes den nye pakken opp som en oppdatering av den.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 4.4 Er oppretting av grupper og områder begrenset, eller skal den begrenses?

- **Hvorfor:** Bestillingsportalen blir eneste vei til nye områder først når brukerne ikke kan opprette dem direkte. Begrensningene gjelder hele tenanten og påvirker ikke managed identity til Bestillingsportalen. Unntaket er Restricted Site Creation for apper i Allow-modus, der appen til managed identity må stå på listen.
- **Havner i:** Innstillinger i tenanten: `EnableGroupCreation` og `GroupCreationAllowedGroupId` i Entra ID, områdeoppretting i SharePoint admin center og Teams-policyer for kanaler. Se [Påvirker det Bestillingsportalen?](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Restrict-site-creation.md#påvirker-det-bestillingsportalen).
- **Blokkerer:** Åpning, hvis Restricted Site Creation for apper er på i Allow-modus. Ellers nei.
- **Ledetid:** Begrensningen av gruppeoppretting kan bruke opptil 15 minutter. Teams-policyer kan bruke opptil 24 timer.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 4.5 Er tenanten en Education-tenant?

- **Hvorfor:** Education-tenanter får egne Teams-maler.
- **Havner i:** Parameteren `isEdu`.
- **Blokkerer:** Installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 5. Bestillingsflyt

Dokumentasjon: [Provisioning Types](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Provisioning-types.md), [Konfigurasjonsveiledningen, Steg 2](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#steg-2-dele-sharepoint-området) og [Steg 4](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#steg-4-valgfritt-aktivere-site-templates-og-hub-sites), [Site Templates](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Site-templates.md), [PnP Templates](https://github.com/Puzzlepart/bestillingsportalen/blob/main/PnP-templates.md) og [Regionale innstillinger](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Regional-settings.md).

### 5.1 Hvilke områdetyper skal brukerne kunne bestille?

- **Hvorfor:** Løsningen har 6 typer: teamområde uten gruppe, Microsoft 365-gruppe, kommunikasjonsområde, hub-område, Microsoft Teams-team og Viva Engage-fellesskap. Kunden velger hvilke som vises, og kan gi dem egne navn og beskrivelser.
- **Havner i:** Listen `Provisioning Types`, kolonnene `Allowed`, `Title`, `Description` og `SortOrder`. Webdelegenskapen `excludedTypes` skjuler typer i én webdel.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.2 Skal noen typer bare være synlige for enkelte?

- **Hvorfor:** Kommunikasjonsområder kan for eksempel begrenses til kommunikasjonsavdelingen.
- **Havner i:** Listen `Provisioning Types`, kolonnen `Visible To`.
- **Blokkerer:** Nei.
- **Merk:** Dokumentasjonen sier at `Visible To` skal inneholde en gruppe. Webdelen i 1.2.0 sammenligner e-postadressen til hver oppføring med innloggingen til brukeren, så bare brukere som står direkte i kolonnen, ser typen. Test med en gruppe før kunden planlegger med det.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.3 Hvem skal kunne bestille?

- **Hvorfor:** Bestillerne trenger lesetilgang til bestillingsområdet og `Edit` på listen `Provisioning Requests`. Listen har ingen tilgang per element, så alle med lesetilgang kan lese alle bestillinger. Webdelen kan i tillegg kreve medlemskap i en SharePoint-gruppe.
- **Havner i:** Delingen av bestillingsområdet og brutt arv på `Provisioning Requests`. Webdelegenskapene `requireProvisionAccess` og `provisionAccessGroupTitle`, med gruppen opprettet for hånd på området der webdelen står. Se [Tilgangsstyring med sikkerhetsgruppe](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#tilgangsstyring-med-sikkerhetsgruppe-requireprovisionaccess).
- **Blokkerer:** Åpning.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.4 Hvor skal bestillingsskjemaet ligge?

- **Hvorfor:** Webdelen legges på en side for hånd etter installasjonen. Kunden velger forsiden av bestillingsområdet, en side på intranettet, Teams-appen eller flere av dem. Tilgangsgruppen i 5.3 slås opp på området der siden ligger.
- **Havner i:** Webdelen Bestillingsportalen på siden kunden velger. Webdelegenskapen `provisionUrl` trengs bare når tenanten har flere installasjoner (6.6). Teams-appen, se 2.9. Se [Bestillings-webdelen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#merknad-bestillings-webdelen-følger-denne-løsningen).
- **Blokkerer:** Åpning.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.5 Skal områdene kobles til en hub?

- **Hvorfor:** Hver type kan kobles til en hub som standard. Står `Join Hub` på uten `Default Hub`, kan bestillinger komme inn uten hub, og området blir stående utenfor huben.
- **Havner i:** Listen `Provisioning Types`, kolonnene `Join Hub` og `Default Hub`. Listen `Hub Sites`, kolonnen `Enabled`, etter at Logic Appen `GetHubSites` har kjørt.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.6 Hvilke maler skal brukes for SharePoint-områder?

- **Hvorfor:** Brukerne kan velge Site Templates fra tenanten, eller PnP-maler som lastes opp til bestillingsområdet. PnP-maler kan ikke brukes på team. Kunden bestemmer om en mal er påkrevd, og hvilken som er standard.
- **Havner i:** Listen `Site Templates`, kolonnene `Enabled` og `ThemeName`. Biblioteket `PnP Templates`. Innstillingene `RequireSiteTemplate` og `DefaultSiteTemplateItemId`.
- **Blokkerer:** Nei.
- **Ledetid:** Egne maler må finnes i tenanten eller være lagret som `.pnp`-filer. Teams-maler står i 8.3.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.7 Hvor mange eiere skal en bestilling ha?

- **Hvorfor:** Med krav om 2 eiere har området fortsatt en eier når én slutter.
- **Havner i:** `MinimumOwners` (standard `1`). Webdelegenskapen `autoOwner` legger inn bestilleren som eier.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.8 Hvilket språk og hvilken tidssone skal områdene ha?

- **Hvorfor:** Språket settes når området opprettes, og kan ikke endres etterpå. Har rotområdet i tenanten et annet språk enn brukerne bestiller, kan gruppeområder få feil språk. Se [Språk på gruppeområder](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Group-site-language.md) for workarounden.
- **Havner i:** `DefaultLCID` (standard `1044`) og `DefaultTimeZone` (standard `4`). Listene `Locales` og `Time Zones` begrenser valgene. `EnableGroupLanguageRetry` slår på workarounden.
- **Blokkerer:** Nei. Forhåndssjekken viser språket på rotområdet.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.9 Skal nye områder få andre standardinnstillinger?

- **Hvorfor:** Løsningen kan sette lagringskvote, utløpsdato, funksjoner og synkronisering av dokumenter for nye områder. Alle er av eller tomme som standard.
- **Havner i:** `DefaultStorageQuota`, `DefaultStorageQuotaWarning`, `EnableExpirationDate`, `FeaturesToActivate`, `DisableDocumentSync` og `EnableAllowAccessRequests` i `Provisioning Request Settings`.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 5.10 Hvilken logo, hvilke farger og hvilket firmanavn skal brukes?

- **Hvorfor:** E-postene og nye områder bruker logo og farger fra innstillingene. `CompanyName` står i invitasjonene til gjester og har `SoftwareOne` som standardverdi. `LogoPath` peker til en plassholder som standard.
- **Havner i:** Parameteren `siteLogoPath`, som gir logo på nye kommunikasjonsområder og teamområder uten gruppe. Innstillingene `LogoPath`, `EmailAccentColor` og `CompanyName`.
- **Blokkerer:** Nei. `siteLogoPath` står i parameterfila, så ta den med hvis svaret er klart.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 6. Navn

Dokumentasjon: [Navnekonvensjoner](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Naming-conventions.md) og [Installasjonsveiledningen, Steg 2](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#steg-2-oppdatere-parametersjson).

### 6.1 Skal områdene ha prefiks eller suffiks i navnet?

- **Hvorfor:** En navnekonvensjon viser hva slags område det er, og at det er bestilt gjennom Bestillingsportalen.
- **Havner i:** `UseNamingConventions` og raden `NamingConvention`, kolonnene `PrefixText` og `SuffixText`, i `Provisioning Request Settings`. Per type: kolonnene `Prefix Text` og `Suffix Text` i `Provisioning Types`.
- **Blokkerer:** Nei.
- **Merk:** Webdelen i 1.2.0 bruker bare tekst i prefiks og suffiks. Er `UseNamingConventions` `true`, bruker den den globale konvensjonen, ellers konvensjonen på typen. Attributter fra brukerprofilen og konvensjoner på Teams-maler blir ikke brukt.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.2 Skal prefikset stå i visningsnavnet, i aliaset eller i begge?

- **Hvorfor:** Aliaset bestemmer URL-en og e-postadressen til gruppen. Visningsnavnet er det brukerne ser i Teams og SharePoint.
- **Havner i:** Webdelen i 1.2.0 legger prefiks og suffiks på både visningsnavnet og aliaset. Skal prefikset bare stå i det ene, krever det en endring i løsningen.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.3 Hva skal skje med æ, ø og å i aliaset?

- **Hvorfor:** Webdelen lager aliaset av tittelen. Den fjerner mellomrom og alle tegn utenom a–z, A–Z, 0–9 og bindestrek, så «Mitt nye område» blir `Mittnyeomrde`. Visningsnavnet beholder æ, ø og å.
- **Havner i:** Webdelen. Aliaset er låst i standard feltoppsett. Omskriving til for eksempel `ae`, `o` og `a` krever en endring i løsningen.
- **Blokkerer:** Nei.
- **Merk:** Aliaset er maks 64 tegn, med prefiks og suffiks.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.4 Har tenanten blokkerte ord eller en navnepolicy for grupper?

- **Hvorfor:** Logic Appen `SyncGroupSettings` henter blokkerte ord fra gruppeinnstillingene i Entra ID. Webdelen i 1.2.0 kontrollerer ikke tittelen mot ordene. Har tenanten en navnepolicy med prefiks i Entra ID, test om den slår inn på bestillinger, slik at prefikset ikke kommer to ganger.
- **Havner i:** `CustomBlockedWords` i `Provisioning Request Settings`, fylt av `SyncGroupSettings`. Navnepolicyen ligger i Entra ID.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.5 Hva skal bestillingsområdet hete, og hvilken URL skal det ha?

- **Hvorfor:** Aliaset bestemmer URL-en og e-postadressen til gruppen bak området. Aliaset deler navnerom med alle brukere og grupper i tenanten, og forhåndssjekken stopper hvis det er opptatt.
- **Havner i:** Parametrene `requestsSiteName` (visningsnavn, standard `Bestillingsportalen`) og `requestsSiteAlias` (standard `bestillingsportalen`).
- **Blokkerer:** Installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.6 Skal tenanten ha mer enn én installasjon?

- **Hvorfor:** Hver installasjon får sitt eget område og sitt eget navn i instansvelgeren i Teams-appen. Et eksempel er én installasjon per forretningsenhet.
- **Havner i:** Parameteren `provisionInstanceTitle`. Webdelegenskapen `provisionUrl` på sidene. Se [Flere instanser i samme tenant](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#flere-instanser-i-samme-tenant).
- **Blokkerer:** Installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.7 Hvilken administrert bane bruker tenanten, `sites` eller `teams`?

- **Hvorfor:** `deploy.ps1` bygger URL-ene fra verdien. Står den som `sites` i en tenant som bruker `teams`, blir URL-ene feil.
- **Havner i:** Parameteren `managedPath`, fra innstillingen «Opprett gruppeområder under» i SharePoint admin center. `GenerateParameters.ps1` kan lese den fra tenanten. Per type: kolonnen `Managed Path` i `Provisioning Types`.
- **Blokkerer:** Installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 6.8 Hva skal ressursgruppen og managed identity hete?

- **Hvorfor:** Navnet på managed identity er synlig for brukerne, for eksempel i aktivitetsfeeden i Teams når noen legges til i et team. Endres navnet senere, oppretter `deploy.ps1` en ny identitet som må få rollene på nytt. Kunden kan ha egne navneregler for Azure.
- **Havner i:** Parametrene `uamiName` (standard `bestillingsportalen-uami`) og `resourceGroupName` (standard `rg-bestillingsportalen`).
- **Blokkerer:** Installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 7. Sikkerhet og klassifisering

Dokumentasjon: [Datatilgang og sikkerhet](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Data-access-security.md), [Sensitivitetsmerker](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Sensitivity-labels.md) og [Oppbevaringsmerker](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Retention-labels.md).

### 7.1 Krever kunden en sikkerhetsvurdering før installasjonen?

- **Hvorfor:** Løsningen får blant annet app-rollene `Sites.FullControl.All` og `Group.ReadWrite.All`. Kunden kan ha krav om at slike tilganger vurderes før de godkjennes. Tilgangene for gjesteinvitasjon, Viva Engage og sensitivitetsmerker kan fjernes hvis funksjonene ikke brukes.
- **Havner i:** Underlaget er [Teknisk løsningsbeskrivelse](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Teknisk-losningsbeskrivelse.md) og [Datatilgang og sikkerhet](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Data-access-security.md).
- **Blokkerer:** Installasjonen, hvis kunden krever vurderingen.
- **Ledetid:** Kundens egen prosess.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 7.2 Skal kunden bruke sensitivitetsmerker eller klassisk gruppeklassifisering?

- **Hvorfor:** Med sensitivitetsmerker velger brukeren merke i bestillingen, og merket styrer blant annet personvern og gjestetilgang på gruppen. Webdelen i 1.2.0 har felt for sensitivitetsmerker og mangler felt for klassisk klassifisering.
- **Havner i:** `EnableSensitivityLabels`, `DefaultSensitivityLabel` og `RequireSensitivityLabel` i `Provisioning Request Settings`. Listen `IP Labels`, kolonnen `Enabled`. Per type: `Default Sensitivity Label`. For biblioteker: `EnableSensitivityLabelsLibrary` og `DefaultSensitivityLabelLibrary`.
- **Blokkerer:** Nei. Funksjonen slås på etter installasjonen uten ny kjøring av `deploy.ps1`.
- **Ledetid:** Merkene må være aktivert for grupper og områder, og opprettet og publisert i Purview. Vent 24 timer etter publiseringen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 7.3 Skal eierne invitere gjester gjennom Bestillingsportalen?

- **Hvorfor:** Webdelen Inviter gjester legges på sidene der eierne skal invitere. Bestilleren blir registrert som sponsor for gjesten i Entra ID. Invitasjonen viser firmanavnet fra `CompanyName` (se 5.10).
- **Havner i:** Webdelen `InviteGuests` med egenskapen `guestRequestSiteUrl`. Listen `Guest Requests` på bestillingsområdet, der de som inviterer, trenger skrivetilgang.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 7.4 Skal alle gjester inn i en felles gruppe?

- **Hvorfor:** En felles gruppe gir alle gjester grunntilgang ett sted, for eksempel lesetilgang på hub-området. Gruppen må være opprettet i Entra ID med tildelt medlemskap. Grupper som er synkronisert fra lokalt AD, dynamiske eller rolletildelbare grupper og distribusjonslister kan ikke brukes.
- **Havner i:** Parameteren `guestEntraGroup`, helst med objekt-ID.
- **Blokkerer:** Installasjonen, hvis kunden vil ha gruppen. Forhåndssjekken stopper når gruppen ikke kan brukes.
- **Ledetid:** Gruppen må opprettes i Entra ID før installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 7.5 Skal ekstern deling være mulig, og for hvilke typer?

- **Hvorfor:** Hver type kan vise eller skjule valget om ekstern deling i bestillingen. Delingsinnstillingene i tenanten setter grensen for hva et område kan få.
- **Havner i:** Listen `Provisioning Types`, kolonnene `External Sharing`, `Default Visibility` og `Default Confidential Data`. Innstillingene `DefaultExternalSharingSetting` og `EnableExternalSharingByDefault`.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 7.6 Skal områdene få oppbevaringsmerker?

- **Hvorfor:** Merket settes på dokumentbiblioteket `Documents` i området. Merkene legges inn i listen for hånd, med navnet nøyaktig som i Purview.
- **Havner i:** `EnableRetentionLabels`, `DefaultRetentionLabel` og `RequireRetentionLabel`. Listen `Retention Labels`, kolonnen `Label Name`. Per type: `Default Retention Label`.
- **Blokkerer:** Nei.
- **Ledetid:** Vent 24 timer etter at merkene er opprettet og publisert.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 7.7 Kan installasjonen sende en installasjonsmelding?

- **Hvorfor:** `deploy.ps1` sender én melding til Prosjektportalen-teamet med adressen til bestillingsområdet, versjonen og tidspunktet. Meldingen har ingen brukernavn og ingen parameterverdier. Kunden kan ha krav om at ingenting sendes ut av tenanten.
- **Havner i:** Bryteren `-SkipPingback` til `deploy.ps1`. Se [Installasjonsmelding](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#installasjonsmelding--skippingback).
- **Blokkerer:** Installasjonen.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 8. Teams

Dokumentasjon: [Teams Templates](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Teams-templates.md).

### 8.1 Hvilke Teams-innstillinger skal nye team ha?

- **Hvorfor:** Innstillingene styrer blant annet hvem som kan opprette kanaler og legge til apper, og hva som er lov i meldinger. Uten egne valg får team uten mal Giphy med strengt filter, medlemmene kan opprette og endre kanaler, og brukerne kan redigere og slette egne meldinger.
- **Havner i:** Til og med 1.2.0: runbooken `CustomerSpecific`, som kunden eier og `deploy.ps1` aldri overskriver. Fra 1.3.0: innstillingen `DefaultTeamSettings` i `Provisioning Request Settings`, som JSON. Den gjelder alle typer som blir team.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 8.2 Skal nye team få en velkomstmelding?

- **Hvorfor:** Meldingen postes i den generelle kanalen når teamet er opprettet. Standardteksten er på norsk og viser til hjelpesenteret til Microsoft.
- **Havner i:** `TeamsWelcomeMessage` i `Provisioning Request Settings`. HTML er tillatt.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 8.3 Skal team opprettes fra maler eller ved kloning?

- **Hvorfor:** Maler fra Teams admin center gir kanaler og apper, og bare maler på engelsk (USA) blir hentet. Kloning kopierer kanaler og faner fra et eksisterende team og bytter ut eiere og medlemmer. Feltet for Teams-mal er skjult i bestillingsskjemaet til webdelegenskapen `showTeamTemplateField` slås på.
- **Havner i:** Listen `Teams Templates`: `Template Id` for maler fra admin center, `Team Id` for kloning. Innstillingene `RequireTeamsTemplate` og `DefaultTeamsTemplateItemId`. Webdelegenskapen `showTeamTemplateField`.
- **Blokkerer:** Nei.
- **Ledetid:** En ny mal i Teams admin center kan bruke opptil 24 timer før Logic Appen `GetTeamsTemplates` finner den. `GetTeamsTemplates` legger slettede maler inn igjen hver uke, så slå den av når listen er ferdig.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## 9. Drift

Dokumentasjon: [Konfigurasjonsveiledningen, Steg 5](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Configuration-guide.md#steg-5-sette-opp-administratorgruppe), [Oppgraderingsveiledningen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Upgrade.md), [Feilhåndtering](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Error-handling.md) og [E-postmal for overlevering](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Overlevering-e-postmal.md).

### 9.1 Hvem forvalter listene på bestillingsområdet?

- **Hvorfor:** Områdetyper, maler, huber, merker og innstillinger forvaltes i SharePoint-listene. Den som forvalter dem, trenger redigeringstilgang til området.
- **Havner i:** Tilgangen til bestillingsområdet.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 9.2 Hvem er administratorer av løsningen?

- **Hvorfor:** Administratorgruppen ser innstillingsskjermen i appen. Den som skal se kjørehistorikken til Logic Appene, trenger Reader eller Logic App Operator på ressursgruppen.
- **Havner i:** `AdminGroupId` i `Provisioning Request Settings`, med ID til en Microsoft 365-gruppe, et team eller en sikkerhetsgruppe i Entra ID. Roller på ressursgruppen.
- **Blokkerer:** Åpning.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 9.3 Hvem tar imot feil fra brukerne?

- **Hvorfor:** En bestilling som feiler, får status «Space Creation Failed», og appen viser årsaken. Brukerne må vite hvem de skal kontakte, og den personen må kunne feilsøke.
- **Havner i:** Rutinene til kunden. Overleverings-e-posten forteller brukerne hva de skal oppgi.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 9.4 Hvordan skal nye versjoner installeres?

- **Hvorfor:** Nye versjoner installeres med `deploy.ps1 -Upgrade`. Oppgraderingen trenger rettigheter på ressursgruppen og SharePoint-administrator. Legger en versjon til app-roller, trengs også Global Administrator.
- **Havner i:** Driftsrutinen til kunden. Endringene per versjon står i [endringsloggen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/CHANGELOG.md).
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 9.5 Hvem skal ha opplæring?

- **Hvorfor:** Godkjennere, de som forvalter listene, og brukerne trenger ulik opplæring. [Brukerveiledningen](https://github.com/Puzzlepart/bestillingsportalen/blob/main/App-brukerveiledning.md) dekker bestilling, status og gjesteinvitasjon.
- **Havner i:** Planen for opplæring.
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

### 9.6 Hvem skal ha overleveringen, og når åpnes løsningen?

- **Hvorfor:** Etter testbestillingen sender vi overleverings-e-posten med det kunden selv må gjøre før åpning. Datoene for installasjon, testbestilling og åpning bestemmer når punktene med ledetid må være ferdige.
- **Havner i:** [E-postmal for overlevering](https://github.com/Puzzlepart/bestillingsportalen/blob/main/Overlevering-e-postmal.md).
- **Blokkerer:** Nei.
- **Svar:**
- **Eier hos kunden:**
- **Status:** Åpen

## Oppsummering

### Blokkerende punkter

Alle punkter med **Blokkerer** `Installasjonen` eller `Åpning` og status `Åpen` eller `Tiltak`. Punktene som blokkerer installasjonen, står først.

| Punkt | Hva mangler | Eier hos kunden | Ledetid | Frist |
|--|--|--|--|--|
| | | | | |

### Andre åpne punkter

De andre punktene med status `Åpen` eller `Tiltak`.

| Punkt | Hva mangler | Eier hos kunden |
|--|--|--|
| | | |

### Avtalt videre

- **Installasjon:** <dato>
- **Testbestilling:** <dato>
- **Åpning for brukerne:** <dato>
- **Neste møte:** <dato>

### Andre punkter fra møtet

- <det som ble tatt opp og ikke passer under spørsmålene over>
