# Teams Templates

Bestillingsportalen støtter opprettelse av Teams basert på maler definert i Teams Admin Center. Admin Center-maler driver den innebygde «out of the box» Teams Templates-funksjonaliteten.

I tillegg til Admin Center-baserte maler støtter Bestillingsportalen «kloning» av Teams ved å definere disse som en mal.

Du kan også opprette egne navnekonvensjoner for Teams-maler – følg [Navnekonvensjoner](./Naming-conventions.md)-dokumentasjonen for hvordan du konfigurerer dette.

Teams-innstillingene for nye team, for eksempel om medlemmer kan opprette kanaler, settes med innstillingen `DefaultTeamSettings`. Den gjelder alle team, også team uten mal. Se [Teams-innstillinger for nye team](#teams-innstillinger-for-nye-team-defaultteamsettings).

Les videre for mer informasjon om hvordan du kan konfigurere funksjonaliteten.

**_Maler opprettet i Admin Center kan ta opptil 24 timer før de er fullt tilgjengelige i Microsoft Graph. Vent derfor før du bruker dem._**

***

**VIKTIG – Graph API-endepunkter som brukes:**

Opprettelse av Teams fra Admin Center-maler bruker beta-endepunktet i Graph API. En gruppe opprettes først med v1.0-endepunktet, og deretter legges et team til fra den valgte malen. Se [Graph API Reference – Create team](https://learn.microsoft.com/en-us/graph/api/team-post?view=graph-rest-beta&tabs=http) (eksempel 4).

Kloning av Teams bruker v1.0-endepunktene.

***

**Teams Templates-listen**

`Teams Templates`-listen (som finnes i SharePoint-området bak Bestillingsportalen) definerer settet med maler brukere kan velge blant når de bestiller et Team fra en mal.

Listen er tom etter installasjonen. Logic Appen `GetTeamsTemplates` fyller den med malene som finnes i Microsoft Graph. Kjør den etter installasjonen, som beskrevet i [Konfigurasjonsveiledningen, Steg 3](./Configuration-guide.md#steg-3-kjørekonfigurere-støttende-logic-apps). Ellers er listen tom til den første ukentlige kjøringen.

Ved hver kjøring gjør `GetTeamsTemplates` dette med listen:

* Maler som finnes i Graph, men ikke i listen, legges til med `Admin Center Template` = Ja.
* Rader for maler som finnes i Graph, får `Title` og `Description` fra Graph. `Prefix Text`, `Suffix Text` og de andre kolonnene endres ikke.
* Rader med `Admin Center Template` = Ja slettes når `Template Id` ikke lenger finnes i Graph.
* Rader med `Admin Center Template` = Nei eller tom slettes aldri. Det gjelder blant annet rader for [kloning](#kloning-av-teams).
* Ingen rader slettes når Graph ikke returnerer noen maler, eller bare den første siden av dem.

Du kan slette listeelementer for maler du ikke trenger. Logic App-en vil imidlertid legge dem til igjen ved neste kjøring, så du kan ønske å deaktivere Logic App-en når malene du trenger er i listen.

`Teams Templates`-listen inneholder følgende felt:

* **Title** – Tittel på malen
* **Description** – Beskrivelse av malen
* **Template id** – ID til malen
* **Admin Center Template** – Identifiserer om malen er opprettet i Admin Center
* **Prefix Attribute** – Brukes ikke, se [Attributter fra brukerens profil](./Naming-conventions.md#attributter-fra-brukerens-profil)
* **Suffix Attribute** – Brukes ikke
* **Prefix Text** – Prefiks-tekst som legges til foran navnet på team opprettet fra denne malen, når `UseNamingConventions` er `true`
* **Suffix Text** – Suffiks-tekst som legges til etter navnet på team opprettet fra denne malen, når `UseNamingConventions` er `true`
* **Prefix Use Attribute** – Brukes ikke
* **Suffix Use Attribute** – Brukes ikke

Se stegene nedenfor for hvordan du definerer dine egne maler.

## Admin Center-maler

Som beskrevet i [Konfigurasjonsveiledningen, Steg 3](./Configuration-guide.md#steg-3-kjørekonfigurere-støttende-logic-apps) henter en Logic App kalt `GetTeamsTemplates` maler definert i Admin Center. Denne bruker Graph API – nærmere bestemt beta-endepunktet: https://learn.microsoft.com/en-us/graph/api/teamwork-list-teamtemplates?view=graph-rest-beta&tabs=http.

Dette API-et er foreløpig kun tilgjengelig på beta-endepunktet og er ennå ikke gjort tilgjengelig på v1.0. Sjekk [Graph API-referansen](https://learn.microsoft.com/en-us/graph/api/teamwork-list-teamtemplates?view=graph-rest-beta) for siste status.

**Kun en-US-lokale maler hentes for øyeblikket. Støtte for lokaliserte maler kan bli lagt til i en fremtidig utgivelse.**

### Steg 1: Definer malen i Admin Center

1. Gå til Teams Admin Center.
2. Velg `Team templates` fra venstre meny (under `Teams`).
3. Klikk `+Add` for å opprette en ny mal.
4. Velg om du vil lage en helt ny mal, bruke et eksisterende team eller starte med en eksisterende mal.
5. Fyll ut detaljene og klikk `Next` (**_Merk – kun engelsk (USA) støttes for øyeblikket i Bestillingsportalen_**)

![Creating a template in the Admin Center](https://github.com/OfficeDev/microsoft-teams-apps-requestateam/wiki/Images/template1.png)

6. Opprett kanaler og konfigurer apper for malen, og klikk `Submit`.

![Adding channels and apps to an Admin Center template](https://github.com/OfficeDev/microsoft-teams-apps-requestateam/wiki/Images/template2.png)

7. Når opprettet, klikk på malen og kopier `Template ID`-verdien.

![Copying the template id](https://github.com/OfficeDev/microsoft-teams-apps-requestateam/wiki/Images/template3.png)

### Steg 2: Kjør `GetTeamsTemplates` Logic App

Logic App-en er konfigurert til å kjøre ukentlig – dette kan endres etter behov. Merk at nye maler lagt til i Admin Center automatisk blir lagt til i SharePoint-listen `Teams Templates` når Logic App-en kjører.

Malene er dermed tilgjengelige i Bestillingsportalen webdel eller Teams app for valg. Hvis du har maler du ikke ønsker å vise, deaktiver Logic App-en etter at du har kjørt den.

**_Merk – Når stegene over er fullført, VENT 24 timer før du kjører Logic App-en. Det kan ta opptil 24 timer før malen kan hentes av Logic App-en._**

1. Gå til Azure Portal.
2. Finn ressursgruppen du opprettet for Bestillingsportalen.
3. Finn Logic App-en `GetTeamsTemplates`.
4. Klikk `Run Trigger > Run`.
5. Sjekk at statusen på Logic App-en viser `succeeded`.
6. Åpne listen `Teams Templates`.
7. Verifiser at malen er opprettet som et listeelement.

![GetTeamsTemplates logic app screenshot](./Images/GetTeamsTemplatesLA.png)

Malen er nå klar til bruk – sørg for å oppfriske/laste inn Bestillingsportalen webdel eller Teams app på nytt hvis du har den åpen. Når en bruker bestiller et team fra den nye malen, vil det opprettes med det forhåndsdefinerte innholdet du konfigurerte i Admin Center.

**_Merk – Endringer i maler i Admin Center vil ikke endre Teams som tidligere er opprettet fra malen._**

## Kloning av Teams

I tillegg til opprettelse fra Admin Center-maler støtter Bestillingsportalen kloning av eksisterende Teams.

Kloning bruker v1.0 av Microsoft Graph – nærmere bestemt [Clone a team](https://learn.microsoft.com/en-us/graph/api/team-clone?view=graph-rest-1.0&tabs=http). Kloning kan være å foretrekke i et produksjonsmiljø.

Når et team klones, får det ny tittel, beskrivelse osv. som brukeren angir i bestillingen. Alle opprinnelige eiere og medlemmer av kildeteamet fjernes og erstattes med de brukeren har bestilt.

Dette alternativet gir ekstra funksjonalitet sammenlignet med Admin Center-maler, blant annet muligheten til å klone faner og kanaler.

For å bruke denne funksjonaliteten, følg stegene nedenfor.

### Steg 1: Opprett et team som skal brukes som mal

1. Opprett et team med den innebygde funksjonaliteten i Microsoft Teams.
2. Populer teamet slik du ønsker – kanaler, apper, faner osv. (Dette er innholdet som klones og settes opp som nytt team.)
2. Kopier Group Id for teamet. Du finner Group Id i URL-en som genereres når du klikker `Get link to team`.

### Steg 2: Legg malen til i Bestillingsportalen sin Teams Templates-liste

1. Gå til SharePoint-området bak Bestillingsportalen.
2. Åpne `Teams Templates`-listen.
3. Opprett et nytt listeelement med følgende verdier:

* Title – Tittel på malen (dette er det brukerne ser når de velger fra listen over maler)
* Description – Beskrivelse av malen
* Template Id – Lim inn Group Id du kopierte tidligere
* Admin Center Template – No

Webdelen sender `Template Id` med bestillingen. Når malen ikke er Standard, kloner provisjoneringen teamet med denne ID-en.

> [!NOTE]
> Fra 1.3.0 slår `ProcessProvisionRequest` opp malen i `Teams Templates` (steget `Resolve_Teams_template`). Bestillingen viser til malen med `Template Id`. Teamet som klones, er alltid `Template Id` fra raden i listen, ikke verdien på bestillingen. Er `Admin Center Template` satt til `Yes`, opprettes teamet fra Admin Center-malen i `Template Id`. Står malen ikke i listen, får bestillingen status `Space Creation Failed`. Sluttbrukere skal bare ha lesetilgang til `Teams Templates`, fordi listen bestemmer hvilke team som kan klones (sikkerhetsmeldingen GHSA-hqv3-3828-74v5).

![Creating template for cloning team screenshot](./Images/CloneTeamsTemplate.png)

Malen er nå klar til bruk. Når en bruker sender inn en bestilling som godkjennes, vil teamet klones og settes opp som et nytt team.

## Teams-innstillinger for nye team (`DefaultTeamSettings`)

Innstillingen `DefaultTeamSettings` i `Provisioning Request Settings` bestemmer Teams-innstillingene for team som Bestillingsportalen oppretter. Det gjelder blant annet hva medlemmer og gjester kan gjøre med kanaler, faner og apper, hva som er lov i meldinger, og om Giphy og memes er på. Innstillingen er valgfri og gjelder alle områdetyper som blir team. Den kan ikke settes per type.

**Tom verdi** gir samme oppførsel som før innstillingen fantes:

- Team uten mal får det innebygde oppsettet: Giphy med strengt filter, medlemmer kan opprette og endre kanaler, og brukerne kan redigere og slette egne meldinger. Resten får standardverdiene i Teams.
- Team fra mal eller kloning får innstillingene fra malen eller kildeteamet.

**Med en verdi** gjelder dette:

- Verdien er JSON med ett eller flere av objektene `memberSettings`, `guestSettings`, `messagingSettings` og `funSettings`. Navnene må skrives med nøyaktig disse store og små bokstavene. Objektene har samme form som i [team-ressursen i Microsoft Graph](https://learn.microsoft.com/en-us/graph/api/resources/team). Andre nøkler ignoreres, så innstillingen kan ikke endre navn eller synlighet på team.
- Team uten mal får verdien i stedet for det innebygde oppsettet. Det som ikke står i verdien, får standardverdien i Teams, ikke verdien fra det innebygde oppsettet.
- Team fra mal eller kloning opprettes fra malen som før. Etterpå skrives innstillingene i verdien over. Det som ikke står i verdien, beholdes fra malen.

Eksempel: medlemmer kan ikke opprette, endre eller slette kanaler, faner, apper eller koblinger, gjester kan ikke opprette eller slette kanaler, og Giphy har moderat filter:

```json
{
  "memberSettings": {
    "allowCreateUpdateChannels": false,
    "allowDeleteChannels": false,
    "allowAddRemoveApps": false,
    "allowCreateUpdateRemoveTabs": false,
    "allowCreateUpdateRemoveConnectors": false
  },
  "guestSettings": {
    "allowCreateUpdateChannels": false,
    "allowDeleteChannels": false
  },
  "messagingSettings": {
    "allowUserEditMessages": true,
    "allowUserDeleteMessages": true,
    "allowOwnerDeleteMessages": true,
    "allowTeamMentions": true,
    "allowChannelMentions": true
  },
  "funSettings": {
    "allowGiphy": true,
    "giphyContentRating": "moderate",
    "allowStickersAndMemes": true,
    "allowCustomMemes": true
  }
}
```

Verdien kan stå på flere linjer i listeelementet.

**Feil i verdien:**

- `ProcessProvisionRequest` kontrollerer verdien før noe opprettes, i steget `Validate_DefaultTeamSettings`.
- Er verdien ikke gyldig JSON, eller er et av objektene en tekst, stopper bestillingen. Den får status «Space Creation Failed» med årsaken «Invalid DefaultTeamSettings in Provisioning Request Settings».
- Er et av objektene et tall eller en liste, avviser Graph verdien først etter at gruppen er opprettet.
- Bestillinger som ikke blir team, påvirkes ikke.
- `Test-Installation.ps1` kontrollerer verdien og melder fra om ugyldig JSON, objekter som ikke er JSON-objekter, nøkler som ignoreres og feil store og små bokstaver.

**Tillatelser:**

- Team uten mal settes opp med samme kall som før, `PUT /groups/{id}/team`.
- Team fra mal eller kloning oppdateres med `PATCH /teams/{id}`.
- Begge kallene bruker den administrerte identiteten og tillatelsene den har fra før.

**Team som finnes fra før** endres ikke. Innstillingen gjelder bare team som opprettes etter at den er satt.
