# Provisioning Types

Bestillingsportalen støtter opprettelse av følgende typer samarbeidsområder (kalt «types»):

- SharePoint Team Site (uten gruppetilknytning)
- Office 365 Group
- Communication Site
- Hub Site
- Microsoft Teams Team
- Viva Engage Community

En SharePoint-liste kalt `Provisioning Types` lagrer hver type samarbeidsområde som en bruker kan bestille.

Områdetypene vises til sluttbrukere i Bestillingsportalen webdel eller Teams app på «Velg mal»-skjermen.

![Provisioning types list screenshot](/Images/ProvisioningTypesList.png)

## Tilpasning av områdetyper

For å tilpasse en type, rediger listeelementet og oppdater verdien på én av følgende kolonner:

- **Title** – Tittel på områdetypen. Du kan endre denne hvis terminologien er annerledes i organisasjonen din. For eksempel kan et Team Site (uten gruppe) være kjent som et «Dokumentlagringsområde». Dette er tittelen som vises til sluttbrukere i webdel eller Teams app.
- **SortOrder** – Tall som styrer rekkefølgen områdetypene vises i på «Velg mal»-skjermen.
- **Description** – Beskrivelse av områdetypen. Vises til sluttbrukere i webdel eller Teams app.
- **Allowed** – Om brukere skal kunne bestille denne områdetypen gjennom webdel eller Teams app. `False` skjuler typen, `True` viser den.
- **TemplateId** – ID-en til en rad i `Site Templates` med en PnP-mal som skal brukes for typen. Se [PnP-maler](/PnP-templates.md). Standardverdiene i malen, for eksempel `#STS3`, peker ikke på noen rad.
- **Image** – Bilde av områdetypen som vises i webdel eller Teams app. Du kan endre dette for å matche organisasjonens branding. Dette er en hyperlenke – **sørg for at bildet er tilgjengelig for alle som skal bruke webdel/Teams app**.
- **Icon** – Ikon for områdetypen som vises på «Velg mal»-steget. Som standard brukes offisielle Microsoft-logoer. **Sørg for at bildet er tilgjengelig for alle brukere**.
- **Visible To** – Sikkerhetsgruppe med brukere som denne områdetypen skal være synlig for. MÅ være en gruppe, ikke enkeltbrukere. Blank = synlig for alle med tilgang til webdel/Teams app. Eksempel: begrense opprettelse av Communication Sites til brukere i Corporate Comms.
- **Managed Path** – Managed path som skal brukes ved opprettelse av områder av denne typen. Kan brukes til å opprette SharePoint-områder under `sites`-pathen selv om tenant-standarden er `teams`.
- **Prefix Text** / **Suffix Text** – Fast tekst som legges til foran/etter områdenavnet. Hvor teksten havner, avhenger av `UseNamingConventions`. Se [Navnekonvensjoner](/Naming-conventions.md#hvordan-navnekonvensjonen-velges).
- **Prefix Use Attribute** / **Suffix Use Attribute** – Brukes ikke. Se [Attributter fra brukerens profil](/Naming-conventions.md#attributter-fra-brukerens-profil).
- **Prefix Attribute** / **Suffix Attribute** – Brukes ikke. Valgene er `Department`, `Company`, `Office`, `StateOrProvince`, `CountryOrRegion` og `JobTitle`.
- **Default Visibility** – Standard synlighet for området: `Public` eller `Private`.
- **Default Confidential Data** – Standardverdi for «Konfidensielle data»-valget for denne områdetypen.
- **Default Metadata** – Standard metadata (JSON-objekt) som anvendes ved opprettelse av området. Brukes for å lagre prosjektinformasjon og property bag-verdier.
- **External Sharing** – Om områdetypen tillater ekstern deling. Med Yes vises valget «Tillat eksterne gjester» i bestillingsskjemaet. Med No vises verken valget eller feltet Gjest(er), og bestillingen ber ikke om ekstern deling, heller ikke når `EnableExternalSharingByDefault` er `true`.
- **Default Sensitivity Label** – Standard sensitivitetsmerke-ID som anvendes på området (overstyrer global standard). Se [Sensitivity Labels](/Sensitivity-labels.md).
- **Default Sensitivity Label Library** – Standard sensitivitetsmerke-ID for dokumentbiblioteker i området.
- **Default Retention Label** – Standard oppbevaringsmerke-ID som anvendes på området. Se [Retention Labels](/Retention-labels.md).
- **Teamify** – Om området skal Teams-aktiveres automatisk som standard.
- **Join Hub** – Om området som standard skal tilknyttes en hub.
- **Default Hub** – ID-en til hub-området som områder av denne typen kobles til.

  > **Sett Default Hub når Join Hub er på.** Uten Default Hub bruker webdelen hub-området til området der webdelen ligger. Ligger webdelen på et område utenfor et hub-område, får bestillingen ingen hub-ID, og det nye området blir ikke koblet til noe hub-område. `ConfigureSpace` hopper da over steget og sier hvorfor. ID-en til hub-området står i kolonnen `HubSiteId` i listen `Hub Sites`, som Logic Appen `GetHubSites` fyller.
- **Teams Channel ID** – Teams-kanalen der bestillinger av denne typen godkjennes. Blank = `TeamsChannelID` i `Provisioning Request Settings`. Brukes bare når `PostToTeams` er `true`. Se [Egen Teams-kanal per områdetype](/Configuration-guide.md#egen-teams-kanal-per-områdetype).
- **Teams Team ID** – Teamet kanalen i `Teams Channel ID` ligger i. Blank = `TeamsTeamID` i `Provisioning Request Settings`. Brukes ikke uten `Teams Channel ID`.

**Legg ikke til nye elementer i denne listen – de vil ikke fungere.**

Du kan også redigere kolonnene som definerer navnekonvensjonen for å lage en navnekonvensjon som er spesifikk for områdetypen. Se [Navnekonvensjoner](/Naming-conventions.md) for mer informasjon.
