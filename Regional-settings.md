# Regionale innstillinger

Bestillingsportalen setter språk og tidssone på hvert område den oppretter. Verdiene kommer fra innstillingene `DefaultLCID` og `DefaultTimeZone` i `Provisioning Request Settings`. En administrator kan også la brukerne velge språk og tidssone selv i bestillingsskjemaet.

## Standard språk og tidssone

Webdelen og Teams-appen sender `DefaultLCID` og `DefaultTimeZone` med hver bestilling. Etter installasjon er verdiene 1044 (norsk bokmål) og 4 ((UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna).

Slik endrer du standardverdiene:

1. Åpne listen `Provisioning Request Settings` på Bestillingsportalen-området.
2. Sett `Value` på `DefaultLCID` til LCID-en for språket. LCID-ene står i listen `Locales`.
3. Sett `Value` på `DefaultTimeZone` til ID-en for tidssonen. ID-ene står i kolonnen `Time Zone Id` i listen `Time Zones`.

Webdelen mellomlagrer innstillingene i nettleserøkten. En endring gjelder derfor fra brukeren åpner webdelen i en ny fane eller en ny nettleserøkt.

En gyldig verdi er et positivt heltall med 1–9 sifre, uten ledende null. Hvis en verdi mangler eller er ugyldig, bruker både webdelen og Logic Appen `ProcessProvisionRequest` 1044 for språk og 4 for tidssone. Det er de samme verdiene som webdelen sendte før den leste innstillingene, så installasjoner som ikke har endret innstillingene, får de samme verdiene som før.

Verken webdelen eller Logic Appen kontrollerer verdiene mot listene `Locales` og `Time Zones`. En tidssone-ID som SharePoint ikke kjenner, gir feil i steget `SetRegionalSettings` i runbooken `ConfigureSpace`.

> **Om språket:** Områdets språk kan ikke endres etter at området er opprettet. Vi har sett problemer når et område får et annet språk enn tenantens rot-område.
>
> `deploy.ps1` viser språket på rot-området i sjekklisten før kjøringen, se [Installasjonsveiledningen](./Deployment-guide.md). For gruppeområder, se også [Språk på gruppeområder](./Group-site-language.md).

## Hva brukeren ser

Bestillingsskjemaet viser feltene **Språk** og **Tidssone** på trinnet «Annen informasjon». Feltene viser verdiene som bestillingen sendes med, med navn fra listene `Locales` og `Time Zones`. Hvis ID-en ikke finnes i listen, eller listen ikke kan leses, viser feltet ID-en, for eksempel «Språk-ID 1044».

Feltene er låst som standard. Brukeren ser da hvilket språk og hvilken tidssone området får, og kan ikke endre dem.

## La brukeren velge språk og tidssone (valgfritt)

Slik lar du brukeren velge:

1. Rediger siden med webdelen, og åpne egenskapene til webdelen.
2. Slå på **La brukeren velge språk og tidssone** (`allowRegionalChoice`) under **Feltlogikk**.
3. For Teams-appen: sett `"allowRegionalChoice": true` i `SiteAssets/TeamsAppConfig.json` på Bestillingsportalen-området.

Brukeren velger da fra listene `Locales` og `Time Zones`. `DefaultLCID` og `DefaultTimeZone` er forhåndsvalgt. Under språkfeltet står det at språket ikke kan endres etter at området er opprettet.

Hvis en liste ikke kan leses, er feltet låst, og bestillingen får standardverdien.

### Begrense valgene

Listene inneholder alle språk og tidssoner som SharePoint Online støtter. Slett elementene du ikke trenger, for å begrense valgene. Behold elementene for `DefaultLCID` og `DefaultTimeZone`, ellers viser feltet bare ID-en.

PnP-malen legger slettede standardelementer tilbake når malen anvendes på nytt ved en oppgradering. Kontroller listene etter oppgraderingen, se [Oppgraderingsveiledningen](./Upgrade.md).

**Time Zones:**

![Time zones list screenshot](./Images/TimeZonesList.png)

**Locales:**

![Locales list screenshot](./Images/LocalesList.png)

---

## Språk på området og regionale innstillinger

Språket (LCID) i bestillingen brukes to steder:

- **Områdets språk** settes når området opprettes, og kan ikke endres etterpå. For områdetyper som oppretter en Microsoft 365-gruppe sendes språket som `SPSiteLanguage` til Graph (se [Språk på gruppeområder](./Group-site-language.md) for workaround-en når Graph ignorerer det). For kommunikasjonsområder og teamområder uten gruppe sendes det som `Lcid` til `SPSiteManager/create`.
- **Regionale innstillinger** (`LocaleId` og tidssone) settes av runbooken `ConfigureSpace` etter opprettelsen, med `LCID` og `TimeZoneId` fra bestillingen. Disse styrer dato-, tall- og kalenderformat, og kan endres senere under områdeinnstillingene.

### Reserveverdien i `ProcessProvisionRequest`

Webdelen fyller alltid ut `LCID` og `TimeZoneId`. Hvis en bestilling fra en annen kilde mangler et av feltene, bruker `ProcessProvisionRequest` `DefaultLCID` eller `DefaultTimeZone` i stedet. Reserveverdien gjelder alle stegene som bruker språk eller tidssone:

- `SPSiteLanguage` når Microsoft 365-gruppen opprettes, og runbooken `CreateGroupWithLanguage`
- `Lcid` til `SPSiteManager/create`
- runbookene `ConfigureSpace` og `CustomerSpecific`

Logic Appen leser innstillingene med samme regel som webdelen. En ugyldig verdi gir 1044 og 4, og kjøringen fortsetter. `Test-Installation.ps1 -TestProvision` fyller ut begge feltene på samme måte som webdelen.
