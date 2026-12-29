# Integrasjonstester

Testene her finner feil i ting som virket før, etter større endringer og før release. De gjentar
kontrollene fra testrunden for 1.3.0. Hver feil som ble rettet der, har sin egen test.

Kjør aldri testene mot en kundetenant eller et produksjonsmiljø. `Provisioning` og `Guests` lager
grupper, team og områder, og endrer innstillinger mens de kjører. `Guests` inviterer også gjester.

## Nivåene

| Nivå | Tenant | Hva testene gjør | Tid |
| --- | --- | --- | --- |
| `Static` | Nei | Leser kildekoden og kjører skriptene mot falske PnP-kommandoer. Kjøres i CI på hver PR. | Under ett minutt |
| `Install` | Ja | Kjører `Test-Installation.ps1` og tar et øyeblikksbilde av installasjonen. Leser bare. | Ca. 5 minutter |
| `Provisioning` | Ja | Legger inn bestillinger, venter til de er ferdige og sjekker gruppen, teamet og området. | Ca. 1 time |
| `Guests` | Ja | Inviterer og fjerner testgjester som to vanlige eiere, og sjekker SharePoint og Entra ID etterpå. | Ca. 2 timer, mer med sletting og `-Attended` |
| `Upgrade` | Ja | Planlagt. Står i katalogen, men er ikke automatisert ennå. | |
| `Manual` | Ja | Planlagt. Det som må gjøres for hånd: godkjenning i Teams, webdelene, Samarbeidsparter. | |

Fire tagger skiller ut tilfeller som påvirker mer enn testene selv:

- `Disruptive` endrer i noen minutter en innstilling alle bestillinger i installasjonen bruker. Disse
  tilfellene kjøres til slutt. Utelat dem med `-ExcludeTag Disruptive`.
- `TenantWide` endrer `ClassificationList` i Entra ID for hele tenanten i ca. 5 minutter. Disse
  tilfellene kjøres bare med `-AllowTenantWide`, og du må skrive `ja` hver gang.
- `AccountDeletion` ber Bestillingsportalen slette kontoene til testgjestene. Disse tilfellene kjøres
  bare med `-AllowAccountDeletion`, og du må skrive `ja` hver gang.
- `Attended` stopper og ber deg gjøre noe i nettleseren. Disse tilfellene kjøres bare med `-Attended`.

## Kjøre Static

Du trenger PowerShell 7 og Pester 5.5 eller nyere 5.x:

```powershell
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser
./Tests/Integration/Invoke-BpIntegrationTests.ps1
```

Windows har Pester 3.4 innebygd. Den versjonen kan ikke kjøre testene, men den påvirkes ikke av
installasjonen over.

## Kjøre mot testtenanten

### Første gang

1. Kopier `tests.example.psd1` til `tests.local.psd1` i samme mappe, og fyll ut verdiene. git
   ignorerer `tests.local*.psd1`.
2. Sett `IsTestTenant = $true`. Uten den verdien starter ikke testene.
3. Logg inn i Azure CLI med mappen fra `AzureConfigDir`. Da endres ikke standardoppsettet ditt i
   `~/.azure`:

   ```powershell
   $env:AZURE_CONFIG_DIR = "$HOME/.azure-bestillingsportalen-test"
   az login --tenant <TenantId>
   ```

Du trenger PnP.PowerShell 3.2 eller nyere, og en konto som eier Bestillingsportalen-området og har
tilgang til ressursgruppen.

### Kjøringen

```powershell
./Tests/Integration/Invoke-BpIntegrationTests.ps1 -Tag Static, Provisioning
```

Skriptet gjør dette i rekkefølge:

1. Kjører `Static`.
2. Logger inn med PnP og stopper hvis PnP eller Azure CLI er koblet til en annen tenant, et annet
   område eller et annet abonnement enn i `tests.local.psd1`.
3. Viser tilfellene, hva de endrer og omtrent hvor lenge de tar. Kjøringen starter først når du
   skriver navnet på tenanten.
4. Kjører `Install`, så `Provisioning`, og til slutt kontrollen av at installasjonen er som før.
5. Setter tilbake alle innstillinger testene endret, også når en test feiler.
6. Viser alt kjøringen laget, og legger det i papirkurven hvis du skriver `ja`.

`Provisioning` kjører alltid `Install` også. Øyeblikksbildet før kjøringen og kontrollen etterpå
ligger der.

Testene endrer aldri `EnableAutoApproval`. Bestillingene legges inn med status `Approved`, slik
webdelen skriver dem når automatisk godkjenning er på. Andres bestillinger i samme installasjon blir
derfor ikke godkjent av kjøringen.

### Gjestetestene

```powershell
./Tests/Integration/Invoke-BpIntegrationTests.ps1 -Tag Static, Guests
```

Fyll først ut den siste delen av `tests.local.psd1`:

- `Owner1` og `Owner2` er to vanlige brukere som kan bestille. De kan ikke være administrator av
  Bestillingsportalen. Nettleseren åpnes én gang for hver av dem, og testene stopper hvis feil konto
  logger inn. Appen i `PnPClientId` må ha `http://localhost` som omadresserings-URI.
- `GuestAddressPattern` gir nye gjester i hver kjøring, for eksempel `navn-{0}@example.com`.
  Adressen kan ikke ha `+`, for Entra ID avviser slike invitasjoner. Bruk et domene dere har
  kontroll over, for Bestillingsportalen sender e-post til gjestene. Testene
  rører bare gjester med kjørings-ID-en i adressen, og `ExistingGuestAddress`.
- `ExistingGuestAddress` er en gjest som finnes fra før, og som dere kan miste. Bruk aldri en konto
  noen trenger.

Mens testene kjører, er `EnableGuestRemoval` og `EnableGuestAccountDeletion` slått av og på for hele
installasjonen. Kjør dem derfor ikke mens andre bruker Bestillingsportalen. De to `Disruptive`-
tilfellene ødelegger i tillegg en handling i `ProcessGuestRemoval` og `ProcessGuestRequest` i noen
minutter. Den opprinnelige Logic Appen lagres i `reports/<kjørings-ID>/` og settes tilbake.

Blir en konto slettet som skulle bestå, gjenoppretter testene den og kjører ikke resten av
slettetilfellene.

### Det kjøringen lager og endrer

Alt kjøringen lager, har tittelen `BPTEST-<kjørings-ID> <test-ID>` og aliaset
`bptest<kjørings-ID><test-ID>`. Kjørings-ID-en er tidspunktet, `MMddHHmm`.

Kjøringen skriver alt i `reports/<kjørings-ID>/`:

| Fil | Innhold |
| --- | --- |
| `resultater.md` | Rapporten: én rad per test, med funn og PR, forventet og faktisk resultat |
| `junit-static.xml`, `junit-tenant.xml` | Resultatene for verktøy som leser JUnit |
| `created.jsonl` | Alt kjøringen laget: bestillinger, grupper, områder, listerader, gjester |
| `changes.json` | Den opprinnelige verdien til alt kjøringen endret, og om den er satt tilbake |
| `snapshot-before.json`, `snapshot-after.json`, `snapshot-diff.json` | Installasjonen før og etter, og forskjellene |
| `test-installation-*.log` | Utdataene fra `Test-Installation.ps1` |

Opprydningen sletter ingenting permanent. Grupper og gjester slettes og kan gjenopprettes i
Entra ID i 30 dager. Områder, listerader og sider går i papirkurven. Bestillingene blir stående i
`Provisioning Requests`.

Svarte du nei til opprydningen, eller stoppet kjøringen, rydder du senere med:

```powershell
./Tests/Integration/Invoke-BpIntegrationTests.ps1 -Cleanup -RunId <kjørings-ID>
```

Stoppet kjøringen før innstillingene ble satt tilbake, står de opprinnelige verdiene i
`changes.json`.

## Legge til en test

1. Legg til en rad i [`Catalog.psd1`](Catalog.psd1) med en ny ID, hva testen endrer, hva som skal
   skje, hvordan det ryddes og hvilke funn eller PR-er den sikrer mot.
2. Skriv en `It` som begynner med ID-en og et kolon, i mappen for nivået. Blokken rundt må ha nivået
   som tagg, og taggene til raden, hvis den har noen.
3. Kjør `Static`. Testen `STAT-CAT-02` sjekker at katalogen og testene stemmer.

Rettes en feil fra en testrunde, legger du funnet i `FixedFindings` øverst i katalogen. Da sjekker
`STAT-CAT-03` at funnet har en test.

Skriv aldri tenant-detaljer i testene: tenant-ID, URL-er, klient-ID-er, e-postadresser eller
gruppe-ID-er. Repoet er offentlig. Bruk `contoso` i eksempler, og hent ekte verdier fra
`tests.local.psd1` når testen kjører. Testen `STAT-SEC-01` leter etter slike detaljer i denne mappen.

## Filene

| Fil | Innhold |
| --- | --- |
| `Invoke-BpIntegrationTests.ps1` | Startskriptet |
| `BP.TestKit.psm1` | Hjelpefunksjonene: oppsett, tenantvakt, lagring og tilbakestilling, opprydning, rapport |
| `BP.GuestKit.psm1` | Hjelpefunksjonene for `Guests`: innlogging som eier, testgjester, testområder og fasit |
| `Catalog.psd1` | Testkatalogen |
| `tests.example.psd1` | Eksempel på oppsett |
| `Static/`, `Install/`, `Provisioning/`, `Guests/` | Testene for hvert nivå |
