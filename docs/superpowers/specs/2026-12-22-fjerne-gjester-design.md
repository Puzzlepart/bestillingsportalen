# Design: fjerne gjester fra et område

Status: **utkast, ikke godkjent**. Gjelder [#67](https://github.com/Puzzlepart/bestillingsportalen/issues/67).

## Hensikt

Eiere kan invitere gjester med webdelen Gjesteinvitasjon, men har ikke noe samlet sted å se hvem som har tilgang, eller å fjerne dem. Eieren skal gjøre begge deler samme sted.

**Mål**

- Eieren ser gjestene på området, også de som ikke er invitert via webdelen.
- Eieren kan fjerne en gjest fra hele området med én handling.
- Det er sporbart hvem som fjernet hvem, når, og om det lyktes.
- Virksomheten kan slå funksjonen av og på.

**Ikke med i trinn 1**

- Sletting av gjestekontoen. Se [Trinn 2](#trinn-2-slette-gjestekontoen).
- Siste innlogging. Egen sak på backloggen.
- Varsel til gjesten eller den som inviterte.
- Automatisk fjerning, utløpsdato og periodisk gjennomgang.

**Dette må ikke skje**

- Eieren får beskjed om at gjesten er fjernet, mens gjesten fortsatt har tilgang vi kunne ha oppdaget.
- Fjerning fra ett område tar fra gjesten tilgang de trenger på et annet.
- En bruker kan fjerne noen fra et område brukeren ikke eier.

## Trinn 1: fjerne fra området

### Det eieren ser

Webdelen får visningen «Gjester med tilgang». Bare eiere ser den.

| Navn | Firma | Tilgang via | Invitert | Invitert av | |
|---|---|---|---|---|---|
| Kari Nilsen | Firma AS | Ekstern leverandør | 12.03.2026 | Ola Hansen | Fjern |
| Per Berg | – | Medlem av teamet | – | – | Fjern |

- Listen bygger på faktisk tilgang på området. `Guest Requests` brukes bare til å fylle på firma, «Invitert» og «Invitert av», fra den nyeste forespørselen med status `Invited`. Uten forespørsel vises «–».
- Gjester som står i brukerlisten på området, men ikke i en gruppe vi finner, vises med «Delt innhold eller tidligere tilgang». De kan også fjernes. Webdelen søker ikke gjennom alle filer og mapper, fordi det er tregt på store områder.
- **Fjern** åpner en dialog: «Fjerne Kari Nilsen fra {område}? Kari fjernes fra alle grupper på området og mister tilgang til filer og mapper som er delt direkte. Kontoen slettes ikke.» Knapper: **Fjern fra området** og **Avbryt**.
- Raden viser deretter «Fjernes …», og så resultatet. Behandlingen skjer i bakgrunnen og kan ta noen minutter. Dialogen sier det.
- Ved delvis resultat vises hva som gjenstår, og knappen **Prøv igjen**.
- «Fjernede gjester» viser tidligere fjerninger på området. Dette er loggen i prosjektet.

### Hva som fjernes

1. Medlemskap i områdets Microsoft 365-gruppe, når området har en.
2. Brukeren på området: alle SharePoint-grupper, direkte tillatelser og delinger til personen.
3. Medlemskap i den felles gjestegruppen (`guestEntraGroup`), men **bare når gjesten ikke har andre kjente områder**.

Etterpå leser runbooken tilgangen på nytt. Status blir `Removed` bare når kontrollen er ren.

**Den felles gjestegruppen** gir gjerne tilgang til et fellesområde som gjestene trenger så lenge de er med i minst ett prosjekt. Runbooken leter derfor etter andre områder to steder:

- områdene i `Guest Requests` der gjesten har status `Invited`; tilgangen sjekkes på området, ikke bare i listen
- andre Microsoft 365-grupper gjesten er medlem av

Finnes minst ett, beholdes medlemskapet. Kan et område ikke leses, beholdes det også. Årsaken står i resultatet.

Den felles gjestegruppen telles ikke som et annet område, selv om den er en Microsoft 365-gruppe.

Har gjestegruppen selv tilgang til området, har gjesten fortsatt den tilgangen når medlemskapet beholdes. Det er tilsiktet: status blir `Removed`, med merknaden «Har fortsatt fellestilgang via {gruppe}».

### Kjente begrensninger

- «Alle med lenken»-lenker er ikke knyttet til en person og blir ikke stoppet.
- Tilgang via en annen Entra-gruppe som er gitt tilgang til området, blir ikke fjernet. Status blir `PartiallyRemoved` med navnet på gruppen. **Prøv igjen** vises ikke, fordi en administrator må rydde i gruppen.
- Delte kanaler i Teams har egne medlemmer og dekkes ikke.
- Tilgang til et annet område som er gitt utenom webdelen, og uten Microsoft 365-gruppe, blir ikke oppdaget.

### Komponenter

| Del | Endring |
|---|---|
| Webdel `InviteGuests` | Ny visning, dialog og historikk. Ny egenskap for å skjule funksjonen. |
| Liste `Guest Removals` | Ny liste på bestillingsområdet: gjest, område, status, resultat og feil. Samme tillatelser som `Guest Requests` (`WriteSecurity` = 2) og versjonering. |
| Logic App `ProcessGuestRemoval` | Ny. Leser nye elementer, starter runbooken og oppdaterer status. |
| Runbook `RemoveGuestFromSite` | Ny. Kontrollerer forespørselen, fjerner tilgangen og leser den tilbake. |
| `deploy.ps1`, `Test-Installation.ps1` | Oppretter og kontrollerer det nye, også med `-Upgrade`. |
| Tester og dokumentasjon | Statiske scenariotester som for `AddGuestToSite`, brukerveiledning, teknisk referanse, datalagre, sikkerhet, oppgradering og endringslogg. |

Statuser: `Pending`, `Removed`, `PartiallyRemoved`, `Failed`. **Prøv igjen** lager et nytt element; det gamle blir stående som logg. En fjerning som alt er utført, gir `Removed`, ikke feil.

### Kontroll på serversiden

Runbooken stoler ikke på elementet. Den gjentar kontrollene fra `AddGuestToSite` og avviser forespørselen når ett av disse punktene ikke stemmer:

- Elementet er uendret, og den som opprettet det (`Author`), eier området.
- Området er ikke bestillingsområdet, OneDrive, administrasjonssenteret eller en app-katalog.
- Personen er gjest i Entra ID (`userType` = `Guest`). Interne brukere kan aldri fjernes.
- Funksjonen er slått på for virksomheten.

Eierkontrollen skal ikke kopieres og så utvikle seg ulikt i to runbooker. Hvordan den deles, avgjør utvikleren; testene skal kjøre de samme scenariene mot begge.

### Av og på

| Nivå | Innstilling | Standard |
|---|---|---|
| Virksomhet | `EnableGuestRemoval` i `Provisioning Request Settings` | `false` |
| Område | Egenskapen «Vis gjester med tilgang» i webdelen | På |

Innstillingen for virksomheten bestemmer, og runbooken håndhever den. Egenskapen på området kan bare skjule funksjonen. Når virksomheten slår den på, virker den derfor på eksisterende sider uten at noen redigerer dem.

### Logg

`Guest Removals` er loggen. Den er synlig for interne som kan lese listen i dag, og for eieren i webdelen. Runbooken låser elementet når behandlingen starter, så den som sendte det, ikke kan endre eller slette det etterpå. Ingen automatisk sletting i første versjon. Den skjulte aktivitetsloggen i Samarbeidsparter brukes ikke, fordi feil der ignoreres.

## Trinn 2: slette gjestekontoen

Etter fjerningen kan eieren få spørsmålet «Vil du også fjerne gjesten overalt og slette kontoen?», med oversikt over andre områder gjesten har tilgang til.

- Egen innstilling: `EnableGuestAccountDeletion`, standard `false`.
- Kontoen kan gjenopprettes i 30 dager. Dialogen sier det.
- Identiteten til Logic Apps har alt tillatelsen som kreves (`User.ReadWrite.All`).
- Oversikten er aldri komplett. Kontoen kan også være i bruk i apper og på områder vi ikke kjenner. Dialogen må si «kjente områder».

**Åpent: hvem kan slette?** Med fri sletting kan eieren av område A fjerne tilgang på B og C uten å eie dem, og se navnet på områder de ikke har tilgang til. Fra 1.3.0 er det nettopp eierskap som avgjør hvem som kan gi gjester tilgang.

Forslag: Eieren kan slette når gjesten ikke har andre kjente områder, eller når eieren også eier alle de andre. Ellers viser dialogen områdene eieren selv har tilgang til og antallet for resten, og henviser til administrator.

## Fremgangsmåter

1. **Egen liste, Logic App og runbook (foreslått).** Mer å installere, men fjerning kan aldri forveksles med invitasjon, og hver del kan testes for seg.
2. **Gjenbruke `Guest Requests` med en type-kolonne.** Færre deler. Men dagens Logic App behandler alle nye elementer med status `Pending` som invitasjoner. Etter en delvis oppgradering kan en fjerning ende som en invitasjon.
3. **Fjerne direkte fra webdelen med eierens tilgang.** Raskest for eieren. Men Microsoft 365-gruppen og den felles gjestegruppen krever brede delegerte Graph-tillatelser som deles av alle SPFx-løsninger i tenanten.

## Må prøves i en tenant før bygging

1. Stopper fjerning av brukeren fra området også personlige delingslenker til filer og mapper? Hvis ikke, må runbooken fjerne dem hver for seg.
2. Kan webdelen lese hvem som er medlem av Microsoft 365-gruppen uten ny Graph-tillatelse? Hvis ikke, trengs delegert `GroupMember.Read.All`, eller at listen hentes av bakgrunnsprosessen.
3. Kan identiteten til Azure Automation lese hvilke grupper en gjest er medlem av? Dokumentasjonen oppgir `Directory.Read.All`, som bare Logic Apps har i dag. Hvis ikke, gjør Logic Appen oppslaget og sender resultatet til runbooken.

## Tester som må bestå i tenant

- Gjest i to områder: fjernes fra det ene, beholder det andre og den felles gjestegruppen.
- Gjest i ett område: mister også den felles gjestegruppen.
- Gjest med direkte delt fil: får ikke åpnet filen etterpå.
- Gjest lagt til i Teams, ikke via webdelen: vises og kan fjernes.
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
6. Trinn 2, når det er avklart hvem som kan slette.

Blir tiden knapp, utsettes dette først: visningen «Fjernede gjester» (loggen finnes i listen), deretter egenskapen per område. Eierkontrollen, vernet av den felles gjestegruppen og kontrollen etter fjerning utsettes ikke.
