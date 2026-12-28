# Design: fjerne gjester fra et område

Status: **godkjent 22.12.2026. Alle tre valgene er med i samme leveranse.** Gjelder [#67](https://github.com/Puzzlepart/bestillingsportalen/issues/67).

Oppdatert etter at løsningen ble bygd, og etter sluttkontrollen: teksten beskriver det som er bygd. Prøvene i tenant gjenstår.

## Hensikt

Eiere kan invitere gjester med webdelen Gjesteinvitasjon, men har ikke noe samlet sted å se hvem som har tilgang, eller å fjerne dem. Eieren skal gjøre begge deler samme sted.

**Mål**

- Eieren ser gjestene på området, også de som ikke er invitert via webdelen.
- Eieren velger hvor mye som skal fjernes: én gruppe, hele området, eller hele virksomheten med kontoen.
- Det er sporbart hvem som fjernet hvem, når, og om det lyktes.
- Virksomheten kan slå funksjonen av og på.

**Ikke med**

- Siste innlogging. Egen sak på backloggen.
- Varsel til gjesten eller den som inviterte.
- Automatisk fjerning, utløpsdato og periodisk gjennomgang.

**Dette må ikke skje**

- Eieren får beskjed om at gjesten er fjernet, mens gjesten fortsatt har tilgang vi kunne ha oppdaget.
- Fjerning fra ett område tar fra gjesten tilgang de trenger på et annet.
- En bruker kan fjerne noen fra et område brukeren ikke eier.

## Tre valg

| Valg | Hva skjer | Status på mekanismene |
|---|---|---|
| 1. Fjern fra en gruppe | Gjesten tas ut av valgt SharePoint-gruppe, samarbeidspart eller Microsoft 365-gruppen på området. Annen tilgang beholdes. | Finnes. Samme tilganger som dagens invitasjon bruker. |
| 2. Fjern fra området | Alle grupper, direkte tillatelser og delinger til personen på området. | Finnes, men personlige delingslenker må prøves i en tenant. |
| 3. Fjern fra virksomheten | Som valg 2 på alle kjente områder, og kontoen slettes. Er ikke alle vilkårene oppfylt, skjer bare valg 2. | Finnes. Oversikten over områder blir ikke komplett. |

## Fjerne fra gruppe eller område (valg 1 og 2)

### Det eieren ser

Webdelen får visningen «Gjester med tilgang». Bare eiere ser den. Den vises ikke på underområder, fordi brukere og grupper hører til hele områdesamlingen.

| Navn | Selskap | Tilgang via | Invitert | Invitert av | |
|---|---|---|---|---|---|
| Kari Nilsen | Firma AS | Ekstern leverandør | 12.03.2026 | Ola Hansen | Fjern |
| Per Berg | – | Microsoft 365-gruppe, delt innhold eller tidligere tilgang | – | – | Fjern |
| Liv Dahl | Firma AS | Microsoft 365-gruppen | 03.04.2026 | Ola Hansen | Fjern |

- Listen bygger på brukerlisten på området. `Guest Requests` fyller på firma, «Invitert» og «Invitert av», fra den nyeste forespørselen med status `Invited`. Uten forespørsel vises «–». Inviterte gjester som ikke står i brukerlisten ennå, kommer også fra `Guest Requests`.
- «Microsoft 365-gruppen» vises når gjesten er invitert til gruppen med webdelen. Webdelen kan ikke lese medlemmene i gruppen uten en ny Graph-tillatelse.
- Gjester som står i brukerlisten på området, men ikke i en gruppe vi finner, vises med «Delt innhold eller tidligere tilgang». På områder med Microsoft 365-gruppe er teksten «Microsoft 365-gruppe, delt innhold eller tidligere tilgang». De kan også fjernes. Webdelen søker ikke gjennom alle filer og mapper, fordi det er tregt på store områder.
- Listen bygger bare på elementer som sist er endret av en annen enn den som opprettet dem, eller som brukeren selv har opprettet. Alle som kan bestille, kan skrive i begge listene, så et element er ikke til å stole på før Logic Appen har behandlet det.
- **Fjern** åpner en dialog med valgene. Adressen til gjesten står under tittelen, også ved **Prøv igjen**:
  - **Fra gruppen …** Eieren velger gruppen når gjesten er i flere. Dialogen viser hvilke andre grupper gjesten fortsatt er i. Er det bare én, anbefaler dialogen å fjerne fra området.
  - **Fra hele området** «Kari fjernes fra alle grupper på området og mister tilgang til filer og mapper som er delt direkte. Delingslenker kan fortsatt virke. Slett lenken på filen hvis innholdet er følsomt. Kontoen slettes ikke.» Setningene om delingslenker står til prøven i tenant er gjort.
  - **Fra hele virksomheten** vises bare når `EnableGuestAccountDeletion` er på.
- Raden viser deretter «Fjernes …», og så resultatet. Behandlingen skjer i bakgrunnen og kan ta noen minutter. Dialogen sier det.
- Ved delvis resultat vises hva som gjenstår, og knappen **Prøv igjen**. Knappen vises ikke når bare en administrator kan gjøre resten.
- Får fjerningen ikke svar innen en time, regnes den som mislykket, og eieren kan prøve igjen.
- Er gjesten borte fra området, men fjerningen ikke fullført, blir raden stående i 30 dager med «Se resultatet». Det samme står på gjester vi bare kjenner fra invitasjonen, når de er delvis fjernet fra området.
- «Fjernede gjester» viser tidligere fjerninger på området. Dette er loggen i prosjektet.

### Hva som fjernes

**Valg 1** fjerner medlemskapet i gruppen og leser det tilbake. Resultatet er `Removed` når gjesten er ute av den gruppen, med en merknad om grupper gjesten fortsatt er i. Den felles gjestegruppen røres ikke. Bare grupper på området kan velges, aldri gruppene SharePoint selv lager for delingslenker.

**Valg 2** fjerner:

1. Medlemskap i områdets Microsoft 365-gruppe, når området har en.
2. Brukeren på området: først gruppene for delingslenker, så brukeren med alle SharePoint-grupper og direkte tillatelser.
3. Medlemskap i den felles gjestegruppen (`guestEntraGroup`), men **bare når gjesten ikke har andre kjente områder**.

Etterpå leser runbooken tilgangen på nytt. Status blir `Removed` bare når kontrollen er ren.

**Den felles gjestegruppen** gir gjerne tilgang til et fellesområde som gjestene trenger så lenge de er med i minst ett prosjekt. Runbooken leter derfor etter andre områder to steder:

- områdene i `Guest Requests` der gjesten har status `Invited`, eller `Failed` med ID-en til gjesten; tilgangen sjekkes på området, ikke bare i listen
- andre Microsoft 365-grupper gjesten er medlem av, også via en annen gruppe
- invitasjoner under behandling (`Pending`) til dette området eller et annet, når de er yngre enn et døgn
- invitasjoner som er kommet mens fjerningen pågikk; `Guest Requests` leses på nytt etter fjerningen

Finnes minst ett, beholdes medlemskapet. Det beholdes også når et område eller gruppene ikke kan leses, og når noe av tilgangen til området ikke er fjernet. Årsaken står i resultatet.

Den felles gjestegruppen telles ikke som et annet område, selv om den er en Microsoft 365-gruppe.

Har gjestegruppen selv tilgang til området, har gjesten fortsatt den tilgangen når medlemskapet beholdes. Det er tilsiktet: status blir `Removed`, med merknaden «Gjesten har fortsatt fellestilgang via {gruppe}, fordi …».

Er gjesten i gjestegruppen bare via en annen gruppe, må en administrator rydde. **Prøv igjen** vises ikke.

Er gjestegruppen områdets egen Microsoft 365-gruppe, fjernes gjesten fra den. Det er det eieren ba om på det området.

### Kjente begrensninger

- Er området delt med «Alle», kan gjesten fortsatt ha tilgang. Resultatet sier fra, men status er uendret. «Alle unntatt eksterne» omfatter ikke gjester.
- «Alle med lenken»-lenker er ikke knyttet til en person og blir ikke stoppet.
- Tilgang via en annen Entra-gruppe som er gitt tilgang til området, blir ikke fjernet. Status blir `PartiallyRemoved` med navnet på gruppen. **Prøv igjen** vises ikke når en administrator må rydde i gruppen. Eier eieren gruppen selv, sier resultatet at eieren kan fjerne gjesten der.
- Delte kanaler i Teams har egne medlemmer og dekkes ikke.
- Tilgang til et annet område som er gitt utenom webdelen, og uten Microsoft 365-gruppe, blir ikke oppdaget.
- Underområder støttes ikke. Runbooken avviser dem, og webdelen viser ikke gjestene der.
- En gjest med nytt brukernavn, der e-postadressen på området heller ikke stemmer, blir ikke funnet på området. Stemmer e-postadressen, blir resultatet `PartiallyRemoved`, og en administrator må kontrollere brukeren.

### Komponenter

| Del | Endring |
|---|---|
| Webdel `InviteGuests` | Ny visning, dialog og historikk. Ny egenskap for å skjule funksjonen. |
| Liste `Guest Removals` | Ny liste på bestillingsområdet: gjest, område, omfang (`SPGroup`, `M365Group`, `Site`, `Account`), gruppe, status, resultat og feil. De som har Bidra på `Guest Requests`, kan legge til og lese elementer, men ikke endre eller slette dem. Versjonering er på. |
| Logic App `ProcessGuestRemoval` | Ny. Leser nye elementer, starter runbooken og oppdaterer status. |
| Runbook `RemoveGuestFromSite` | Ny. Kontrollerer forespørselen, fjerner tilgangen og leser den tilbake. |
| `deploy.ps1`, `Test-Installation.ps1` | Oppretter og kontrollerer det nye, også med `-Upgrade`. |
| Tester og dokumentasjon | Statiske scenariotester som for `AddGuestToSite`, brukerveiledning, teknisk referanse, datalagre, sikkerhet, oppgradering og endringslogg. |

Statuser: `Pending`, `Removed`, `PartiallyRemoved`, `Failed`. **Prøv igjen** lager et nytt element; det gamle blir stående som logg. En fjerning som alt er utført, gir `Removed`, ikke feil.

### Kontroll på serversiden

Runbooken stoler ikke på elementet. Den gjentar kontrollene fra `AddGuestToSite` og avviser forespørselen når ett av disse punktene ikke stemmer:

- Elementet er uendret, og den som opprettet det (`Author`), eier området.
- Området er ikke bestillingsområdet, OneDrive, administrasjonssenteret, en app-katalog eller et underområde.
- Personen er gjest i Entra ID (`userType` = `Guest`). Interne brukere kan aldri fjernes.
- Tittelen på elementet er en adresse til gjesten: e-post, andre e-postadresser, UPN eller adressen UPN-en er laget av. Et alias godtas når en invitasjon Logic Appen har behandlet, kobler det til kontoen. Ellers kunne en som ikke eier området, lure eieren til å fjerne en annen med et forfalsket element.
- Funksjonen er slått på for virksomheten. Sletting av kontoen krever at begge innstillingene er på.

Meldingen navngir alltid kontoen.

Er kontoen borte fra Entra ID, fjerner runbooken ingenting. Den svarer `Removed` med «Kontoen finnes ikke lenger i Entra ID.» når området heller ikke kjenner gjesten og ingen annen konto har adressen, og ellers `PartiallyRemoved`.

En runbook må være én selvstendig fil. Eierkontrollen ligger derfor i begge, og en test stopper bygget når funksjonene ikke er like.

### Av og på

| Nivå | Innstilling | Standard |
|---|---|---|
| Virksomhet | `EnableGuestRemoval` i `Provisioning Request Settings` | `false` |
| Område | Egenskapen «Vis gjester med tilgang» i webdelen | På |

Innstillingen for virksomheten bestemmer, og runbooken håndhever den. Egenskapen på området kan bare skjule funksjonen. Når virksomheten slår den på, virker den derfor på eksisterende sider uten at noen redigerer dem.

### Logg

`Guest Removals` er loggen. Den er synlig for interne som kan lese listen i dag, og for eieren i webdelen. Brukerne har tillatelsesnivået «Legg til uten å endre» (Lese pluss Legg til elementer), så den som fjerner en gjest, kan ikke endre loggen. Medlemmer og eiere av bestillingsområdet kan fortsatt endre listen. Ingen automatisk sletting i første versjon. Den skjulte aktivitetsloggen i Samarbeidsparter brukes ikke, fordi feil der ignoreres.

## Fjerne fra virksomheten og slette kontoen (valg 3)

Egen innstilling: `EnableGuestAccountDeletion`, standard `false`. Den virker bare når `EnableGuestRemoval` også er på.

**Hvem kan slette:** Eieren må eie alle kjente områder gjesten har tilgang til. Ellers slettes ikke kontoen, og eieren blir bedt om å kontakte administrator.

**Slik foregår det**

1. Dialogen viser de andre områdene fra `Guest Requests` og advarer om at gjesten mister tilgangen der. Den sier «kjente områder», at kontoen kan gjenopprettes av en administrator i 30 dager, og at annen bruk av kontoen også stopper.
2. Runbooken gjør den endelige kontrollen, fordi webdelen ikke ser alt. Kontoen slettes bare når alle punktene stemmer:
   - Den som ba om det, eier alle kjente områder. Kan et område ikke leses, regnes det som ikke eid.
   - Eieren eier alle Microsoft 365-gruppene gjesten er medlem av, eller områdene de tilhører.
   - Gjesten er ikke medlem av andre Entra-grupper enn den felles gjestegruppen. Medlemskap via en annen gruppe teller (`transitiveMemberOf`), så en dynamisk gruppe med alle gjester stopper slettingen.
   - Ingen invitasjon til gjesten er under behandling.
   - Ingen annen gjestebruker på områdene har samme e-postadresse.
   - Kontoen ble opprettet av Bestillingsportalen. En forespørsel viser det når alt dette stemmer:
     - Status er `Invited`, og `GuestId` er ID-en til gjesten.
     - `InviteRedeemUrl` har en verdi. Fantes gjesten fra før, er feltet tomt.
     - Forespørselen er sist endret av en annen enn den som opprettet den. Bestilleren kan endre sine egne forespørsler, så `InviteRedeemUrl` er ikke nok alene.
     - Kontoen ble opprettet etter forespørselen, og innen ett døgn.
3. Er kontrollen ren, fjernes gjesten fra alle kjente områder og grupper, og tilgangen leses tilbake. Bare når ingenting er igjen, sletter Logic Appen kontoen. Den identiteten har alt `User.ReadWrite.All`; runbooken trenger ikke ny tillatelse for å slette.
4. Er kontrollen ikke ren, fjernes gjesten bare fra området eieren står på. Status blir `PartiallyRemoved`. Resultatet sier hvorfor kontoen ikke ble slettet, og henviser til administrator.

Gjesten fjernes fra områdene i `Guest Requests` og fra Microsoft 365-gruppene før kontoen slettes. Ellers kan en ny konto med samme navn få feil ID på områder som husker den gamle.

**Begrensninger:** Dette blir ikke oppdaget:

- SharePoint-områder uten Microsoft 365-gruppe, der gjesten er lagt til utenom Bestillingsportalen
- delingslenker på områder med Microsoft 365-gruppe som ikke står i `Guest Requests`
- grupper gjesten eier uten å være medlem
- et område som en bestiller har skjult ved å endre sin egen forespørsel
- apper der kontoen er i bruk uten gruppemedlemskap

Gjesten kan også bli stående i brukerlisten på et område eieren ikke eier, når gjesten ikke har noen tilgang der.

Kravet om at Bestillingsportalen opprettet kontoen, gjør risikoen mindre, men fjerner den ikke.

## Fremgangsmåter

1. **Egen liste, Logic App og runbook (foreslått).** Mer å installere, men fjerning kan aldri forveksles med invitasjon, og hver del kan testes for seg.
2. **Gjenbruke `Guest Requests` med en type-kolonne.** Færre deler. Men dagens Logic App behandler alle nye elementer med status `Pending` som invitasjoner. Etter en delvis oppgradering kan en fjerning ende som en invitasjon.
3. **Fjerne direkte fra webdelen med eierens tilgang.** Raskest for eieren. Men Microsoft 365-gruppen og den felles gjestegruppen krever brede delegerte Graph-tillatelser som deles av alle SPFx-løsninger i tenanten.

## Må prøves i en tenant før bygging

Prøvene er ikke gjort ennå. Løsningen er bygd uten svarene, og de må finnes før en virksomhet slår på funksjonen. `Source/Diagnostics/Test-GuestRemoval.ps1` gjør prøvene. Runbooken tar allerede gjesten ut av gruppene for delingslenker, men det er ikke bekreftet at lenkene slutter å virke.

1. Stopper fjerning av brukeren fra området også personlige delingslenker til filer og mapper? Prøv både en lenke gjesten har åpnet, og en som er sendt, men ikke åpnet. Hvis ikke, må runbooken fjerne dem hver for seg.
2. Hvilke gjester i Microsoft 365-gruppen står i brukerlisten på området? Webdelen bruker den listen og `Guest Requests`, og ber ikke om ny Graph-tillatelse. En gjest som er lagt til i Teams og aldri har åpnet området, kan derfor mangle til de åpner det.

Logic Appen leser hvilke grupper gjesten er medlem av, også via andre grupper, og sender dem til runbooken. Den har alt `Directory.Read.All`.

## Tester som må bestå i tenant

- Gjest i to grupper på området: fjernes fra den ene og beholder den andre.
- Gjest i to områder: fjernes fra det ene, beholder det andre og den felles gjestegruppen.
- Gjest i ett område: mister også den felles gjestegruppen.
- Gjest med direkte delt fil: får ikke åpnet filen etterpå.
- Gjest lagt til i Teams, ikke via webdelen, som har åpnet området: vises og kan fjernes.
- Ikke-eier som legger et element rett i listen: avvises.
- Forespørsel om en intern bruker: avvises.
- Gjest som fjernes og inviteres på nytt: får tilgang igjen.
- Funksjonen slått av: vises ikke, og runbooken avviser forespørselen.

## Rekkefølge

1. Prøvene i tenant.
2. Runbook med kontroller og scenariotester.
3. Liste, Logic App, innstilling og installasjon.
4. Visningen i webdelen.
5. Dokumentasjon og test i tenant.
6. Valg 3 leveres sammen med resten, avslått som standard.

Blir tiden knapp, utsettes dette først: visningen «Fjernede gjester» (loggen finnes i listen), deretter egenskapen per område. Eierkontrollen, vernet av den felles gjestegruppen og kontrollen etter fjerning utsettes ikke.
