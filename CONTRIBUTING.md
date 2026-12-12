# Retningslinjer for bidrag

Vi setter pris på at du vil bidra til Bestillingsportalen. Før du sender din første PR, vennligst les denne guiden. Vi vil ikke at du skal bruke tid på noe andre allerede jobber med, noe vi har bestemt oss for ikke å gjøre, eller noe som ikke passer prosjektet.

Sharing is caring!

Alle som deltar forventes å følge [retningslinjene for oppførsel](./CODE_OF_CONDUCT.md).

## Du har en idé til ny funksjonalitet

Flott! Gode idéer er uvurderlige for ethvert produkt. Før du setter i gang, sjekk om en lignende idé allerede ligger i [issues-listen](https://github.com/Puzzlepart/bestillingsportalen/issues). Hvis ikke, opprett et nytt issue som beskriver idéen din. Når vi er enige om funksjonalitet og arkitektur, er idéen klar til å bygges. Ikke nøl med å nevne i issuet hvis du ønsker å bygge funksjonaliteten selv.

## Du har et forslag til forbedring av eksisterende funksjonalitet

Ingenting er perfekt. Hvis du har en idé til hvordan eksisterende funksjonalitet i Bestillingsportalen kan forbedres, gi oss beskjed ved å opprette et issue i [issues-listen](https://github.com/Puzzlepart/bestillingsportalen/issues). Noen ting er gjort slik av en grunn, andre ikke. La oss diskutere forslaget ditt og se hvordan Bestillingsportalen kan bli bedre for alle.

## Du har funnet en bug

Bugs skjer. Når du finner en bug, sjekk [issues-listen](https://github.com/Puzzlepart/bestillingsportalen/issues) for å se om en lignende bug allerede er rapportert. Hvis ikke, gi oss beskjed om hva som ikke fungerer og hvordan vi kan reprodusere det. Hvis vi ikke kan reprodusere feilen, vil vi be deg om klargjøring, noe som kun forlenger tiden det tar å fikse den.

## Retting av skrivefeil

Skrivefeil er pinlige! De fleste PR-er som retter skrivefeil aksepteres umiddelbart. For å gjøre det enklere å gå gjennom PR-en, snevre inn fokuset i stedet for å sende én stor PR med mange rettelser.

## Grener

- **`dev`** er standardgrenen. Alt arbeid går hit: lag en egen gren fra `dev`, og send PR-en mot `dev`.
- **`main`** har bare det som er utgitt. Den endres bare av release-PR-er fra `dev` og av hotfikser. Hver release er en tag på `main`.

```sh
git fetch origin
git switch -c my-contribution origin/dev
```

`dev` kan inneholde endringer som ikke er testet i en tenant ennå. Skal du installere fra en klone, bruk `main` eller en versjonstag.

## Bygge og kjøre webdelene lokalt

SPFx-løsningen (`ProjectProvision`-webdelen/Teams-appen og `InviteGuests`-webdelen) ligger i
`Source/SharePointFramework/ProvisionWebParts/` og bygges med SPFx 1.23 og Heft. `deploy.ps1` kjører
`npm install` og `npm run build` for deg i en klone uten bygd pakke (og med `-BuildSPFx`), men for
utvikling bygger du selv:

```sh
cd Source/SharePointFramework/ProvisionWebParts
nvm use            # Node 22.14 - versjonen står i .nvmrc
npm install
npm start          # heft start: lokal serve mot hosted workbench
```

`npm start` serverer bundlene fra `https://localhost:4321`. Åpne den hostede workbenchen i din egen
tenant, `https://<tenant>.sharepoint.com/_layouts/workbench.aspx`, og legg til webdelen der (bytt ut
`contoso` i `config/serve.json` om du vil at kommandoen skal åpne riktig tenant automatisk).

| Kommando | Gjør |
| --- | --- |
| `npm test` | Kjører Jest-testene (`*.test.ts`) |
| `npm run lint` / `npm run lint:check` | ESLint med og uten autofiks |
| `npm run format` | Prettier + ESLint på hele kildekoden |
| `npm run build` | Tester, bygger for produksjon og pakker `sharepoint/solution/bp-provision-web-parts.sppkg` |

Pakken publiseres til tenantens app-katalog av `deploy.ps1`; skal du kun laste opp en lokalt bygget
pakke, bruk `Add-PnPApp -Path <sppkg> -Overwrite -Publish -Scope Tenant`, eller kjør `deploy.ps1 -SkipSPFxDeploy`
for å oppdatere alt annet uten å bygge.

## PR-er sjekkes automatisk

Hver PR sjekkes av workflowen [`pr-checks.yml`](.github/workflows/pr-checks.yml), uansett hvilken
gren den skal inn i. Sjekkene fanger bygg- og syntaksfeil før merge. De erstatter ikke verifisering
i en tenant.

| Jobb i GitHub | Kjører når PR-en endrer | Hva som sjekkes |
| --- | --- | --- |
| SPFx build and tests | `Source/SharePointFramework/` | `npm ci` og `npm run build` i `ProvisionWebParts/`: testene, produksjonsbygget og `.sppkg`-pakken |
| ARM templates are valid JSON | `*.json` under `Source/ARMTemplates/` | At hver fil er gyldig JSON, uten kommentarer og uten komma etter siste element |
| PnP templates are valid XML | `*.xml` under `Source/Templates/` | At hver fil er gyldig XML |
| PowerShell scripts parse | `*.ps1` i hele repoet | At hvert skript parser i PowerShell 7. Skriptene kjøres ikke, og PSScriptAnalyzer-reglene sjekkes ikke |
| Integration tests (Static) | `Tests/` eller `Source/` | `Static`-nivået i integrasjonstestene: regresjonstester for rettede feil, kjørt uten tenant. Se [Integrasjonstester før release](#integrasjonstester-før-release) |

En jobb som ikke gjelder endringene i PR-en, hoppes over og regnes som bestått. Endrer PR-en selve
workflowen, kjører alle jobbene. Feil vises med fil og linje i loggen og som merknad på linjen i PR-en.
Bicep-filene sjekkes ikke.

JSON-, XML- og PowerShell-sjekken kan du kjøre lokalt før du pusher. Du trenger PowerShell 7:

```powershell
./.github/scripts/check-syntax.ps1                    # alle tre
./.github/scripts/check-syntax.ps1 -Check PowerShell  # bare én av dem
```

## Integrasjonstester før release

Integrasjonstestene ligger i [`Tests/Integration/`](Tests/Integration/README.md). De gjentar kontrollene
fra testrunden for 1.3.0, så en ny release ikke ødelegger noe som virket før. Hver rettet feil har en
test med fast ID i [`Catalog.psd1`](Tests/Integration/Catalog.psd1).

- `Static` kjøres i CI på hver PR og trenger ingen tenant.
- `Install` og `Provisioning` kjøres mot en testtenant før release. Du starter dem selv, og skriptet
  spør før det endrer noe.

```powershell
./Tests/Integration/Invoke-BpIntegrationTests.ps1                          # Static
./Tests/Integration/Invoke-BpIntegrationTests.ps1 -Tag Static, Provisioning # også mot testtenanten
```

Kjør aldri testene mot en kundetenant. Tenant-detaljer hører hjemme i `tests.local.psd1`, som git
ignorerer. Rettes en feil, legger du til en rad i katalogen og en test med samme ID.

## Dokumentasjon som PDF

Skal dokumentasjonen deles utenfor GitHub – typisk som underlag for en sikkerhetsgjennomgang i en organisasjon som vurderer løsningen – bygger `Source/Scripts/build-docs-pdf.mjs` én samlet PDF med tittelside, innholdsfortegnelse, rendrede mermaid-diagrammer og kryssreferansene skrevet om til interne anker:

```sh
npm install --no-save markdown-it markdown-it-anchor playwright-core mermaid
node Source/Scripts/build-docs-pdf.mjs
```

PDF-en havner i `docs-pdf/`. Legger du til et nytt markdown-dokument, føy det inn i `ORDER`-arrayen øverst i skriptet – ellers hoppes det over, og skriptet sier hvilke filer det gjelder.

## Versjonering

Løsningen følger [SemVer](https://semver.org/lang/no/): `MAJOR.MINOR.PATCH`. Kriteriene
er konkrete for denne løsningen:

| Ledd | Når det økes | Eksempel |
| --- | --- | --- |
| **MAJOR** | Oppgraderingen er ikke en ren `-Upgrade`: krever full deploy, manuelle oppryddingssteg, re-autorisering av API-tilkoblinger, eller rotasjon av hemmeligheter | 1.0.0: migreringen til managed identity |
| **MINOR** | Ny funksjonalitet som `-Upgrade` håndterer selv — nye lister, Logic Apps, runbooks, webdeler eller innstillinger | Ny `Guest Requests`-liste med `ProcessGuestRequest` |
| **PATCH** | Rettelser innenfor eksisterende komponenter, uten nye ressurser eller skjemaendringer | Feilmeldinger, innhold i `StatusReason`, nye pre-flight-sjekker |

### `VERSION` er eneste kilde

Versjonsnummeret står i **`VERSION`** i repo-rot, som én linje (`1.0.0`). `deploy.ps1`
leser den derfra — nummeret skal ikke hardkodes noe annet sted. Er fila borte eller
feilformatert, stopper ikke installasjonen: versjonen faller til `unknown`, og
pre-flight-sjekklista sier hvorfor. Unntaket er `package-solution.json`, som SPFx og
app-katalogen leser selv. Release-workflowen sjekker at den stemmer med `VERSION`.

### Release-rutine

En release er det som ligger på `dev`, etter at det er testet samlet i en tenant.

1. Lag en gren fra `dev`. Oppdater `VERSION` med det nye nummeret, og `solution.version` og
   `features[].version` i `config/package-solution.json` for hver SPFx-løsning
   (`1.0.1` → `1.0.1.0`). Teams-appen får versjonen fra `package-solution.json`.
2. Gi seksjonen «Uutgitt» i [CHANGELOG.md](CHANGELOG.md) versjon og releasedato
   (`## 1.0.1 - 29.10.2026`).
3. Commit endringene: `Release 1.0.1`, og merge PR-en inn i `dev`.
4. Lag en PR fra `dev` til `main` med tittelen `Release 1.0.1`. Merge den med
   **Create a merge commit**. Ikke bruk squash eller rebase: da får `main` commits som ikke
   finnes på `dev`, og neste release-PR får konflikter.
5. Lag en annotert tag på `main`, og push den:

    ```sh
    git fetch origin
    git tag -a v1.0.1 -m "Bestillingsportalen 1.0.1" origin/main
    git push origin v1.0.1
    ```

6. Workflowen [`release.yml`](.github/workflows/release.yml) bygger installasjonspakken
   `bestillingsportalen-<versjon>.zip` og lager et utkast til release med pakken og
   `SHA256SUMS.txt` vedlagt og versjonens seksjon fra CHANGELOG.md som tekst.
   Skriv høydepunktene øverst, og trykk **Publish release**.

Workflowen stopper før noe lastes opp hvis taggen ikke stemmer med `VERSION` og
`package-solution.json`, eller ikke ligger på `main`. Rett feilen, slett taggen og tagg på
nytt. Finnes releasen fra før, byttes bare filene, og teksten blir stående. For å bygge
filene på nytt for en eksisterende tag: **Actions → Release → Run workflow**, med taggen.

Pakken kan også bygges lokalt med `.github/scripts/build-release-assets.ps1 -Version 1.0.1`
(PowerShell 7 og Node.js; `-SkipSPFxBuild` pakker en allerede bygd `.sppkg`). Den havner i
`release-assets/`. Pakken inneholder det en installasjon trenger: skriptene, malene,
ARM-malene, runbookene, ressursene og dokumentasjonen, med den
bygde `.sppkg`-fila og Teams-app-zipen på plass under `sharepoint/solution/`. SPFx-kildekoden,
bildene til dokumentasjonen og GitHub-innstillingene er ikke med.

Ved installasjon stempler `deploy.ps1` versjonen inn i miljøet på to steder — se
[Upgrade.md](Upgrade.md#hvilken-versjon-kjører-miljøet).

### Hotfiks

En feil i en utgitt versjon som ikke kan vente til neste release, rettes fra `main`:

1. Lag en gren fra `main`, rett feilen, og øk PATCH som i steg 1 i release-rutinen. Rettingen
   får en egen seksjon i `CHANGELOG.md` med versjon og dato, for eksempel
   `## 1.2.1 - 15.12.2026`.
2. Send PR-en mot `main`, merge den, og tagg `main` som i steg 5.
3. Lag en PR fra `main` til `dev`, og merge den med **Create a merge commit**, så rettingen
   også kommer med i neste release. I `CHANGELOG.md` skal den nye versjonsseksjonen stå etter
   «Uutgitt».

## DO's og DON'Ts

- **DO** følg samme prosjektstruktur som eksisterende prosjekt.
- **DO** fremhev hvordan gjeldende oppførsel er feil når du fikser bugs.
- **DO** hold diskusjoner fokuserte. Når et nytt eller relatert tema dukker opp, er det ofte bedre å opprette et nytt issue enn å sidespore samtalen.
- **DO NOT** eksporter en Logic App fra designeren i Azure Portal tilbake til ARM-malene i `Source/ARMTemplates/LogicApps/`. Designeren gjør `[variables('uamiId')]` om til en hardkodet ressurs-ID, som binder malen til én ressursgruppe/subscription. Rediger malene manuelt og behold ARM-uttrykkene.
- **DO** kjør `node Source/Scripts/export-teams-card-samples.mjs` når du endrer et Teams-kort i en Logic App, og commit eksemplene i `Source/AdaptiveCards/`. Se [Godkjenningsflyt](./Approval-flow.md#endre-kortene).
- **DO** legg den gamle definisjonen av visningen inn i `TemplateViews` i `Source/Scripts/ListViews.psd1` når du endrer kolonnene, sorteringen, filteret eller antall elementer per side i en visning i PnP-malen. Ellers tror neste oppgradering at en kunde har endret den gamle visningen, og beholder den under et nytt navn. Se [Listevisninger](./Upgrade.md#listevisninger-én-standardvisning-per-liste).
- **DO NOT** endre oppsettet av rader og webdeler i `Source/Templates/FrontPage.xml` uten å legge det nye oppsettet i `Layouts` i `Source/Scripts/FrontPage.psd1` med neste nummer og sette `Design` til det nummeret. Da bytter neste deploy ut sider i et eldre design som ingen har redigert. Sider som er redigert, beholder sitt design. En endring som ikke endrer oppsettet, for eksempel bare tekst, når bare nye installasjoner. Nye tekster legges inn på alle språk i `Source/Scripts/FrontPage.psd1`, uten `"` eller `\`. Se [Forsiden](./Configuration-guide.md#merknad-forsiden).
- **DO NOT** hardkod versjonsnummeret i `deploy.ps1` eller andre filer — `VERSION` i repo-rot er eneste kilde.
- **DO NOT** send inn PR-er for kodestilendringer.
- **DO NOT** overrask oss med store PR-er. Opprett heller et issue og start en diskusjon slik at vi kan bli enige om en retning før du investerer mye tid.
- **DO NOT** commit kode du ikke har skrevet selv.
- **DO NOT** send inn PR-er som refaktorerer eksisterende kode uten diskusjon først.
