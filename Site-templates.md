# Site Templates

Bestillingsportalen inkluderer muligheten til å anvende Site Templates (tidligere kjent som Site Designs) når en bruker bestiller opprettelse av et SharePoint-område (Team Site, Office 365 Group, Communication Site eller Hub Site).

Løsningen inkluderer også muligheten til å anvende PnP Provisioning-maler, som kan anvendes **i stedet for** Site Templates. Se [PnP Templates](/PnP-templates.md) for mer informasjon.

Alle tilgjengelige Site Templates i tenantens SharePoint hentes av en Logic App og en Runbook – begge kalt `GetSiteTemplates`.

Dette inkluderer innebygde maler – Topic, Showcase, Blank osv. – og eventuelle egendefinerte maler som er opprettet.

Malene lagres i en SharePoint-liste kalt `Site Templates` i Bestillingsportalen-området.

Følgende egenskaper lagres i listen:

- **Title** – Tittel på malen, f.eks. Topic
- **SiteTemplateId** – Unik ID (GUID) på malen
- **PreviewImage** – Lenke til forhåndsvisningsbilde
- **WebTemplate** – Web template malen gjelder for (1 for Team Site uten gruppetilknytning, 64 for gruppetilknyttet Team Site, 68 for Communication/Hub site)
- **ThemeName** – Navn på et SharePoint-tema i tenanten som skal anvendes på området når det er opprettet. Blank hvis du ikke vil anvende et tema. Kan være et innebygd tema (f.eks. `Blue`) eller et egendefinert (f.eks. `Contoso Dark`).

![Site templates list screenshot](/Images/SiteTemplatesList.png)

Brukerne velger ikke mal i webdelen eller Teams-appen. Typen i `Provisioning Types` peker på en rad i listen: `TemplateId` på typen er ID-en til listeelementet. Webdelen bruker bare PnP-malen på den raden (`ApplyPnPTemplate` og `PnPTemplateURL`), se [PnP-maler](/PnP-templates.md).

> **Site Template og tema brukes ikke i dag.** Webdelen sender verken `SiteTemplateId` eller `ThemeName` med bestillingen, så `ProcessProvisionRequest` bruker ingen av dem for bestillinger fra webdelen eller Teams-appen.

Logic App-en `GetSiteTemplates` håndterer opprettelse, oppdatering og sletting av listeelementer i Site Templates-listen. Den håndterer ikke oppdatering av `ThemeName`-kolonnen – denne må populeres manuelt.

Logic App-en sletter bare rader som har en `SiteTemplateId` og der malen ikke lenger finnes i tenanten. Rader uten `SiteTemplateId`, som referansene til [PnP-maler](/PnP-templates.md), lar den være.
