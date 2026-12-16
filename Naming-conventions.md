# Navnekonvensjoner

Bestillingsportalen kan legge et prefiks og et suffiks rundt tittelen brukeren skriver når grupper, team, SharePoint-områder og Viva Engage-fellesskap opprettes.

> Dette dokumentet handler om navn på det **brukerne bestiller**. Navnekonvensjonen for løsningens egne Azure-ressurser (`bestillingsportalen-uami`, `-auto`, ressursgruppa osv.) er dokumentert i [Teknisk løsningsbeskrivelse kap. 2.3](./Teknisk-losningsbeskrivelse.md#23-azure-egen-ressursgruppe).

Når en bruker bestiller i Bestillingsportalen-webdelen eller Teams-appen, viser skjemaet navnene som blir opprettet: visningsnavnet, aliaset og URL-en. Se [Forhåndsvisning i skjemaet](#forhåndsvisning-i-skjemaet).

![Naming conventions example screenshot](./Images/NamingConventionsExample.png)

Navnekonvensjoner kan settes på tre nivåer:

1. **Global**: raden `NamingConvention` i `Provisioning Request Settings`.
2. **Områdetype**: kolonnene Prefix Text og Suffix Text på typen i `Provisioning Types`. Områdetypene er de samarbeidstypene en bruker kan bestille, for eksempel Team Site, Communication Site og Microsoft Teams Team.
3. **Teams-mal**: kolonnene Prefix Text og Suffix Text på malen i `Teams Templates`.

Innstillingen `UseNamingConventions` i `Provisioning Request Settings` bestemmer hvilke nivåer som brukes, og hvor prefikset og suffikset havner. Se [Hvordan navnekonvensjonen velges](#hvordan-navnekonvensjonen-velges).

Det finnes foreløpig ikke grensesnitt i webdel eller Teams app for å konfigurere dette, så navnekonvensjoner må settes opp i SharePoint-området inntil videre.

## Hvordan navnekonvensjonen velges

### `UseNamingConventions` er `true`

Bestillingsportalen bruker det første nivået i denne rekkefølgen der Prefix Text eller Suffix Text er satt:

1. **Teams-mal**: malen brukeren har valgt i skjemaet. Nivået gjelder bare når området blir et team, det vil si når typen er Microsoft Teams Team eller brukeren har slått på Teams for området.
2. **Områdetype**: typen brukeren har valgt.
3. **Global**: raden `NamingConvention`.

Prefikset og suffikset legges i visningsnavnet på gruppen, teamet, SharePoint-området eller fellesskapet. De legges også i aliaset (e-postadressen til gruppen) og i URL-en.

Nivået brukes i sin helhet. Har typen bare Prefix Text, får navnet typens prefiks og ikke noe suffiks, selv om den globale raden har Suffix Text.

Eksempel: Den globale raden har Prefix Text `GRP_`. Typen Communication Site har Prefix Text `COMM_`. Teams-malen Manage a Project har Prefix Text `PRJ_`. Typene Team Site og Microsoft Teams Team har ingen navnekonvensjon. Tittelen er `Salg og marked`.

| Bestilling                                      | Nivå som brukes | Visningsnavn          | Alias og siste del av URL-en |
| ----------------------------------------------- | --------------- | --------------------- | ---------------------------- |
| Team Site                                       | Global          | `GRP_Salg og marked`  | `GRP_Salgogmarked`           |
| Communication Site                              | Områdetype      | `COMM_Salg og marked` | `COMM_Salgogmarked`          |
| Microsoft Teams Team med malen Manage a Project | Teams-mal       | `PRJ_Salg og marked`  | `PRJ_Salgogmarked`           |
| Microsoft Teams Team med standardmalen          | Global          | `GRP_Salg og marked`  | `GRP_Salgogmarked`           |

### `UseNamingConventions` er `false`

Dette er verdien etter installasjon.

Bare typens Prefix Text og Suffix Text brukes, og bare i aliaset og URL-en. Visningsnavnet er tittelen brukeren skrev. Den globale raden og Teams-malene brukes ikke.

Innstillingen passer når typene skal skilles i URL-en og e-postadressen, og navnene i Teams og SharePoint skal stå slik brukeren skrev dem.

Eksempel: Typen Communication Site har Prefix Text `COMM_`, og tittelen er `Salg og marked`.

| Visningsnavn     | Alias               | URL                                                       |
| ---------------- | ------------------- | --------------------------------------------------------- |
| `Salg og marked` | `COMM_Salgogmarked` | `https://<tenant>.sharepoint.com/sites/COMM_Salgogmarked` |

**Viva Engage-fellesskap er et unntak.** `ProcessProvisionRequest` gir fellesskapet navnet fra kolonnen `SpaceDisplayName` på bestillingen. Fellesskapet får derfor typens prefiks og suffiks i visningsnavnet også når `UseNamingConventions` er `false`.

### Hva bestillingen inneholder

Webdelen skriver navnene i disse kolonnene i `Provisioning Requests`:

| Kolonne                     | Innhold                                                                              |
| --------------------------- | ------------------------------------------------------------------------------------ |
| `Title`                     | Tittelen brukeren skrev.                                                             |
| `SpaceDisplayName`          | Prefiks, tittel og suffiks. E-postene i godkjenningen viser denne verdien som tittel. |
| `SiteAlias`, `MailboxAlias` | Aliaset med prefiks og suffiks.                                                      |
| `SiteURL`                   | URL-en med aliaset.                                                                  |
| `Prefix`, `Suffix`          | Prefikset og suffikset fra nivået som brukes.                                        |

`ProcessProvisionRequest` gir gruppen, teamet og SharePoint-området navnet `Prefix` + `Title` + `Suffix` når `UseNamingConventions` er `true`. Når den er `false`, får de navnet `Title`.

### Forhåndsvisning i skjemaet

Skjemaet bruker de samme reglene som bestillingen:

- Feltet **Områdenavn** viser prefikset og suffikset som merker foran og etter tittelen når de blir en del av visningsnavnet.
- Feltet **Alias/navn** viser aliaset, og feltet **Områdeadresse** viser URL-en. Begge har prefikset og suffikset.

Når `UseNamingConventions` er `false`, står det derfor ingen merker ved Områdenavn. Alias/navn og Områdeadresse viser typens prefiks og suffiks.

### Tegn i alias og URL

- Aliaset og URL-en får tittelen uten mellomrom og uten andre tegn enn a–z, A–Z, 0–9 og bindestrek. Visningsnavnet beholder tittelen slik brukeren skrev den.
- Aliaset er på høyst 64 tegn. Tittelen kortes av slik at prefikset og suffikset får plass.
- Prefikset og suffikset brukes slik de står, også i aliaset. Bruk bare bokstavene a–z, tall, bindestrek og understrek i Prefix Text og Suffix Text. Et mellomrom gir et ugyldig alias, og opprettelsen av gruppen feiler.

### Attributter fra brukerens profil

Listene har også kolonnene Prefix Use Attribute, Prefix Attribute, Suffix Use Attribute og Suffix Attribute. Disse kolonnene brukes ikke. Verken webdelen eller `ProcessProvisionRequest` leser brukerens profil, så et attributt som `Department` kommer ikke med i navnet.

Bruk Prefix Text og Suffix Text. Sett Prefix Use Attribute og Suffix Use Attribute til `No`, og la Prefix Attribute og Suffix Attribute stå tomme.

## Hvordan ser dette ut?

Eksemplene nedenfor gjelder når `UseNamingConventions` er `true`. Skjermbildene viser brukerens avdeling og stillingstittel som suffiks. Attributter brukes ikke i dag (se [Attributter fra brukerens profil](#attributter-fra-brukerens-profil)), så et suffiks må være fast tekst.

**Teams:**

Når et team opprettes med navnekonvensjon, vises det slik:

![Teams naming convention screenshot](./Images/TeamsNamingConvention.png)

- I eksemplet over er `GRP_` og `PRJ_` konfigurerte prefikser.
- Den midtre delen er tittelen brukeren skrev. Her har brukeren valgt å opprette et Teams-team.
- Suffiksene i skjermbildet er brukerens avdeling og stillingstittel (`JobTitle`).
- Understrek skiller prefikset og suffikset fra tittelen. Bindestrek kan også brukes. Bruk ikke mellomrom, se [Tegn i alias og URL](#tegn-i-alias-og-url).

**SharePoint-områder (Team Sites / Office 365 Groups / Communication Sites / Hub Sites og områder bak et team):**

Navnet og URL-en følger navnekonvensjonen:

![SharePoint site naming convention screenshot](./Images/SPOSiteNamingConvention.png)

Mellomrom i områdets tittel fjernes i URL-en til SharePoint-området.

**Viva Engage:**

Viva Engage-fellesskap oppfører seg på samme måte som et Teams-team. Visningsnavnet beholder mellomrom hvis de er spesifisert i områdets tittel, men aliaset på gruppen får mellomrommene fjernet. Fellesskapet får prefikset og suffikset i visningsnavnet også når `UseNamingConventions` er `false`, se [unntaket for Viva Engage](#usenamingconventions-er-false).

F.eks.: `VE_My Viva Engage Community`.

![Viva Engage naming convention screenshot text](./Images/VivaEngageNamingConvention.png)

**Entra ID:**

Gruppenavnet og e-postadressen i Entra ID følger navnekonvensjonen. Gruppenavnet beholder mellomrom, mens e-postadressen får dem fjernet automatisk. Når `UseNamingConventions` er `false`, følger bare e-postadressen typens navnekonvensjon.

![Entra ID naming convention screenshot](./Images/AADNamingConvention.png)

## Konfigurasjon

Innstillingen **`UseNamingConventions`** i `Provisioning Request Settings`-listen bestemmer hvordan navnekonvensjonene brukes. Etter installasjon er den satt til `false`. Sett den til `true` for å bruke den globale navnekonvensjonen og Teams-malenes navnekonvensjoner, og for å få prefikset og suffikset i visningsnavnet.

![Use naming convention setting screenshot](./Images/UseNamingConventions.png)

### Global navnekonvensjon

Den globale navnekonvensjonen brukes bare når `UseNamingConventions` er `true`. Den gjelder bestillinger der verken typen eller Teams-malen har Prefix Text eller Suffix Text.

_Både et prefiks og et suffiks kan settes. De legges foran og etter tittelen brukeren skriver._

---

For å sette en **global navnekonvensjon**, følg stegene nedenfor:

1. Gå til `Provisioning Request Settings`-listen i SharePoint-området.
2. Rediger listeelementet `NamingConvention` og angi følgende verdier (dette er eksempler – kan byttes ut med dine egne):

**Value** – La stå tom.
**PrefixText** – Sett til `GRP_` (eller annen tekst du vil bruke som prefiks).
**SuffixText** – La stå tom, eller sett teksten som skal stå etter tittelen.
**PrefixUseAttribute** og **SuffixUseAttribute** – Sett til `No`.
**PrefixAttribute** og **SuffixAttribute** – La stå tom. Attributtene brukes ikke, se [Attributter fra brukerens profil](#attributter-fra-brukerens-profil).

For alle andre felt: IKKE endre verdiene.

![Naming convention configuration screenshot](./Images/GlobalNamingConventionSetting.png)

_Merk – Skjermbildet viser `Department` som suffiksattributt. Det gir ikke noe suffiks i dag._

3. Lagre listeelementet.

En global navnekonvensjon er nå konfigurert. Når et område bestilles, skal det se slik ut:

`GRP_Space Title` f.eks. `GRP_My New Site`

Test navnekonvensjonen ved å opprette en ny bestilling.

---

### Navnekonvensjon per områdetype

Navnekonvensjoner per områdetype lar deg sette egne regler for hver type område en bruker kan bestille: Team Site, Office 365 Group, Microsoft Teams Team, Communication Site, Hub Site og Viva Engage Community. Typene vises på «Velg mal»-skjermen i Bestillingsportalen-webdelen eller Teams-appen.

- Når `UseNamingConventions` er `true`, **overstyrer** typens navnekonvensjon den globale. Prefikset og suffikset havner i visningsnavnet, aliaset og URL-en.
- Når `UseNamingConventions` er `false`, havner typens prefiks og suffiks bare i aliaset og URL-en. Viva Engage-fellesskap får dem også i visningsnavnet.

I dette eksemplet setter vi en egen navnekonvensjon på Communication Sites.

For å sette en **navnekonvensjon for en områdetype**, følg stegene nedenfor:

1. Gå til `Provisioning Types`-listen i SharePoint-området.
2. Rediger ett av listeelementene. Her velger vi `Communication Site`.
3. Konfigurer verdiene som følger:

**Prefix Text** – Sett til `COMM_` (eller annen tekst).
**Suffix Text** – La stå tom, eller sett teksten som skal stå etter tittelen.
**Prefix Use Attribute** og **Suffix Use Attribute** – `No`.
**Prefix Attribute** og **Suffix Attribute** – La stå tom.

4. Lagre listeelementet.

![Space type naming convention screenshot](./Images/SpaceTypeNamingConvention.png)

En navnekonvensjon for områdetype er nå konfigurert for Communication Site. Når en bruker velger Communication Site og skriver tittelen `My New Communication Site`, blir navnene slik:

| `UseNamingConventions` | Visningsnavn                     | Alias og siste del av URL-en   |
| ---------------------- | -------------------------------- | ------------------------------ |
| `true`                 | `COMM_My New Communication Site` | `COMM_MyNewCommunicationSite`  |
| `false`                | `My New Communication Site`      | `COMM_MyNewCommunicationSite`  |

Test navnekonvensjonen ved å opprette en ny bestilling og velge `Communication Site` på «Velg mal»-skjermen.

---

### Navnekonvensjon for Teams-maler

Navnekonvensjoner for Teams-maler lar deg sette egne regler for team som opprettes fra en bestemt mal. De brukes bare når `UseNamingConventions` er `true`. Da **overstyrer** malens navnekonvensjon både typens og den globale.

Brukeren velger malen i feltet **Teams mal** i skjemaet. Feltet er skjult som standard. Slå på **Vis Teams mal-felt** (`showTeamTemplateField`) i egenskapene til webdelen for å vise det. Uten valgt mal får bestillingen standardmalen, som ikke har noen navnekonvensjon.

For mer detaljer om hvordan du oppretter maler for bruk med Bestillingsportalen, se [Teams Templates](./Teams-templates.md).

I dette eksemplet setter vi en navnekonvensjon på en av Microsofts innebygde maler. Du kan også definere egne maler og sette navnekonvensjoner på disse.

For å sette en **navnekonvensjon for en Teams-mal**, følg stegene nedenfor:

1. Gå til `Teams Templates`-listen i SharePoint-området.
2. Rediger ett av listeelementene. Her velger vi `Manage a Project`.
3. Konfigurer verdiene som følger:

**Prefix Text** – Sett til `DEPT_` (eller annen tekst).
**Suffix Text** – La stå tom, eller sett teksten som skal stå etter tittelen.
**Prefix Use Attribute** og **Suffix Use Attribute** – `No`.
**Prefix Attribute** og **Suffix Attribute** – La stå tom.

4. Lagre listeelementet.

![Teams template naming convention screenshot](./Images/TeamsTemplateNamingConvention.png)

En navnekonvensjon er nå konfigurert for den valgte malen. Når et team bestilles fra malen `Manage a Project`, skal navnet se slik ut:

`DEPT_Team Name` f.eks. `DEPT_My Project Team`

Test navnekonvensjonen ved å opprette en ny bestilling. Slå på Teams for området, og velg malen `Manage a Project` i feltet Teams mal.

_Merk – Hvis du ønsker å definere en mal uten innhold, oppdater verdien på `Template Id` til `standard`._
