# PnP Templates

Bestillingsportalen støtter anvendelse av PnP Provisioning-maler når en bruker bestiller opprettelse av et SharePoint-område (Team Site, Office 365 Group, Communication Site eller Hub Site).

For øyeblikket kan disse anvendes **i stedet for** Site Templates og **kan ikke** anvendes på Microsoft Teams-team.

PnP-malfiler kan lagres i dokumentbiblioteket **`PnP Templates`**. Filene må være i **.pnp-filformat** for å fungere.

Se dokumentasjonen på <https://pnp.github.io/powershell/cmdlets/Save-PnPProvisioningTemplate.html> for hvordan du konverterer en PnP XML-fil til .pnp-format.

Når du har lastet opp PnP-malfilene, må du legge til en referanse til malen i listen **`Site Templates`**. Dette kobler PnP-malen til Site Templaten.

For å opprette en referanse til en PnP-mal, opprett et element i Site Templates-listen med følgende kolonner:

- **Title** – Tittel på malen, f.eks. «Engineering»
- **Description** – Beskrivelse av malen
- **ApplyPnPTemplate** – Sett til `Ja`
- **PnPTemplateURL** – Lim inn URL-en til PnP-malfilen fra dokumentbiblioteket **`PnP Templates`**. **VIKTIG: Sørg for at dette er den fullstendige stien til filen, ikke en snarvei-lenke.**
- **ThemeName** – Brukes ikke i dag. Webdelen sender ikke temaet med bestillingen.

Skjermbildet nedenfor viser en PnP-mal i Site Templates-listen. La alle andre kolonner stå tomme. `SiteTemplateId` må være tom: det er slik den ukentlige synkroniseringen i `GetSiteTemplates` skiller PnP-malene dine fra malene den selv har hentet fra tenanten, og bare de siste blir slettet når de forsvinner fra tenanten.

![Linking PnP template to a site template screenshot](./Images/PnPTemplate.png)

Brukeren velger ikke mal i webdelen eller Teams-appen. Typen bestemmer malen: sett `TemplateId` på typen i `Provisioning Types` til ID-en til listeelementet over. Når en bruker bestiller den typen, bruker `ProcessProvisionRequest` PnP-malen på området gjennom Azure Automation-runbooken `ConfigureSpace`.

_I en fremtidig oppdatering vil vi se på støtte for PnP-maler for Microsoft Teams-team, samt muligheten til å anvende både en Site Template OG en PnP-mal._
