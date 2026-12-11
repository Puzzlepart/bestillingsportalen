# Konfigurasjonsveiledning

Denne veiledningen tar over der [Installasjonsveiledningen](./Deployment-guide.md) slutter: `deploy.ps1` har kjørt, API-tilkoblingene er autorisert med tjenestekontoen, og app-rollene er tildelt. Stegene her krever ingen Azure-tilganger — de gjøres i SharePoint og Teams, og kan utføres av den som skal konfigurere og forvalte løsningen.

Innstillingene for Bestillingsportalen finnes i `Provisioning Request Settings`-listen på Bestillingsportalen-området, som nøkkel/verdi-par (Title/Value). Standardverdiene seedes av PnP-malen ved installasjon (`<pnp:DataRows>` i `Source/Templates/Objects/Lists/Provisioning Request Settings.xml`) — eksisterende elementer røres aldri ved re-apply, og manglende standardelementer legges til.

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

### Kontroller godkjenneren

Kjør `Test-Installation.ps1` før den første bestillingen (se [Steg 7](#steg-7-verifiser-med-en-testbestilling)). Punktet `SharePoint: approver` viser hvem godkjenningen går til:

- `MISSING`: Godkjenningen har ingen mottaker. `EnableAutoApproval` er av, Teams-kortet er ikke satt opp, `ApproverEmail` er tom, og ingen forretningsenhet har godkjennere. Hver bestilling får da status `Not Submitted`.
- `WARNING`: `PostToTeams` er `true`, men `TeamsTeamID` eller `TeamsChannelID` er tom, så godkjenningen går som e-post. `WARNING` vises også når `ApproverEmail` er tom og bare noen forretningsenheter har godkjennere.

Se [Når godkjenningen ikke kan sendes](./Approval-flow.md#når-godkjenningen-ikke-kan-sendes).

## Steg 2: Dele SharePoint-området

Før Bestillingsportalen kan rulles ut, må SharePoint-området deles med alle brukerne som skal sende inn bestillinger.

> Administratorer som skal se kjørehistorikken til godkjenningen, trenger ikke lenger tilgang til en flyt i Power Automate. De trenger rollen **Reader** (se) eller **Logic App Operator** (se og kjøre på nytt) på ressursgruppen, og finner kjøringene under `ProcessApprovalRequest` i Azure-portalen.

Stegene nedenfor deler SharePoint-området med sluttbrukere, slik at de får tilgang til å opprette/redigere bestillinger uten å endre backend-innstillinger i Bestillingsportalen.

1. Gå til SharePoint-området opprettet under installasjonen.
2. Klikk `Settings` _(tannhjulet)_ oppe til høyre.
3. Klikk `Site permissions`.
4. Klikk `Advanced Permissions settings`.
5. Klikk `Grant Permission` i toppmenyen og søk etter brukernavnet eller e-postadressen du vil dele området med, ELLER velg en gruppe med brukerne.
6. Klikk `Show Options` og velg `Visitors`-gruppen under `Permission level` (dette gir brukerne lesetilgang til området i første omgang).
7. Gå til `Provisioning Requests`-listen og [følg disse stegene](https://support.office.com/en-gb/article/customize-permissions-for-a-sharepoint-list-or-library-02d770f3-59eb-4910-a608-5f84cc297782) for å bryte arv av tilganger. Gi `Visitors`-gruppen `Edit`-rettigheter (dette sikrer at brukerne kan opprette bestillinger).

## Steg 3: Kjøre/konfigurere støttende Logic Apps

Det finnes noen støttende Logic Apps som bør kjøres manuelt etter første installasjon.

Disse er konfigurert med tilbakevendende triggere og kjører ukentlig som standard. Du kan endre kjørefrekvensen til en plan som passer organisasjonen din.

Detaljer om disse:

- **GetHubSites** – Henter alle Hub Sites i tenanten og oppretter dem som listeelementer i `Hub Sites`-listen.
- **GetSiteTemplates** – Henter alle SharePoint Site Templates installert i tenanten og oppretter dem som listeelementer i `Site Templates`-listen.
- **GetTeamsTemplates** – Henter Teams-maler konfigurert i Teams Admin Center og oppretter referanser til disse som listeelementer i `Teams Templates`-listen.
- **SyncGroupSettings** – Henter gruppe-innstillinger (blokkerte ord og klassifiseringer) fra Entra ID og oppdaterer listeelementer i `Provisioning Request Settings`-listen. `SiteClassifications` overskrives bare når Entra ID har en `ClassificationList` med verdier. Se [Klassifisering i bestillingsskjemaet](#merknad-klassifisering-i-bestillingsskjemaet).
- **SyncLabels** – Henter alle sensitivitetsmerker fra Purview i tenanten og legger dem til i `IP Labels`-listen.

> **MERK:** `ProcessGuestRequest` Logic App trigges automatisk når et nytt element legges til i `Guest Requests`-listen (1-min polling) og skal **ikke** kjøres manuelt. Det samme gjelder `ProcessApprovalRequest`, som trigges når en bestilling får status `Submitted`. Begge deployes som del av `deploy.ps1`.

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

## Steg 4 (valgfritt): Aktivere Site Templates og Hub Sites

Før Hub Sites og Site Templates er synlige for sluttbrukere i Bestillingsportalen webdel eller Teams app, må de aktiveres.

Det finnes en Yes/No-kolonne kalt `Enabled` i `Hub Sites`- og `Site Templates`-listene. Hvis du vil gjøre en mal synlig for sluttbrukere, rediger listeelementet og sett kolonneverdien til `true`.

Årsaken til denne kolonnen er å gi administratorer fleksibilitet til å vise/skjule Site Templates og Hub Sites.

![Enabled column in Site Templates list](/Images/SiteTemplatesListEnabled.png)

> **Bruker en provisioning-type `Join Hub`?** Sett også `Default Hub` på typen i `Provisioning Types`-listen — se merknaden om dette i [Provisioning Types](./Provisioning-types.md). Uten den kan bestillinger komme inn uten hub-ID, og området blir stående uten hub-tilknytning.

## Steg 5: Sette opp administratorgruppe

Bestillingsportalen webdel eller Teams app bruker en innstilling i `Provisioning Request Settings`-listen for å avgjøre om «innstillinger»-skjermen skal vises for en bruker i webdel/Teams app. Innstillingene for løsningen kan konfigureres via denne skjermen som et alternativ til å bruke innstillingslisten i SharePoint-området. *Denne skjermen er eksperimentell og anses som under arbeid.* Innstillingene skal kun være synlige for administratorer av Bestillingsportalen. Før du følger stegene, opprett en av følgende (eller bruk en eksisterende) som inneholder administratorene for Bestillingsportalen:

- Microsoft 365-gruppe (kan være samme som Bestillingsportalen SPO-området bruker) ELLER
- Microsoft Teams-team ELLER
- Entra ID Security Group

Hent ID-en til ressursen du opprettet eller en eksisterende du gjenbruker, og følg stegene nedenfor:

1. Gå til SharePoint-området opprettet som del av installasjonen.
2. Finn `Provisioning Request Settings`-listen og åpne den.
3. Rediger listeelementet `AdminGroupId` og sett `Value`-feltet til ID-en fra over.
4. Lagre listeelementet.

Administratorgruppen er nå satt opp og konfigurert.

## Steg 6 (valgfritt): Slå av godkjenningen

Skal bestillinger gå rett til provisjonering uten godkjenning, slår du av godkjenningen i `Provisioning Request Settings`-listen.

Rediger listeelementet `EnableAutoApproval` og sett `Value`-kolonnen til `true`.

Når brukere sender inn bestillinger via webdelen eller Teams-appen, settes statusen til `Approved`, og provisjoneringen starter umiddelbart. Kommer en bestilling inn som `Submitted` på en annen måte, godkjenner `ProcessApprovalRequest` den automatisk. Se [Slå av godkjenningen](./Approval-flow.md#slå-av-godkjenningen).

## Språk og tidssone på nye områder (valgfritt)

Nye områder får språket i `DefaultLCID` og tidssonen i `DefaultTimeZone` fra `Provisioning Request Settings`. Etter installasjon er verdiene 1044 (norsk bokmål) og 4 ((UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna).

Bestem språket før løsningen tas i bruk, fordi språket på et område ikke kan endres etterpå. Hvis tenantens rot-område har et annet språk, les merknaden om rot-områdets språk i [Installasjonsveiledningen](./Deployment-guide.md) først.

Hvordan du endrer verdiene, og hvordan brukerne kan velge selv, står i [Regionale innstillinger](./Regional-settings.md).

## Steg 7: Verifiser med en testbestilling

**Kjør sjekklisten først.** `Source/Scripts/Test-Installation.ps1` bruker samme parameterfil og innlogginger som `deploy.ps1`, og sjekker alt som kan sjekkes automatisk: bestillingsområdet med listene, versjonsstempelet og registreringen i `bp_ProvisionUrls`, at godkjenningen har en mottaker, tjenestekontoens tilgang til området, SPFx-pakkene og Teams-appen, app-rollene til begge managed identities, runbookene, API-tilkoblingene og Logic Apps med siste kjøring. Skriptet endrer ingenting.

```powershell
./Test-Installation.ps1 -ParametersPath .\parameters-<tenant>.json
```

Hvert punkt får `OK`, `MISSING`, `WARNING`, `UNKNOWN` eller `SKIPPED`, og en `Fix`-linje som sier hva som må gjøres. Rett opp alle `MISSING` og kjør skriptet på nytt — exit-koden er 0 når ingenting mangler. `UNKNOWN` betyr at et oppslag ikke fikk svar, som regel fordi kontoen mangler lesetilgang (SharePoint-administrator og Reader på ressursgruppen er nok). Godkjennings-Logic Appen `ProcessApprovalRequest` sjekkes sammen med de andre Logic Appene. Selve testbestillingen kan ikke sjekkes av skriptet, og står som `SKIPPED` med hva som må sjekkes for hånd. Etter `deploy.ps1 -SharePointOnly` kjøres skriptet med `-SharePointOnly`. Er installasjonen kjørt med `deploy.ps1 -SkipTeamsApp`, kjøres skriptet med `-SkipTeamsApp`. Da står Teams-appen som `SKIPPED`.

Med `-TriggerLogicApps` kjører skriptet i tillegg Logic Apps med tidsstyrt trigger og venter på resultatet, som beskrevet i [Steg 3](#steg-3-kjørekonfigurere-støttende-logic-apps). Det er den raskeste måten å se at app-rollene og API-tilkoblingene faktisk virker, før testbestillingen. Kjøringene fyller listene og synkroniserer innstillingene slik de ellers gjør ukentlig, og det er det eneste skriptet da endrer. En kjøring som feiler, blir `MISSING`. Er app-rollene tildelt det siste døgnet, kan en 401/403 være token-cachen, og da sier `Fix`-linjen når det er verdt å prøve igjen.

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

- Definer klassene i `ClassificationList` i Entra ID, med nøyaktig samme stavemåte som i `SiteClassifications`. Microsoft beskriver hvordan i [Microsoft Entra cmdlets for configuring group settings](https://learn.microsoft.com/en-us/entra/identity/users/groups-settings-cmdlets).
- Når `ClassificationList` har verdier, kopierer `SyncGroupSettings` den til `SiteClassifications` hver uke. Entra ID er da kilden, og endringer gjøres der. Er `ClassificationList` tom eller ikke satt, beholdes verdien dere har skrevet inn i `SiteClassifications`.
- Klassifisering av grupper kan ikke kombineres med sensitivitetsetiketter. Når `EnableMIPLabels` er `true` i Entra ID, erstatter etikettene klassifiseringen på gruppene.
- Send en testbestilling ([Steg 7](#steg-7-verifiser-med-en-testbestilling)) før dere slår det på i produksjon.

> **Ikke verifisert:** Det er ikke testet mot en tenant om Microsoft Graph avviser en klasse som ikke står i `ClassificationList`, eller hvordan Graph og `Set-PnPSite -Classification` håndterer æ, ø og å. Med `false` lagres klassen bare som tekst i SharePoint, og der fungerer æ, ø og å som i andre tekstfelt. Skjemaet normaliserer klassene (Unicode NFC), slik at en «Å» skrevet på to ulike måter regnes som samme klasse.

Når klassifisering er i bruk, sjekker `Test-Installation.ps1` oppsettet og advarer når:

- `ApplyClassificationToSpace` er `true` og Entra ID mangler `ClassificationList`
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
