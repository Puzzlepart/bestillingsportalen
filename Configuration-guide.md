# Konfigurasjonsveiledning

Denne veiledningen tar over der [Installasjonsveiledningen](./Deployment-guide.md) slutter: `deploy.ps1` har kjørt, API-tilkoblingene er autorisert med tjenestekontoen, og app-rollene er tildelt. Stegene her krever ingen Azure-tilganger — de gjøres i SharePoint og Teams, og kan utføres av den som skal konfigurere og forvalte løsningen.

Innstillingene for Bestillingsportalen finnes i `Provisioning Request Settings`-listen på Bestillingsportalen-området, som nøkkel/verdi-par (Title/Value). Standardverdiene seedes av PnP-malen ved installasjon (`<pnp:DataRows>` i `Source/Templates/Objects/Lists/Provisioning Request Settings.xml`) — eksisterende elementer røres aldri ved re-apply, og manglende standardelementer legges til.

Versjon 1.3.0 fjernet innstillinger som ingen del av løsningen brukte. Se [Fjernet i 1.3.0](#merknad-fjernet-i-130) hvis du leter etter en av dem.

## Steg 1: Konfigurere godkjenningsprosess

Godkjenning av bestillinger i løsningen kan skje på to måter:

- Godkjennings-e-post med Approve/Reject-knapper, sendt til godkjenner(ne).
- Microsoft Teams Adaptive Card-godkjenning (adaptivt kort postet i en Teams-kanal).

Godkjenningen kan også slås av helt, se [Steg 6](#steg-6-valgfritt-slå-av-godkjenningen).

Godkjenningen kjøres av Logic Appen `ProcessApprovalRequest`, som `deploy.ps1` har deployet. Den starter når status på en bestilling i **`Provisioning Requests`**-listen endres til **`Submitted`**, det vil si når brukeren sender inn bestillingen i webdelen eller Teams-appen. Det er ingenting å importere eller aktivere. Se [Godkjenningsflyt](./Approval-flow.md) for hvordan den virker.

Følg stegene for å konfigurere Bestillingsportalen-innstillingene avhengig av hvilken godkjenningsmetode du vil bruke.

### Godkjennings-e-post

1. Gå til SharePoint-området opprettet som del av installasjonen.
2. Finn `Provisioning Request Settings`-listen og åpne den.
3. Rediger listeelementet `ApproverEmail` og sett `Value`-feltet til e-post/UPN for en **enkelt bruker** ELLER en **Microsoft 365-gruppe**.
4. Sørg for at verdien på listeelementet `PostToTeams` er satt til `false`.
5. Lagre endringene.

Godkjenninger sendes nå som godkjennings-e-post. E-posten har ikke kommentarfelt. Trenger dere begrunnelse fra godkjenneren, bruk Teams-metoden.

### Teams

1. Opprett (ELLER bruk et eksisterende) Microsoft Teams-team for godkjennings-adaptive cards. Du kan koble **Bestillingsportalen**-SharePoint-området (-gruppen) til et nytt Teams-team.
2. Opprett (ELLER bruk en eksisterende) kanal i samme team for godkjenningskortene. Det er her de vil postes.
3. Legg til brukerne som skal godkjenne bestillinger i teamet.
4. I Teams-klienten, klikk på ellipsisen og velg `Get link to channel`.

![Microsoft Teams get link to channel screenshot](/Images/LinkToChannel.png)

5. Klikk `Copy` for å kopiere lenken til utklippstavlen.

![Get link to channel screenshot](/Images/LinkToChannelCopy.png)

6. Trekk ut Group Id og Channel Id fra lenkestrengen som vist nedenfor:

https://teams.microsoft.com/l/channel/<span style="color:red">19%3af221b1abbb214c4b8b5fe3d7e4074194%40thread.tacv2</span>/Request%2520Approvals?groupId=<span style="color:green">00000000-0000-0000-0000-000000000000</span>&tenantId=<tenant-id>

Teksten i <span style="color:red">rødt</span> er Channel Id. Teksten i <span style="color:green">grønt</span> er Group Id.

7. Gå til SharePoint-området opprettet som del av installasjonen.
8. Finn `Provisioning Request Settings`-listen og åpne den.
9. Rediger listeelementet `PostToTeams` og sett `Value`-feltet til `true`.
10. Rediger listeelementet `TeamsChannelID` og sett `Value`-feltet til Channel Id du trakk ut.
11. Rediger listeelementet `TeamsTeamID` og sett `Value`-feltet til Group Id du trakk ut.
12. Legg til tjenestekontoen som medlem i teamet – dette er påkrevd, ellers vil ikke kortene postes.

Godkjenninger bruker nå adaptive cards i Teams. Gå tilbake til denne seksjonen hvis du senere ønsker å bytte til godkjennings-e-post.

#### Egen Teams-kanal per områdetype

Valgfritt. Kanalen du satte opp over, brukes for alle områdetyper. Skal en type godkjennes i en annen kanal, setter du kanalen på typen:

1. Finn Channel Id og Group Id for kanalen, som i steg 4–6 over. Kanalen kan ikke være privat.
2. Åpne listen `Provisioning Types`, og rediger typen.
3. Sett `Teams Channel ID` til Channel Id.
4. Ligger kanalen i et annet team enn det i `TeamsTeamID`, setter du `Teams Team ID` til Group Id. Ellers lar du feltet stå tomt.
5. Legg til tjenestekontoen og godkjennerne som medlemmer i teamet.

Typer uten `Teams Channel ID` bruker fortsatt kanalen i `Provisioning Request Settings`. Se [Godkjenningsflyt](./Approval-flow.md#egen-kanal-per-områdetype).

### Kontroller godkjenneren

Kjør `Test-Installation.ps1` før den første bestillingen (se [Steg 7](#steg-7-verifiser-med-en-testbestilling)). Punktet `SharePoint: approver` viser hvem godkjenningen går til:

- `MISSING`: Godkjenningen har ingen mottaker. `EnableAutoApproval` er av, Teams-kortet er ikke satt opp, og `ApproverEmail` er tom. Hver bestilling får da status `Not Submitted`.
- `WARNING`: `PostToTeams` er `true`, men `TeamsTeamID` eller `TeamsChannelID` er tom, så godkjenningen går som e-post.

Punktet `SharePoint: approval channels per type` viser typene som har egen kanal. Det gir `WARNING` når `PostToTeams` er av, når en type har `Teams Team ID` uten `Teams Channel ID`, og når en kanal mangler team.

Se [Når godkjenningen ikke kan sendes](./Approval-flow.md#når-godkjenningen-ikke-kan-sendes).

## Steg 2: Gi brukerne tilgang til å bestille

Legg brukerne som skal bestille, inn i gruppen **Bestillingsportalen-bestillere** på bestillingsområdet. På engelske områder heter gruppen **Bestillingsportalen Requesters**. `deploy.ps1` lager gruppen og gir den tillatelsene brukerne trenger:

| Hvor | Tillatelse |
|--|--|
| Bestillingsområdet | Lese |
| `Provisioning Requests` | Bidra |
| `Guest Requests` | Bidra |
| `Guest Removals` | Legg til uten å endre, se [Tillatelsene på Guest Removals](#tillatelsene-på-guest-removals) |

Slik legger du inn brukerne:

1. Åpne forsiden av bestillingsområdet.
2. Klikk gruppenavnet under **Hvem kan bestille?**, nederst i kolonnen Administrasjon.
3. Klikk **Ny** og legg inn brukerne. Du kan også legge inn en gruppe fra Entra ID, for eksempel en gruppe med alle ansatte.

Eierne av området eier gruppen. Bare de kan endre hvem som er med.

> [!IMPORTANT]
> Bestillergruppen har **`Contribute`** (Bidra). Gi ikke sluttbrukerne `Edit` (Redigere) eller mer på `Provisioning Requests` (sikkerhetsmeldingen GHSA-hqv3-3828-74v5):
>
> - `Edit` gir også rett til å administrere listen. Med den kan brukeren redigere andres bestillinger og slå av innholdsgodkjenningen.
> - `Design` og `Full Control` gir rett til å godkjenne bestillinger i listen. Det skal bare eierne av området ha.
>
> Listen har innholdsgodkjenning og elementnivåtillatelser: alle med tilgang kan lese alle bestillinger, men bare redigere og slette sine egne. En bestilling blir bare provisjonert når `ProcessApprovalRequest` eller en eier har godkjent den. Se [Innholdsgodkjenning](./Approval-flow.md#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres). `deploy.ps1` setter opp listen. På en eksisterende installasjon bytter `deploy.ps1 -Upgrade` også `Edit` ut med `Contribute` på listen. `Test-Installation.ps1` advarer når noen andre enn eierne og medlemmene av området har `Edit` eller mer.

> Administratorer som skal se kjørehistorikken til godkjenningen, trenger ikke lenger tilgang til en flyt i Power Automate. De trenger rollen **Reader** (se) eller **Logic App Operator** (se og kjøre på nytt) på ressursgruppen, og finner kjøringene under `ProcessApprovalRequest` i Azure-portalen.

### Slik lager `deploy.ps1` gruppen

`deploy.ps1` sjekker gruppen hver gang malen anvendes på området, også ved oppgradering. Finnes gruppen, legger skriptet bare til tillatelser som mangler. Det fjerner aldri noe. Arver en av listene tillatelsene fra området, får den egne tillatelser med en kopi av områdets, så ingen mister tilgang. Resultatet står i oppsummeringen på linjen `Requesters group`.

Gruppen lages ikke med `-SkipSharepointSite`, med `-Force` mot et område som finnes, eller når du svarer `n` på spørsmålet om å anvende malen. Da lar skriptet området være urørt, og oppsummeringen viser `SKIPPED`. `Test-Installation.ps1` sier fra med en `WARNING` under «SharePoint: group for the people who order» når gruppen mangler eller ikke har tillatelsene.

Har dere gitt brukerne tilgang på en annen måte, for eksempel Bidra til gruppen Besøkende på `Provisioning Requests`, blir den tilgangen stående. Rediger byttes ut med Bidra, se merknaden over. Flytt brukerne inn i bestillergruppen, og fjern den gamle tilgangen selv.

### Lage gruppen for hånd

Kan ikke `deploy.ps1` lage gruppen, kan du gjøre det selv:

1. Gå til bestillingsområdet og klikk **Innstillinger** (tannhjulet) > **Områdetillatelser** > **Avanserte innstillinger for tillatelser**.
2. Klikk **Opprett gruppe**. Gi den navnet `Bestillingsportalen-bestillere`, la eiergruppen til området eie den, og gi den tillatelsen **Lese**.
3. Åpne listen `Provisioning Requests` og gå til **Listeinnstillinger** > **Tillatelser for denne listen**. Klikk **Stopp arv av tillatelser**, og gi gruppen **Bidra**.
4. Gjør det samme på listen `Guest Requests`.
5. Skal brukerne kunne fjerne gjester, gi gruppen **Legg til uten å endre** på listen `Guest Removals`. Se [Tillatelsene på Guest Removals](#tillatelsene-på-guest-removals).

Bruk navnet over, slik at lenken på forsiden og sjekklisten finner gruppen.

## Steg 3: Kjøre/konfigurere støttende Logic Apps

Det finnes noen støttende Logic Apps som bør kjøres manuelt etter første installasjon.

Disse er konfigurert med tilbakevendende triggere og kjører ukentlig som standard. Du kan endre kjørefrekvensen til en plan som passer organisasjonen din.

Detaljer om disse:

- **GetHubSites** – Henter alle Hub Sites i tenanten og oppretter dem som listeelementer i `Hub Sites`-listen.
- **GetSiteTemplates** – Henter alle SharePoint Site Templates installert i tenanten og oppretter dem som listeelementer i `Site Templates`-listen.
- **GetTeamsTemplates** – Henter Teams-maler konfigurert i Teams Admin Center og oppretter referanser til disse som listeelementer i `Teams Templates`-listen.
- **SyncGroupSettings** – Henter gruppe-innstillinger (blokkerte ord og klassifiseringer) fra Entra ID og oppdaterer listeelementer i `Provisioning Request Settings`-listen. `SiteClassifications` overskrives bare når Entra ID har en `ClassificationList` med verdier. Se [Klassifisering i bestillingsskjemaet](#merknad-klassifisering-i-bestillingsskjemaet).
- **SyncLabels** – Henter alle sensitivitetsmerker fra Purview i tenanten og legger dem til i `IP Labels`-listen.

> **MERK:** `ProcessGuestRequest` Logic App trigges automatisk når et nytt element legges til i `Guest Requests`-listen (1-min polling) og skal **ikke** kjøres manuelt. Det samme gjelder `ProcessGuestRemoval`, som trigges av nye elementer i `Guest Removals`, og `ProcessApprovalRequest`, som trigges når en bestilling får status `Submitted`. Alle tre deployes som del av `deploy.ps1`.

**Raskest: kjør alle med sjekklisten.** `Test-Installation.ps1 -TriggerLogicApps` starter alle Logic Apps med tidsstyrt trigger samtidig, venter på resultatet (opptil 10 minutter, juster med `-LogicAppTimeoutMinutes`) og viser én linje per Logic App i sjekklisten. Linjen viser `OK` med kjøretid, eller `MISSING` med handlingen som feilet og feilkoden. Det krever Logic App Contributor (eller Contributor) på ressursgruppen. Lesetilgang holder for resten av sjekklisten. Deaktiverte Logic Apps startes ikke. Se [Steg 7](#steg-7-verifiser-med-en-testbestilling).

```powershell
./Test-Installation.ps1 -ParametersPath .\parameters-<tenant>.json -TriggerLogicApps
```

Slik kjører du dem manuelt i portalen:

1. Gå til Azure Portal (portal.azure.com).
2. Finn ønsket Logic App, f.eks. `GetHubSites`. Du kan enten søke i søkefeltet eller finne ressursgruppen fra installasjonen og finne Logic App-en der.
3. Velg Logic App-en.
4. Klikk `Run Trigger > Run`.
5. Når Logic App-en har kjørt, skal statusen i kjørehistorikken være `Succeeded`.
6. Gjenta stegene for hver Logic App.

## Steg 4 (valgfritt): Koble typene til et hub-område

Brukerne velger ikke mal eller hub-område i bestillingsskjemaet. Typen i `Provisioning Types` bestemmer begge. Listene `Site Templates` og `Hub Sites` fylles av Logic Appene i Steg 3, og du trenger ikke endre dem.

Slik kobler du områdene av en type til et hub-område:

1. Finn ID-en til hub-området i kolonnen `HubSiteId` i listen `Hub Sites`.
2. Åpne listen `Provisioning Types` og rediger typen.
3. Sett `Join Hub` til `true`, og lim inn ID-en i `Default Hub`.

Står `Default Hub` tom, bruker webdelen hub-området til området der webdelen ligger. Ligger webdelen på et område utenfor et hub-område, blir det nye området ikke koblet til noe. Se [Provisioning Types](./Provisioning-types.md).

## Steg 5: Bestemme hvem som er administrator

Administratorene av Bestillingsportalen er brukerne med Full kontroll på Bestillingsportalen-området, det vil si eierne av området. Du trenger ingen egen administratorgruppe.

Brukere med Full kontroll ser to knapper som andre ikke ser:

- «Innstillinger» i bestillingsskjemaet, som viser innstillingene fra `Provisioning Request Settings`
- Teams-konfigurasjonen i Teams-appen, som redigerer `SiteAssets/TeamsAppConfig.json`

Slik gjør du en bruker til administrator:

1. Gå til SharePoint-området opprettet som del av installasjonen.
2. Legg brukeren til som eier av området under `Settings` → `Site permissions`.

Menyvalget «Innstillinger» øverst i webdelen vises for alle som standard. Slik skjuler du det:

1. Rediger siden med webdelen og åpne webdelens egenskaper.
2. Slå på «Skjul "Innstillinger" meny» under «Skjul/vis».

Da vises menyvalget bare for områdeadministratorer på området der siden ligger.

Innstillingsskjermen viser bare innstillingene. Endringer gjør du i `Provisioning Request Settings`-listen. Å skjule menyen er ikke tilgangskontroll: alle som kan bestille, har lesetilgang til området og kan lese listen (se [Steg 2](#steg-2-gi-brukerne-tilgang-til-å-bestille)).

## Steg 6 (valgfritt): Slå av godkjenningen

Skal bestillinger gå rett til provisjonering uten godkjenning, slår du av godkjenningen i `Provisioning Request Settings`-listen.

Rediger listeelementet `EnableAutoApproval` og sett `Value`-kolonnen til `true`.

Bestillinger sendes inn med status `Submitted` som ellers. `ProcessApprovalRequest` godkjenner dem automatisk, og provisjoneringen starter umiddelbart. Se [Slå av godkjenningen](./Approval-flow.md#slå-av-godkjenningen).

## Språk og tidssone på nye områder (valgfritt)

Nye områder får språket i `DefaultLCID` og tidssonen i `DefaultTimeZone` fra `Provisioning Request Settings`. Etter installasjon er verdiene 1044 (norsk bokmål) og 4 ((UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna).

Bestem språket før løsningen tas i bruk, fordi språket på et område ikke kan endres etterpå. Hvis tenantens rot-område har et annet språk, les merknaden om rot-områdets språk i [Installasjonsveiledningen](./Deployment-guide.md) først.

Hvordan du endrer verdiene, og hvordan brukerne kan velge selv, står i [Regionale innstillinger](./Regional-settings.md).

## Steg 7: Verifiser med en testbestilling

**Kjør sjekklisten først.** `Source/Scripts/Test-Installation.ps1` bruker samme parameterfil og innlogginger som `deploy.ps1`, og sjekker alt som kan sjekkes automatisk: bestillingsområdet med listene, versjonsstempelet, rester av det som er fjernet i 1.3.0, registreringen i `bp_ProvisionUrls`, at godkjenningen har en mottaker, tjenestekontoens tilgang til området, SPFx-pakkene og Teams-appen, app-rollene til begge managed identities, runbookene, API-tilkoblingene og Logic Apps med siste kjøring. Skriptet endrer ingenting.

```powershell
./Test-Installation.ps1 -ParametersPath .\parameters-<tenant>.json
```

Hvert punkt får `OK`, `MISSING`, `WARNING`, `UNKNOWN` eller `SKIPPED`, og en `Fix`-linje som sier hva som må gjøres. Rett opp alle `MISSING` og kjør skriptet på nytt — exit-koden er 0 når ingenting mangler. `UNKNOWN` betyr at et oppslag ikke fikk svar, som regel fordi kontoen mangler lesetilgang (SharePoint-administrator og Reader på ressursgruppen er nok). Godkjennings-Logic Appen `ProcessApprovalRequest` sjekkes sammen med de andre Logic Appene. Selve testbestillingen kan ikke sjekkes av skriptet, og står som `SKIPPED` med hva som må sjekkes for hånd. Etter `deploy.ps1 -SharePointOnly` kjøres skriptet med `-SharePointOnly`. Er installasjonen kjørt med `deploy.ps1 -SkipTeamsApp`, kjøres skriptet med `-SkipTeamsApp`. Da står Teams-appen som `SKIPPED`.

Med `-TriggerLogicApps` kjører skriptet i tillegg Logic Apps med tidsstyrt trigger og venter på resultatet, som beskrevet i [Steg 3](#steg-3-kjørekonfigurere-støttende-logic-apps). Det er den raskeste måten å se at app-rollene og API-tilkoblingene faktisk virker, før testbestillingen. Kjøringene fyller listene slik de ellers gjør ukentlig, og det er det eneste skriptet da endrer. En kjøring som feiler, blir `MISSING`. Er app-rollene tildelt det siste døgnet, kan en 401/403 være token-cachen, og da sier `Fix`-linjen når det er verdt å prøve igjen.

Med `-TestProvision` bestiller skriptet i tillegg et testområde og følger det til det er ferdig. Bestillingen legges i `Provisioning Requests`-listen med de samme feltene som webdelen fyller ut. Kontoen som er logget inn i SharePoint, blir eier og bestiller. Navnet er `BP-test <tidspunkt>`, og aliaset er `bptest<tidspunkt>`. Skriptet viser hver statusendring og registrerer resultatet i sjekklisten: `OK` ved `Space Created`, `MISSING` med `StatusReason` ved `Space Creation Failed`, og `MISSING` med `Comments` ved `Not Submitted`, det vil si når godkjenningen ikke kunne sendes. Til slutt sletter det testområdet: en Microsoft 365-gruppe slettes (kan gjenopprettes i 30 dager, og området følger med), og et vanlig område flyttes til papirkurven. Bestillingselementet beholdes som dokumentasjon.

```powershell
./Test-Installation.ps1 -ParametersPath .\parameters-<tenant>.json -TriggerLogicApps -TestProvision
```

- **Godkjenning:** følger innstillingen `EnableAutoApproval`, slik webdelen gjør. Er den av, må noen godkjenne bestillingen i Teams eller i godkjennings-e-posten mens skriptet venter. Skjer ikke det innen tidsgrensen (`-TestProvisionTimeoutMinutes`, standard 30), slettes bestillingen, slik at en sen godkjenning ikke oppretter noe.
- **Type:** `-TestProvisionType` velger bestillingstype, med `InternalTitle` eller `Title` fra `Provisioning Types`. Standard er `Office 365 Group`, en gruppe med område uten Teams og hub. Typer som kobles til en hub eller bruker en mal, støttes ikke ennå.
- **Når testen ikke kjøres:** testen kjøres bare når ingen punkter over står som `MISSING`. Den ville ellers feilet på det som mangler og etterlatt en halvferdig gruppe.
- **Ved tidsgrensen:** er bestillingen fortsatt under oppretting når tidsgrensen nås, slettes ingenting. Skriptet sier hva som må slettes når den er ferdig.

Testbestillingen erstatter ikke en bestilling gjort som vanlig bruker. Den tester ikke webdelen og tilgangene i Steg 2.

Når sjekklisten er ren, sender du testbestillingen. Send en bestilling gjennom hele løpet før løsningen annonseres for brukerne — det er den eneste testen som dekker alle leddene samlet: tilganger, godkjenning, Logic Apps, runbook-konfigurasjon og varsling.

1. **Test som en vanlig bruker** — ikke som tjenestekontoen og ikke som administratoren som installerte. Det verifiserer tilgangene fra Steg 2 og den normale eier-flyten i provisjoneringen.
2. Send inn en testbestilling via webdelen eller Teams-appen — gjerne av en type med Teams-avhuking og hub-tilknytning, så testes mest mulig.
3. Godkjenn bestillingen (godkjennings-e-post eller Teams-kort, avhengig av Steg 1).
4. Følg statusfeltet i `Provisioning Requests`-listen: `Submitted` → `Approved` → `Space Creation` → `Space Created`. Logic App-en kjører på 1-minutts polling og gruppeprovisjonering har innebygde ventetider, så regn med 10–15 minutter totalt.
5. Verifiser resultatet: området/teamet finnes, riktige eiere og medlemmer, hub-tilknytning og regionale innstillinger (språket og tidssonen fra `DefaultLCID` og `DefaultTimeZone`) er på plass, og bestilleren har fått e-post og adaptivt kort.
6. Ved **`Space Creation Failed`**: les `StatusReason`-feltet på bestillingen — det navngir steget som feilet og feilmeldingen. For runbook-feil: åpne `ConfigureSpace`-jobben i Automation-kontoen og les stegtabellen nederst i loggen (`Succeeded`/`Skipped`/`Failed` per konfigurasjonssteg). Se [Feilhåndtering](./Error-handling.md).

> **Det første døgnet etter installasjon kan gi falske feil.** App-rollene tildeles under deployen, men managed identity-tokens utstedes med rollene som gjaldt på utstedelsestidspunktet og caches i opptil ~24 timer i Azure-infrastrukturen. De første timene kan Logic Apps og runbooks derfor få sporadiske 401/403 eller Graph-feil av typen `Roles on the request ''` — også blandet, der noen kall lykkes og andre feiler i samme kjøring — selv om alt er riktig konfigurert. Dette leger seg selv senest 24 timer etter tildelingen. Feiler testbestillingen med slike symptomer på installasjonsdagen: ikke feilsøk konfigurasjonen — vent, og test på nytt neste dag.

Husk å rydde opp etterpå: slett testområdet/-teamet (slett Microsoft 365-gruppen, så følger området med). Merk at et permanent slettet område/gruppe holder på alias og URL en stund til slettingen har propagert — bruk et annet navn hvis du tester på nytt umiddelbart.

## Konfigurasjonen er nå fullført, og Bestillingsportalen webdel eller Teams app skal være tilgjengelig

Skal løsningen overleveres til kunden, finnes det en [e-postmal for overlevering](./Overlevering-e-postmal.md). Den beskriver hva som er installert, hvordan brukerne bestiller, og har en sjekkliste over det kunden må gjøre før løsningen åpnes for alle.

## Merknad: Forsiden

`deploy.ps1` lager siden `SitePages/Bestillingsportalen.aspx` på bestillingsområdet. Ved ny installasjon blir den forside. Siden har fire rader:

| Rad | Bakgrunn | Innhold |
|--|--|--|
| 1 | Temafargen | Banner med navnet Bestillingsportalen og hva du kan bestille |
| 2 | Ingen | «Slik bestiller du» til venstre og bestillingsknappen til høyre |
| 3 | Lys temafarge | Tre kolonner: «Prosjekter i Prosjektportalen», lenker til bestillingsportalen.no og GitHub, og «Administrasjon» med lenker til `Provisioning Requests`, `Provisioning Types` og `Provisioning Request Settings`. Under lenkene står «Hvem kan bestille?» med en lenke til bestillergruppen |
| 4 | Ingen | Siste bestillinger: de nyeste bestillingene |

Hver lenke har sitt eget ikon. Avsnittet om Prosjektportalen ber brukerne velge typen Prosjektområde, og det har ingen lenke: adressen til Prosjektportalen er ulik i hver tenant.

Bestillingsknappen står på rad uten bakgrunn. Bestillingswebdelen støtter ikke seksjonsbakgrunn, så på en farget rad tegner SharePoint den på et hvitt felt.

Alle med tilgang til området ser hele siden, også bestillingene og lenkene under Administrasjon. De kan lese listene fra før, så siden viser ikke noe de ikke kunne se.

Lenken under «Hvem kan bestille?» går til medlemslisten for bestillergruppen, se [Steg 2](#steg-2-gi-brukerne-tilgang-til-å-bestille). Finnes ikke gruppen når siden lages, går lenken til tillatelsene for området, og oppsummeringen viser en `INFO`.

### Siden lages én gang, og endringene deres blir stående

Skriptet `Source/Scripts/FrontPage.ps1` lager siden fra malen `Source/Templates/FrontPage.xml`. `deploy.ps1` kjører det etter SPFx-pakkene, fordi bestillingswebdelen må finnes i app-katalogen når siden lages. Finnes siden fra før, endrer skriptet ingenting.

Dere kan endre siden som dere vil. Tekst, lenker og webdeler blir stående ved neste oppgradering.

Unntaket er en side i et eldre design som ingen har redigert. Får siden nytt design i en ny versjon av Bestillingsportalen, bytter `deploy.ps1` den ut hvis siden fortsatt har versjon 1.0. Det betyr at ingen har redigert den etter at skriptet publiserte den. Den gamle siden går til papirkurven, og den nye får samme adresse og samme visning. Kan ikke skriptet lage den nye siden, henter det den gamle tilbake fra papirkurven.

Har dere redigert siden, blir den stående. Oppsummeringen viser da en `INFO` om at det finnes et nytt design. Vil dere ha det, kjør `FrontPage.ps1 -IsUpgrade -Replace`, se [Kjøre skriptet alene](#kjøre-skriptet-alene).

Versjonen øker når noen lagrer siden i nettleseren. Endrer dere tekst eller lenker med et skript, kan siden fortsatt ha versjon 1.0. Da bytter neste deploy den ut.

### Ikke slett visningen «Enkel visning»

Siste bestillinger er SharePoints listewebdel på visningen «Enkel visning» i `Provisioning Requests`. På engelske områder heter den «Simple view». Visningen viser tittel, status, type og opprettet dato, med de nyeste bestillingene øverst. Webdelen har middels høyde og bruker ikke radgrensen i visningen: den viser de nyeste bestillingene, og brukeren kan rulle eller åpne hele listen. Visningen sorterer på ID, som alltid er indeksert, så den virker også i lister med over 5 000 bestillinger. Kolonnenavnene kommer fra listen, og status vises med de engelske verdiene og fargene listen har. Kommandolinjen i webdelen er skjult, så brukerne ikke lager bestillinger rett i listen uten bestillingsskjemaet.

`FrontPage.ps1` lager visningen én gang. Den ligger ikke i listemalen, fordi malen sletter og lager en visning med samme navn på nytt ved hver oppgradering. Da får visningen ny ID, og listewebdelen mister den.

Dere kan gi visningen nytt navn eller endre den. Ikke slett den. Er den slettet, gir `FrontPage.ps1` og `Test-Installation.ps1` en `WARNING`, og ingenting lages på nytt av seg selv. Gjør da ett av dette:

- Velg en annen visning i listewebdelen på siden.
- Flytt siden til papirkurven og kjør `FrontPage.ps1 -IsUpgrade` på nytt. Skriptet lager da en ny visning og en ny side.

### Når blir siden forside?

Siden blir alltid forside: ved ny installasjon, ved oppgradering og når `deploy.ps1` kjøres mot et område som fantes fra før. Finnes siden fra før, blir den ikke skrevet over. Bare innstillingen for forside endres.

`Home.aspx` blir aldri endret eller slettet. Vil dere ha `Home.aspx` som forside, må dere sette den igjen etter hver oppgradering. Slik gjør du den nye siden til forside, eller `Home.aspx` til forside igjen:

```powershell
$site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
Set-PnPHomePage -RootFolderRelativeUrl SitePages/Bestillingsportalen.aspx -Connection $site
Set-PnPHomePage -RootFolderRelativeUrl SitePages/Home.aspx -Connection $site
```

Kjør bare den linjen du trenger av de to siste. `<pnpAppId>` finner du i `parameters.json`.

### Hvis bestillingswebdelen mangler

Siden må ha alle webdelene. Kan ikke malen legge til bestillingswebdelen, flytter skriptet siden til papirkurven og gir en `WARNING`. Det skjer for eksempel ved en ny installasjon med `-SkipSPFxDeploy`, eller når pakken ikke er publisert i app-katalogen. Visningen blir liggende. Når pakken er publisert, lager `FrontPage.ps1 -IsUpgrade` siden med samme visning. Det gjør også neste `deploy.ps1`, så sant den ikke hopper over forsiden.

`deploy.ps1` hopper over forsiden med `-SkipSharepointSite`, med `skipApplySPOTemplate` i parameterfilen, med `-Force` mot et område som finnes fra før, og når du svarer `n` på spørsmålet om å anvende malen. Oppsummeringen viser den som `SKIPPED`.

### Kjøre skriptet alene

Skriptet trenger PnP.PowerShell. Kjør det først med `-WhatIf` for å se hva det ville gjort:

```powershell
cd Source/Scripts
$site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
./FrontPage.ps1 -SiteConnection $site -IsUpgrade -WhatIf
```

Kjør samme kommando uten `-WhatIf` for å lage visningen og siden. Bruk alltid `-IsUpgrade` når du kjører skriptet alene. Da følger skriptet regelen for eksisterende områder over, og en forside dere har valgt, blir stående. Uten `-IsUpgrade` blir siden forside uansett.

Vil dere ha det nye designet på en side dere har redigert, legg til `-Replace`. Siden går til papirkurven med endringene deres, og skriptet lager den på nytt med samme adresse og visning. Forsiden endres ikke.

```powershell
./FrontPage.ps1 -SiteConnection $site -IsUpgrade -Replace -WhatIf
```

### Tekstene

Tekstene står i `Source/Scripts/FrontPage.psd1`, på norsk og engelsk. Områder med andre språk får engelsk. Lenkene til bestillingsportalen.no går til de norske sidene på alle språk, fordi nettstedet bare finnes på norsk.

## Merknad: Fjernet i 1.3.0

Versjon 1.3.0 fjernet innstillinger, kolonner og én liste som ingen del av løsningen brukte. De fleste styrte bestillingsskjemaet i Power App, som webdelen har erstattet. Nye installasjoner får dem ikke. Eksisterende installasjoner ryddes når de oppgraderes. Se [Oppgradere til 1.3.0](./Upgrade.md#oppgradere-til-130-det-som-ikke-brukes-fjernes).

### Innstillinger: bruk dette i stedet

| Innstilling | Bruk i stedet |
|---|---|
| `AdminGroupId` | Full kontroll på Bestillingsportalen-området. Se [Steg 5](#steg-5-bestemme-hvem-som-er-administrator). |
| `AllowHubJoin` | `Join Hub` og `Default Hub` på typen i [Provisioning Types](./Provisioning-types.md). Se [Steg 4](#steg-4-valgfritt-koble-typene-til-et-hub-område). |
| `HideExternalSharing` | `External Sharing` på typen i Provisioning Types. |
| `HideSiteTemplate`, `RequireSiteTemplate`, `DefaultSiteTemplateItemId` | `TemplateId` på typen i Provisioning Types. Brukeren velger ikke områdemal i webdelen. |
| `RequireTeamsTemplate`, `DefaultTeamsTemplateItemId` | Ingen. Webdelen forhåndsvelger alltid Teams-malen Standard. |
| `RequireSensitivityLabel` | «Påkrevd felt» for feltet «Følsomhetsetikett» i webdelens egenskaper. Se under tabellen. |
| `RequireRetentionLabel` | «Påkrevd felt» for feltet «Oppbevaringsetikett» i webdelens egenskaper. Se under tabellen. |
| `HideDataClassification` | «Skjul felt» for enkeltfeltene på steget Klassifisering i webdelens egenskaper. |
| `EnableBusinessUnits`, `EnableBusinessUnitsApproval` | Ingen. Forretningsenheter er fjernet, se under. |
| `TenantURL` | Trengs ikke. Logic Appene får tenant-adressen fra installasjonen, og runbookene leser den ut av adressen til området. |
| `AppPriAccentColor`, `AppSecAccentColor` | Temaet på SharePoint-området. Webdelen henter fargene derfra. |
| `CustomerLogo`, `ShowCustomerLogo` | Ingen. Webdelen viser ingen kundelogo. Logoen i e-poster settes med `LogoPath`. |
| `DisableApprovalNotifications` | Ingen. Se [Godkjenningsflyt](./Approval-flow.md). |

Feltene i bestillingsskjemaet konfigurerer du under «Avansert» i webdelens egenskaper:

- «Felt konfigurasjon» (knappen «Konfigurer felter») gjelder alle typer. Her finner du «Påkrevd felt» og «Skjul felt».
- «Konfigurasjon av typer» (knappen «Konfigurer typer») gjelder én type. Her finner du «Påkrevde felt for denne typen» og «Skjulte felt for denne typen».

I Teams-appen ligger de samme innstillingene i `SiteAssets/TeamsAppConfig.json`.

Gjør bare feltet for en etikett påkrevd når funksjonen er slått på, det vil si når `EnableSensitivityLabels` eller `EnableRetentionLabels` er `true`. Ellers er feltet skjult, men fortsatt påkrevd, og bestillingen kan ikke sendes inn uten en standardetikett.

### Forretningsenheter

Listen `Business Units`, kolonnen `BusinessUnit` på bestillingene og de to innstillingene er fjernet. Webdelen hadde ikke noe felt for forretningsenhet, så godkjennerne i listen ble bare brukt for bestillinger laget utenfor webdelen. Godkjenningen går nå alltid til `ApproverEmail` eller Teams-kanalen. Se [Steg 1](#steg-1-konfigurere-godkjenningsprosess).

### Kolonner

Ingen kode leste eller skrev disse kolonnene:

| Liste | Kolonner |
|---|---|
| `Provisioning Request Settings` | `LogoImage` |
| `Provisioning Requests` | `HubSiteJustification`, `RequirementIds` |
| `Provisioning Types` | `Learn Video URL`, `WebTemplateId` |
| `Site Templates` | `Enabled`, `VisibleTo` |
| `Hub Sites` | `Enabled`, `isPP365`, `Owner`, `SecondOwner` |
| `Teams Templates` | `Team Id` |

`Enabled` i `Site Templates` og `Hub Sites` skulle styre hvilke maler og hub-områder brukerne så. Brukerne velger dem ikke, se [Steg 4](#steg-4-valgfritt-koble-typene-til-et-hub-område). `Enabled` i `IP Labels` virker fortsatt.

### Ikke fjernet: blokkerte ord

`CustomBlockedWords` og kolonnen `BlockedWordsValue` er beholdt. `SyncGroupSettings` henter de blokkerte ordene fra Entra ID hit, sammen med klassene i `SiteClassifications`. Webdelen sjekker ikke områdenavnet mot dem i dag, men trenger dem hvis den skal gjøre det.

Disse ble heller ikke lest før 1.3.0, men er tatt i bruk i samme versjon:

- `SiteClassifications` og Logic Appen `SyncGroupSettings`: klassifisering i bestillingsskjemaet. Se [Klassifisering i bestillingsskjemaet](#merknad-klassifisering-i-bestillingsskjemaet).
- `Prefix Text` og `Suffix Text` i `Teams Templates`: navnekonvensjon per Teams-mal. Attributtkolonnene leses fortsatt ikke. Se [Navnekonvensjoner](./Naming-conventions.md).
- `DefaultLCID` og `DefaultTimeZone`: språk og tidssone på nye områder. Se [Regionale innstillinger](./Regional-settings.md).

## Merknad: Bestillings-webdelen følger denne løsningen

Selve bestillings-webdelen (grensesnittet der brukerne bestiller samarbeidsområder) inngår fra og med versjon 1.0.0 i **dette repoet**, som del av SPFx-pakken `bp-provision-web-parts.sppkg` — den distribueres automatisk av `deploy.ps1`. Prosjektportalen 365 er ikke lenger en forutsetning. Slik tas den i bruk:

1. Legg webdelen **Bestillingsportalen** inn på en SharePoint-side der brukerne skal bestille.
2. Sett eventuelt URL-egenskapen i webdelens property pane til den **absolutte URL-en** til Bestillingsportalen-området (f.eks. `https://<tenant>.sharepoint.com/sites/Bestillingsportalen`). Feltet kan stå tomt: da brukes standardinstansen fra tenant-registeret `bp_ProvisionUrls` (se [Tenant-registeret](#merknad-tenant-registeret-bp_provisionurls)), deretter `/sites/bestillingsportalen`.

Husk også at brukerne må ha tilgang til området og `Provisioning Requests`-listen (Steg 2) før de kan bestille.

### Tilgangsstyring med sikkerhetsgruppe (`requireProvisionAccess`)

Webdelen kan begrenses til medlemmer av en SharePoint-gruppe: slå på egenskapen **`requireProvisionAccess`** (av som standard) i property pane. Webdelen slår da opp en gruppe **på området der siden ligger**, med tittel lik egenskapen **`provisionAccessGroupTitle`** (standard `Bestillingsportalen`), og skjuler bestillingsflaten for brukere som ikke er medlem.

Gruppen opprettes **ikke** automatisk — verken av `deploy.ps1` eller av PnP-malen (den vet ikke hvor webdelen plasseres). Skal tilgangsstyring brukes, opprett gruppen manuelt på området (Områdeinnstillinger → Personer og grupper), gi den samme tittel som `provisionAccessGroupTitle`, og legg inn brukerne som skal kunne bestille.

> **Tenanter med Prosjektportalen 365:** Porteføljer provisjonert med PP365 ≤ 1.13 har allerede gruppen — `Bestillingsportalen` på norske installasjoner, **`Provision portal`** på engelske (sett i så fall `provisionAccessGroupTitle` til den engelske tittelen). Fra og med PP365 1.14 provisjonerer ikke PP365-malen gruppen lenger; eksisterende grupper består.

> **Oppgradering i tenanter med Prosjektportalen 365:** Til og med PP365 1.14 fulgte webdelen med PP365-pakken `pp-portfolio-web-parts`, med samme komponent-id. Appkatalogen tillater ikke to pakker som registrerer samme komponent — oppgrader derfor **først** Prosjektportalen 365 til en versjon uten webdelen, og distribuer **deretter** denne pakken, i samme vedlikeholdsvindu. Eksisterende Bestillingsportalen-sider viser «finner ikke komponenten» i mellomtiden og virker igjen så snart denne pakken er distribuert (komponent-id-en er beholdt). Oppdater til slutt Teams-appen fra denne pakken (se under).

## Merknad: Klassifisering i bestillingsskjemaet

Bestilleren kan velge en klasse for området, for eksempel Åpen, Intern eller Fortrolig. Klassen lagres i kolonnen `Classification` på bestillingen i `Provisioning Requests`. Som standard brukes den ikke til noe mer, og det trengs ingen innstillinger i Entra ID.

### Slå på feltet

1. Gå til `Provisioning Request Settings`-listen på Bestillingsportalen-området.
2. Rediger listeelementet `SiteClassifications` og sett `Value` til klassene, skilt med komma, for eksempel `Åpen,Intern,Fortrolig`. Klassene vises i den rekkefølgen de står. Mellomrom rundt kommaene fjernes, og en klasse som står to ganger, vises én gang.
3. Åpne bestillingsskjemaet i en ny fane. Innstillingene mellomlagres i nettleserøkten.

Står `SiteClassifications` tom, vises ikke feltet, og skjemaet er som før.

Feltet er obligatorisk når det vises. Vil dere gjøre det valgfritt eller skjule det, åpner dere egenskapene til webdelen, velger **Konfigurer felter** og endrer **Påkrevd felt** eller **Skjul felt** på raden `classification`. I Teams-appen setter dere `required` eller `hidden` på raden med `"fieldName": "classification"` i `fields` i `SiteAssets/TeamsAppConfig.json`. Finnes ikke raden der, legger dere den til.

Feltet krever kolonnen `Classification` i `Provisioning Requests`. Kolonnen kommer med PnP-malen når du kjører `deploy.ps1 -Upgrade` og svarer `y` på spørsmålet om å anvende malen. Mangler kolonnen, skjuler skjemaet feltet, slik at bestillinger ikke feiler, og `Test-Installation.ps1` advarer om det.

### To moduser: `ApplyClassificationToSpace`

Innstillingen `ApplyClassificationToSpace` i `Provisioning Request Settings` avgjør om klassen bare lagres, eller også settes på gruppen og området. Bare verdien `true` slår den på.

| Verdi | Hva skjer med klassen | Krav i Entra ID |
| --- | --- | --- |
| `false` (standard) | Lagres bare på bestillingen. `ProcessProvisionRequest` sender `classification: null` til Microsoft Graph, og `ConfigureSpace` setter ingen klassifisering på området. | Ingen. |
| `true` | Settes som `classification` på Microsoft 365-gruppen når den opprettes (typene `Office 365 Group`, `Project` og `Microsoft Teams Team`, også når et team klones). For områder uten gruppe setter `ConfigureSpace` den med `Set-PnPSite -Classification`. | `ClassificationList` i innstillingen `Group.Unified`, med de samme klassene. |

**Før dere setter `ApplyClassificationToSpace` til `true`:**

- Definer klassene i `ClassificationList` i Entra ID, med nøyaktig samme stavemåte som i `SiteClassifications`. Ellers avviser Microsoft Graph gruppen, og bestillingen feiler. Microsoft beskriver hvordan i [Microsoft Entra cmdlets for configuring group settings](https://learn.microsoft.com/en-us/entra/identity/users/groups-settings-cmdlets).
- Når `ClassificationList` har verdier, kopierer `SyncGroupSettings` den til `SiteClassifications` hver uke. Entra ID er da kilden, og endringer gjøres der. Er `ClassificationList` tom eller ikke satt, beholdes verdien dere har skrevet inn i `SiteClassifications`.
- Klassifisering av grupper kan ikke kombineres med sensitivitetsetiketter. Når `EnableMIPLabels` er `true` i Entra ID, erstatter etikettene klassifiseringen på gruppene.
- Send en testbestilling ([Steg 7](#steg-7-verifiser-med-en-testbestilling)) før dere slår det på i produksjon.

> **Verifisert i tenant 11.12.2026:**
>
> - Microsoft Graph avviser en klasse som ikke står i `ClassificationList`, også når listen er tom. Bestillinger av gruppe og team med en slik klasse får status `Space Creation Failed`. `StatusReason` har feilen fra Graph, «Property classification has an invalid value», og et hint om `ClassificationList`.
> - Står klassen i listen, godtar Graph den, også med Å («Åpen»).
> - Områder uten gruppe får klassen med `Set-PnPSite -Classification`, også med Å og uten liste i Entra ID.
>
> Med `false` lagres klassen bare som tekst i SharePoint, og der fungerer æ, ø og å som i andre tekstfelt. Skjemaet normaliserer klassene (Unicode NFC), slik at en «Å» skrevet på to ulike måter regnes som samme klasse.

Når klassifisering er i bruk, sjekker `Test-Installation.ps1` oppsettet. Den gir `MISSING` når `ApplyClassificationToSpace` er `true` og en klasse i `SiteClassifications` ikke står i `ClassificationList`, også når listen er tom eller mangler. Da feiler alle bestillinger av gruppe og team med den klassen. Den advarer (`WARNING`) når:

- `ApplyClassificationToSpace` er `true`, men `SiteClassifications` er tom, så ingen klasse settes
- `SiteClassifications` og `ClassificationList` har ulike klasser, siden `SyncGroupSettings` da erstatter klassene ved neste kjøring
- Entra ID har `EnableMIPLabels = true`
- kolonnen `Classification` mangler

Runbooken `CustomerSpecific` får alltid klassen fra bestillingen i parameteren `classification`, uansett modus. Kundetilpasninger kan derfor bruke klassen selv om den ikke settes på området.

### Klassen i godkjenningen

Godkjenneren ser klassen på godkjenningskortet i Teams og i godkjennings-e-posten. Bestilleren ser den i e-posten om at bestillingen er sendt til godkjenning. Sett `HideSiteClassifications` til `true` for å skjule klassen i alle tre. Innstillingen påvirker ikke skjemaet.

### Bruke klassen til å velge sensitivitetsetikett

Når dere tar i bruk sensitivitetsetiketter ([Sensitivitetsmerker](./Sensitivity-labels.md)), kan klassen på bestillingene brukes til å merke områdene som allerede er opprettet. Hver bestilling har:

- `Classification`: klassen bestilleren valgte
- `SiteURL`: adressen til området
- `GroupId`: Microsoft 365-gruppen, for områder med gruppe

Skriptet nedenfor leser bestillingene og viser hvilken etikett hvert område ville fått. Etikett-ID-ene finner dere i kolonnen `Label Id` i `IP Labels`-listen etter at `SyncLabels` har kjørt. Fjern `#` foran `Set-PnPTenantSite` når listen ser riktig ut. Det er samme kall som `ConfigureSpace` bruker, og for områder med gruppe følger etiketten med til gruppen. Bestillinger fra før denne versjonen har ingen klasse og hoppes over.

```powershell
# Klasse -> etikett-ID (Label Id i IP Labels-listen)
$labelByClass = @{
    'Åpen'      = '<etikett-id>'
    'Intern'    = '<etikett-id>'
    'Fortrolig' = '<etikett-id>'
}

$bp = Connect-PnPOnline -Url "https://<tenant>.sharepoint.com/sites/bestillingsportalen" -ClientId <your-pnp-app-id> -Interactive -ReturnConnection
$admin = Connect-PnPOnline -Url "https://<tenant>-admin.sharepoint.com" -ClientId <your-pnp-app-id> -Interactive -ReturnConnection

$requests = Get-PnPListItem -List "Provisioning Requests" -PageSize 500 -Connection $bp |
    Where-Object { $_.FieldValues['Status'] -eq 'Space Created' -and $_.FieldValues['Classification'] }

foreach ($request in $requests) {
    $class = $request.FieldValues['Classification']
    $siteUrl = $request.FieldValues['SiteURL'].Url
    $labelId = $labelByClass[$class]
    if (-not $labelId -or -not $siteUrl) {
        Write-Warning "Bestilling $($request.Id): ingen etikett for '$class' eller ingen områdeadresse"
        continue
    }
    Write-Host "$siteUrl (gruppe $($request.FieldValues['GroupId'])): $class -> $labelId"
    # Set-PnPTenantSite -Identity $siteUrl -SensitivityLabel $labelId -Connection $admin
}
```

Skriptet krever PowerShell 7.4 og PnP.PowerShell, slik som `deploy.ps1`. Lagre det som UTF-8, så æ, ø og å i klassenavnene leses riktig. Kontoen må være SharePoint-administrator. For områder med gruppe kan dere kontrollere etiketten etterpå ved å lese `assignedLabels` på gruppen (`GroupId`), slik `ConfigureSpace` gjør.

## Merknad: Fjerning av gjester

Eiere kan fjerne gjester fra en gruppe eller fra hele området med webdelen **Gjesteinvitasjon** (`InviteGuests`). Dere kan også la eiere slette gjestekontoer. Begge deler er slått av som standard og styres i `Provisioning Request Settings`:

| Innstilling | Standard | Virkning når verdien er `true` |
|--|--|--|
| `EnableGuestRemoval` | `false` | Eiere ser «Gjester med tilgang» i webdelen og kan fjerne gjester fra en gruppe eller fra hele området. |
| `EnableGuestAccountDeletion` | `false` | Eiere kan også fjerne en gjest fra hele virksomheten og slette kontoen. Virker bare når `EnableGuestRemoval` også er `true`. |

[Brukerveiledningen](./App-brukerveiledning.md#fjerne-gjester-fra-et-område) viser hvordan eierne bruker listen. [Teknisk referanse](./App-teknisk-referanse.md#fjerning-av-gjester) forklarer hva som fjernes og hva som kontrolleres.

### Før dere slår på fjerning

Prøv fjerning i en testtenant først. **Det er ikke bekreftet at personlige delingslenker slutter å virke når gjesten fjernes. Det gjelder særlig lenker gjesten ikke har åpnet.** «Alle med lenken»-lenker kan ikke stoppes for én gjest i det hele tatt.

Bruk [`Source/Diagnostics/Test-GuestRemoval.ps1`](./Source/Diagnostics/Test-GuestRemoval.ps1) i en testtenant der Bestillingsportalen er installert:

1. Les hjelpeteksten øverst i skriptet, og lag testområdet, testgjesten og de to delte filene den beskriver.
2. Logg inn med `Connect-AzAccount` mot testtenanten.
3. Kjør skriptet fra `Source/Diagnostics`. Uten `Remove` leser det bare:

   ```powershell
   .\Invoke-DiagnosticRunbook.ps1 -ScriptPath .\Test-GuestRemoval.ps1 -Parameters @{
       SiteUrl = 'https://contoso.sharepoint.com/sites/guesttest'
       GuestUpn = 'kari_fabrikam.com#EXT#@contoso.onmicrosoft.com' }
   ```

4. Kjør det igjen med `Remove = $true` i `-Parameters`.
5. La gjesten prøve begge lenkene i et privat nettleservindu.

Virker en lenke fortsatt, må eierne slette slike lenker selv på filen eller mappen. Ta stilling til om det er godt nok før dere slår på funksjonen. Les også de andre [begrensningene](./Data-access-security.md#kjente-begrensninger-ved-fjerning-av-gjester).

### Slå på fjerning

1. Sjekk at listen `Guest Removals` finnes på bestillingsområdet. Mangler den, følg [Oppgraderingsveiledningen](./Upgrade.md#fjerning-av-gjester-ny-liste-og-logic-app).
2. Kjør `Test-Installation.ps1`, og sjekk linjen «SharePoint: Guest Removals permissions». Se [Tillatelsene på Guest Removals](#tillatelsene-på-guest-removals).
3. Åpne `Provisioning Request Settings`, og sett `Value` på `EnableGuestRemoval` til `true`.
4. Åpne en side med Gjesteinvitasjon som eier av området, og fjern en testgjest.

Fjerning gjelder da alle områder med webdelen. Vil dere skjule den på ett område, slå av «Vis gjester med tilgang» i webdelens egenskaper. Det skjuler bare listen på siden. Det er `EnableGuestRemoval` som avgjør om en fjerning blir utført.

### Sletting av kontoer

**Avklar sletting av kontoer med dem som drifter Entra ID før dere slår det på.** Eiere av områder får da slettet kontoer i tenanten. Bare en administrator kan gjenopprette dem, og fristen er 30 dager.

Kontoen slettes bare når eieren eier alle kjente områder gjesten har tilgang til, og Bestillingsportalen opprettet kontoen. Kontoer som fantes før Bestillingsportalen inviterte gjesten, slettes aldri. Alle vilkårene står i [Når kontoen kan slettes](./App-teknisk-referanse.md#når-kontoen-kan-slettes).

Stemmer ikke vilkårene, fjernes gjesten bare fra området eieren står på. Eieren får beskjed om å kontakte administrator. Avtal derfor hvem som tar imot slike henvendelser.

> **Har dere en dynamisk gruppe med alle gjester?** Da blir ingen kontoer slettet. Bare den felles gjestegruppen (`guestEntraGroup`) og Microsoft 365-grupper der eieren eier gruppen eller området, er unntatt. Alle andre grupper stopper slettingen.

Slik slår du det på: sett `Value` på både `EnableGuestRemoval` og `EnableGuestAccountDeletion` til `true`.

### Tillatelsene på Guest Removals

`Guest Removals` er loggen over hvem som fjernet hvem. Med Bidra kunne brukerne endret og slettet sine egne elementer. Derfor lager `deploy.ps1` tillatelsesnivået **Legg til uten å endre**, som er Lese pluss Legg til elementer, og bruker det på listen:

- **Første gang** får listen egne tillatelser med en kopi av områdets. Bidra og Rediger byttes ut med det nye nivået. De som kan legge til elementer i `Guest Requests`, får også nivået, blant dem bestillergruppen.
- **Senere** tar skriptet bare bort rettigheter til å endre loggen. Det gir ikke brukerne ny tilgang. Unntaket er når ingen har nivået på listen, for eksempel fordi den første kjøringen feilet. Da får brukerne det nå.
- **Eierne og medlemmene av området og tjenestekontoen** beholder sin tilgang og kan endre loggen. Er ikke tjenestekontoen administrator for områdesamlingen, får den Rediger på listen. Uten det kan ikke Logic Appen skrive resultatet.

Resultatet står i oppsummeringen på linjen `Guest Removals: users add items but do not change them`. Står den som `WARNING`, viser teksten hva du må sjekke:

| Teksten i oppsummeringen | Hva du gjør |
|--|--|
| `can change the log - only the portal's administrators should` | Noen har `Design`, `Full Control` eller et eget nivå som gir rett til å administrere listen. Er de ikke administratorer av Bestillingsportalen, gi dem **Legg til uten å endre** i stedet. |
| `can invite guests but not remove them` | Skal de kunne fjerne gjester, gi dem **Legg til uten å endre** på listen. Ellers kan du se bort fra advarselen. Den kommer igjen ved hver kjøring. |
| `the service account may lack write access` | Gjør tjenestekontoen til administrator for områdesamlingen. Uten skrivetilgang får ingen fjerning et resultat. |
| `can still change items` eller `cannot remove guests` | Skriptet fikk ikke endret tilgangen. Sett den for hånd. |
| `Set it by hand` | Skriptet stoppet før det var ferdig. Kjør `./deploy.ps1 -Upgrade` på nytt, eller sett tillatelsene for hånd. |

Slik setter du tillatelsene for hånd:

1. Åpne `Guest Removals`, og gå til **Listeinnstillinger** > **Tillatelser for denne listen**.
2. Klikk **Stopp arv av tillatelser** hvis listen arver fra området.
3. Gi sluttbrukerne **Legg til uten å endre**, og fjern Bidra og Rediger fra dem. Mangler nivået, lag det på området: kopier nivået Lese, og legg til **Legg til elementer**.

`Test-Installation.ps1` kontrollerer det samme på linjen «SharePoint: Guest Removals permissions».

### Når en fjerning ikke får svar

Et element som står som `Pending`, venter på Logic Appen `ProcessGuestRemoval`. Webdelen viser fjerningen som mislykket etter en time. Sjekk da kjørehistorikken til Logic Appen, jobben for runbooken `RemoveGuestFromSite` i Automation-kontoen, og at API-tilkoblingene er `Connected`. Eieren kan prøve igjen fra webdelen.

En ufullført fjerning er synlig for eieren i 30 dager etter at gjesten er borte fra området. I `Guest Removals` blir den stående.

## Merknad: Webdelen Samarbeidsparter

Webdelen **Samarbeidsparter** (`ExternalParties`) følger med i samme pakke som de andre webdelene. Den virker på alle områder der eierne skal styre tilgangen for eksterne parter. Den forutsetter ingen bestemte grupper, biblioteker eller sider. Slik tas den i bruk:

1. Legg webdelen på en side på området, f.eks. `SitePages/Samarbeidsparter.aspx`.
2. Kontroller innstillingene i property pane. Standardverdiene er nøytrale:
   - gruppene heter `<områdetittel> – <navn>`
   - ingen fast rolle og ingen beskyttede biblioteker
   - lenker til partenes biblioteker legges under overskriften «Samarbeidsparter» i venstremenyen, som opprettes hvis den mangler
   - ingen lenke til gjesteinvitasjon
   - typene Konsulent, Leverandør og Intern, uten standardmapper

   En mal for en bestemt tilgangsmodell setter sine egne verdier i webdelens egenskaper. Den kan for eksempel sette en fast rolle (`externalProjectManager`), beskyttede biblioteker (`protectedLibraries`) og typer med mapper (`partTypes`). Gruppen for den faste rollen og de beskyttede bibliotekene må malen opprette selv. Webdelen viser den faste rollen bare når gruppen finnes. Prosjektportalen-tillegget «Dokumentsamhandling med eksterne» er et eksempel på en slik mal.
3. Skal eierne invitere gjester fra Samarbeidsparter, legg webdelen **Inviter gjester** på en egen side, og sett `guestInvitationUrl` til den siden. Lenken vises bare når siden finnes. Lås Inviter gjester til partene:
   - Sett `allowedSpGroups` til gruppeprefikset med tankestrek, f.eks. `Kaiprosjekt – `. Da kan bare partene og den faste rollen velges. Filteret gir treff når gruppenavnet inneholder teksten. Bare områdets tittel ville derfor også gitt treff på standardgruppene «Kaiprosjekt Owners», «… Members» og «… Visitors».
   - Sett M365-rollen til «Ingen» og lås den (`defaultM365GroupRole: None`, `lockM365GroupRole`), slik at eksterne aldri legges i Microsoft 365-gruppen.
   - Skjul «Opprett ny gruppe» (`showSpActionCreateNew: false`). Parter opprettes i Samarbeidsparter.
   - Sett «Faste roller» (`fixedRoleGroups`) til den faste rollen, f.eks. `Ekstern prosjektleder`, så den står øverst i gruppevalget. Partene vises under «Samarbeidsparter» med kort navn og type.

   I Prosjektportalen-tillegget «Dokumentsamhandling med eksterne» er siden satt opp slik fra før, med `{sitename} – ` som prefiks.

Webdelen er bare for eierne av området og bruker deres egne rettigheter. Den trenger ingen ekstra tillatelser, Logic Apps eller innstillinger i Bestillingsportalen-området. Første gang noe endres, oppretter den den skjulte listen `Lists/ActivityLog`, som bare eierne har tilgang til. Se [Teknisk referanse](./App-teknisk-referanse.md#11-externalparties-arkitektur-samarbeidsparter).

## Merknad: Tenant-registeret `bp_ProvisionUrls`

Webdelene og Teams-appen finner Bestillingsportalen-området via en tenant-omfattende **storage entity** med nøkkel `bp_ProvisionUrls`, som `deploy.ps1` vedlikeholder automatisk ved hver installasjon og oppgradering (Teams-appen har ingen property pane, så uten registeret ville URL-en vært låst til standarden `/sites/bestillingsportalen`). Verdien er enten en ren URL eller et JSON-array av `{title, url}`-objekter der **første element er tenantens standardinstans**:

```json
[
  { "title": "Bestillingsportalen", "url": "/sites/bestillingsportalen" },
  { "title": "Bestillingsportalen Stab", "url": "/sites/bp-stab" }
]
```

Registeret kan også administreres manuelt mot **tenant app-katalogen** (krever SharePoint-administrator). Lesing virker alltid, men `Set-PnPStorageEntity` gir `E_ACCESSDENIED` så lenge app-katalogen er et NoScript-område (`DenyAddAndCustomizePages = Enabled`, som er standard). Slå av NoScript mot admin-URL-en før skrivingen og på igjen etterpå. Endringen kan bruke opptil et minutt på å slå inn:

```powershell
Get-PnPStorageEntity -Key bp_ProvisionUrls

# Mot https://<tenant>-admin.sharepoint.com
Set-PnPTenantSite -Url <app-katalogens URL> -NoScriptSite:$false
# Mot app-katalogen
Set-PnPStorageEntity -Key bp_ProvisionUrls -Value '[{"title":"Bestillingsportalen","url":"/sites/bestillingsportalen"}]'
# Mot https://<tenant>-admin.sharepoint.com igjen
Set-PnPTenantSite -Url <app-katalogens URL> -NoScriptSite:$true
```

URL-oppløsningen er: på SharePoint-sider vinner property pane-verdien, med registerets standardinstans som fallback når feltet står tomt; i Teams vinner registeret. Verdien mellomlagres i `sessionStorage`, så endringer i registeret slår inn i en ny fane/økt. Gjeste-webdelen (`InviteGuests`) bruker samme register som fallback for `guestRequestSiteUrl`.

### Flere instanser i samme tenant

En tenant kan kjøre flere Bestillingsportalen-installasjoner (f.eks. per forretningsenhet) — hver installasjon registrerer seg i `bp_ProvisionUrls` med navnet fra parameteren `provisionInstanceTitle` (standard: `requestsSiteName`). På SharePoint-sider velges instans per webdel via URL-egenskapen. I Teams-appen filtreres registeret på **brukerens tilgang** (lesetilgang til instansens område):

- Tilgang til **ingen** instanser → feilmelding om manglende tilgang / at området ikke finnes
- Tilgang til **én** instans → appen åpner den direkte, ingen velger vises
- Tilgang til **flere** instanser → brukeren får en instansvelger; valget huskes per bruker (localStorage), og en `Bytt bestillingsportal`-meny øverst i appen lar brukeren bytte senere

## Merknad: Aktivere Teams-appen for Bestillingsportalen

Bestillingsportalen finnes også som Teams-app, slik at brukerne kan bestille samarbeidsområder direkte fra Teams. Teams-app-manifestet ligger i dette repoet (`ProvisionWebParts/teams/`), og `deploy.ps1` pakker og publiserer det til Teams-appkatalogen som del av SPFx-distribusjonen.

1. **Publiser appen til Teams.** `deploy.ps1` forsøker å publisere automatisk via Graph; mangler PnP-appen tillatelsen `AppCatalog.ReadWrite.All` (det vanlige), lastes zip-pakken opp manuelt i Teams admin center i stedet — se [Teams-appen](./Deployment-guide.md#teams-appen) i installasjonsveiledningen. Ikke bruk `Sync to Teams`-knappen i SharePoint-appkatalogen — den er upålitelig.

2. **Kontroller appen i Teams admin center.** Som Teams-administrator: gå til [Teams admin center](https://admin.teams.microsoft.com/policies/manage-apps) → `Teams apps` → `Manage apps` og søk etter **Bestillingsportalen**. Kontroller at `App status` står som `Unblocked` og at `Available to` dekker brukerne som skal ha appen (f.eks. `Everyone`). Hvordan du styrer tilgjengeligheten og eventuelt pinner appen automatisk for brukerne er beskrevet i underseksjonene nedenfor.

   ![Bestillingsportalen i Teams admin center](/Images/teamsapp-step2.png)

3. **Finn appen i Teams-klienten.** Gå til `Apper` → **`Bygget for organisasjonen din`** og finn **Bestillingsportalen**. Det kan ta litt tid (opptil noen timer) fra synkroniseringen til appen dukker opp her.

   ![Bestillingsportalen under Bygget for organisasjonen din i Teams](/Images/teamsapp-step3.png)

4. **Legg til appen.** Klikk på appen og velg **`Legg til`**.

   ![Legg til Bestillingsportalen i Teams](/Images/teamsapp-step4.png)

Bestillingsportalen åpnes nå som en egen app i Teams, med samme grensesnitt som webdelen — brukerne kan bestille områder direkte herfra:

![Bestillingsportalen åpnet som app i Teams](/Images/teamsapp-startpage.png)

Teams-appen bruker samme oppsett som webdelen: bestillinger sendt fra Teams skrives til de samme listene og behandles av den samme godkjenningen (Steg 1–2 gjelder altså uendret). Husk at brukerne må ha tilgang til området og `Provisioning Requests`-listen (Steg 2) også når de bestiller fra Teams.

### Tilgjengeliggjøre appen for flere brukere

Hvem som ser og kan legge til appen styres per app via **app centric management** ([Microsoft Learn: App centric management](https://learn.microsoft.com/en-us/microsoftteams/app-centric-management)) — dette har erstattet de gamle app permission policies i de fleste tenanter (alle tenanter migreres automatisk fra april 2025):

1. Gå til [Teams admin center](https://admin.teams.microsoft.com/policies/manage-apps) → `Teams apps` → `Manage apps` og åpne **Bestillingsportalen**.
2. Velg fanen **`Users and groups`** → **`Availability`** → **`Edit availability`**.
3. Velg under `Available to`:
   - **`Everyone`** — alle brukere i organisasjonen (anbefalt hvis alle skal kunne bestille).
   - **`Specific users or groups`** — kun valgte brukere/grupper (sikkerhetsgrupper, Microsoft 365-grupper, dynamiske grupper og distribusjonslister støttes; maks 99 om gangen).
   - **`No one`** — appen skjules for alle (tilsvarer gammel «blocked»).
4. Klikk `Apply`.

> Endringer i tilgjengelighet kan ta **opptil 24 timer** å slå gjennom for alle brukere. Bruker tenanten fortsatt gamle [app permission policies](https://learn.microsoft.com/en-us/microsoftteams/teams-app-permission-policies) (synlig under `Teams apps` → `Permission policies`), styres tilgangen der i stedet, med samme prinsipp: appen må være `Allowed` i policyen som er tildelt brukerne.

Merk at app-tilgjengelighet kun styrer hvem som ser appen i Teams — tilgang til selve bestillingsdataene styres fortsatt av SharePoint-tilgangene i Steg 2.

### Pinne appen automatisk for brukerne (valgfritt)

Vil du at Bestillingsportalen skal ligge ferdig i app-linjen i Teams (venstre side på desktop, nederst på mobil) uten at brukerne selv må legge den til, bruk en **app setup policy** ([Microsoft Learn: App setup policies](https://learn.microsoft.com/en-us/microsoftteams/teams-app-setup-policies)):

1. Gå til [Teams admin center](https://admin.teams.microsoft.com/policies/app-setup) → `Teams apps` → `Setup policies`.
2. Skal appen pinnes for **alle**: rediger **`Global (Org-wide default)`**. Skal den pinnes for **utvalgte brukere**: klikk `Add` og opprett en egen policy (en tilpasset policy overstyrer den globale for brukerne den tildeles).
3. Under **`Pinned apps`**, klikk **`Add apps`**, søk etter **Bestillingsportalen** og velg `Add`.
4. Dra appen til ønsket plassering i rekkefølgen under `App bar`, og klikk `Save`.
5. Opprettet du en egen policy: tildel den til brukere eller grupper — se [Assign policies to users and groups](https://learn.microsoft.com/en-us/microsoftteams/assign-policies-users-and-groups).

Nyttig å vite:

- **`User pinning`**-innstillingen i policyen avgjør om brukerne selv kan pinne/flytte apper. Er den på, vises brukernes egne pins under admin-pinnede apper; er den av, mister brukerne sine egne pins og ser kun de admin-pinnede.
- Pinning respekterer tilgjengeligheten over: appen pinnes bare for brukere den faktisk er tilgjengelig for.
- Policyendringer kan ta **noen timer** å slå gjennom i klientene.
