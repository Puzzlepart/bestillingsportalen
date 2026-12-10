# Regionale innstillinger

Bestillingswebdelen sender alltid norsk bokmål (LCID 1044) og tidssone 4, (UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna. Feltene «Språk» og «Tidssone» vises i bestillingsskjemaet, men de er låst. Brukeren kan ikke velge noe annet, og du kan ikke endre standarden i innstillingslisten.

Det gjelder både webdelen og Teams-appen.

## Dette har ingen virkning i dag

- **`DefaultTimeZone`** i `Provisioning Request Settings` leses ikke.
- **`DefaultLCID`** brukes bare når en bestilling mangler språk, se nedenfor. Bestillinger fra webdelen har alltid språk.
- **Listene `Time Zones` og `Locales`** på Bestillingsportalen-området leses ikke av webdelen. Å slette elementer fra listene begrenser ikke hva brukerne kan velge.

Se også [Innstillinger uten virkning](./Configuration-guide.md#merknad-innstillinger-uten-virkning) i konfigurasjonsveiledningen.

---

## Språk på området og regionale innstillinger

Språket (LCID) i bestillingen brukes to steder:

- **Områdets språk** settes når området opprettes, og kan ikke endres etterpå. For områdetyper som oppretter en Microsoft 365-gruppe sendes språket som `SPSiteLanguage` til Graph (se [Språk på gruppeområder](./Group-site-language.md) for workaround-en når Graph ignorerer det). For kommunikasjonsområder og teamområder uten gruppe sendes det som `Lcid` til `SPSiteManager/create`. Er `LCID` tomt i bestillingen, brukes `DefaultLCID` fra `Provisioning Request Settings`, og mangler den raden, brukes 1033 (engelsk).
- **Regionale innstillinger** (`LocaleId` og tidssone) settes av runbooken `ConfigureSpace` etter opprettelsen, med `LCID` og `TimeZoneId` fra bestillingen. Disse styrer dato-, tall- og kalenderformat, og kan endres senere under områdeinnstillingene.

`DefaultLCID` er altså reserveverdien Logic Appen bruker når en bestilling kommer uten språk, for eksempel når noen oppretter den direkte i `Provisioning Requests`-listen. Den er ikke standardvalget i bestillingsskjemaet.
