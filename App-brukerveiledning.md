# Brukerveiledning for Bestillingsportalen-appen

Denne veiledningen beskriver hvordan du bestiller et nytt samarbeidsområde og følger bestillingen i Bestillingsportalen. Den dekker også webdelen for invitasjon av eksterne gjester.

Veiledningen er skrevet for sluttbrukere. Administratorer og utviklere finner oppsett, dataflyt og tekniske detaljer i [teknisk referanse for appen](./App-teknisk-referanse.md).

![Bestillingsportalen](./Images/bp_app.png)

## Hva kan du gjøre i appen?

Bestillingsportalen gir en styrt inngang til å:

- bestille SharePoint-områder, Microsoft Teams-team, Microsoft 365-grupper og Viva Engage-fellesskap
- velge eiere, medlemmer, personvern, maler og andre egenskaper organisasjonen har gjort tilgjengelige
- følge status på egne bestillinger
- invitere eksterne gjester til et eksisterende SharePoint-område, når gjesteinvitasjonswebdelen er tilgjengelig
- styre hvilke eksterne parter som har tilgang til hvilke biblioteker og mapper på et prosjektområde, med webdelen Samarbeidsparter

Hvilke områdetyper, felt og valg du ser, bestemmes av organisasjonens konfigurasjon. Skjermbildet kan derfor avvike noe fra eksemplene i denne veiledningen.

## Hvor finner du Bestillingsportalen?

Appen kan være tilgjengelig på to måter:

- som webdelen **Bestillingsportalen** på en SharePoint-side
- som den personlige appen **Bestillingsportalen** i Microsoft Teams

Siden Bestillingsportalen på Bestillingsportalen-området har webdelen, og den er som regel forsiden på området. Der ser du også de siste bestillingene og hvor langt de har kommet, og lenker til mer hjelp på bestillingsportalen.no.

I Teams kan organisasjonen ha flere Bestillingsportalen-instanser. Har du tilgang til flere, velger du instans når appen åpnes. Valget huskes, og du kan senere bruke **Bytt bestillingsportal** i menyen. Har du bare tilgang til én instans, åpnes den direkte.

Får du melding om manglende tilgang eller at Bestillingsportalen ikke finnes, må du kontakte lokal administrator. Appen kan ikke gi deg tilgang på egen hånd.

## Bestille et samarbeidsområde

### 1. Åpne skjemaet

På en SharePoint-side velger du knappen for å opprette en ny bestilling. I Teams vises bestillingsskjemaet normalt direkte.

Skjemaet er delt i inntil tre trinn. Enkelte trinn eller felt kan være skjult for den valgte områdetypen.

### 2. Velg områdetype

Velg typen samarbeidsområde du trenger. Typiske valg er:

- **Prosjektområde**
- **Microsoft Teams Team**
- **Viva Engage Community**

Listen kan inneholde andre organisasjonsspesifikke typer. Bare typer du har tilgang til og som administrator har aktivert, vises.

Når du endrer områdetype, kan standardverdier, feltnavn og tilgjengelige valg endres. Kontroller derfor resten av skjemaet etter at du har valgt type.

### 3. Fyll inn grunninformasjon

| Felt                | Hva du skal fylle inn                                                                    |
| ------------------- | ---------------------------------------------------------------------------------------- |
| Navn                | Et tydelig navn for området eller teamet. Navnet brukes også til å beregne alias og URL. |
| Beskrivelse         | Formålet med samarbeidsområdet.                                                          |
| Begrunnelse         | Hvorfor området er nødvendig, dersom organisasjonen ber om dette.                        |
| Tilleggsinformasjon | Andre opplysninger godkjenner eller administrator trenger. Feltet kan være skjult.       |
| Eiere               | Personene som skal administrere området. Du blir normalt lagt til automatisk.            |
| Medlemmer           | Personene som skal delta fra starten. Medlemmer kan også legges til senere.              |

Organisasjonen kan bruke navnekonvensjoner som automatisk legger til prefiks eller suffiks. Alias og URL beregnes mens du skriver og kan være skrivebeskyttet.

En person kan ikke være både eier og medlem i samme bestilling. Organisasjonen kan også kreve et minimum antall eiere.

### 4. Velg egenskaper

Følgende valg kan vises avhengig av områdetype og konfigurasjon:

| Valg                    | Betydning                                                                                                   |
| ----------------------- | ----------------------------------------------------------------------------------------------------------- |
| Opprett Team            | Knytter et Microsoft Teams-team til området. For områdetypen Microsoft Teams Team er dette alltid aktivert. |
| Teams-mal               | Velger en Teams-mal som administrator har gjort tilgjengelig.                                               |
| Personvern              | Angir om området eller gruppen skal være privat eller offentlig.                                            |
| Konfidensielle data     | Markerer at området skal behandle konfidensielle data.                                                      |
| Ekstern deling          | Angir om eksterne brukere skal kunne få tilgang. Valget vises bare for typer som tillater ekstern deling.   |
| Gjester                 | Eksterne personer som skal knyttes til bestillingen. Feltet vises når ekstern deling er aktivert.           |
| Sensitivitetsmerke      | Velger et publisert merke for området eller gruppen.                                                        |
| Bibliotekmerke          | Velger et sensitivitetsmerke for dokumentbiblioteket.                                                       |
| Oppbevaringsmerke       | Velger et oppbevaringsmerke som skal brukes på innholdet.                                                   |
| Utløpsdato              | Angir dato eller antall måneder før området skal vurderes som utløpt.                                       |
| Hub-område              | Velger eller viser huben området skal knyttes til.                                                          |
| Områdemal eller PnP-mal | Bestemmer standard struktur og innhold.                                                                     |
| Bilde                   | Laster opp et bilde for området dersom typen støtter det.                                                   |
| Metadata                | Organisasjonsspesifikke egenskaper som kan overføres til prosjekt- eller hubdata.                           |

Noen verdier er forhåndsvalgt fra områdetypen eller globale innstillinger. Et skjult felt betyr ikke nødvendigvis at funksjonen er avslått; administrator kan ha satt en fast standardverdi.

### 5. Kontroller og send inn

Knappen for innsending er utilgjengelig til alle krav er oppfylt. Appen kontrollerer blant annet:

- at obligatoriske felt er fylt ut
- at minimum antall eiere er valgt
- at samme person ikke er både eier og medlem
- at personene kan løses i SharePoint
- at URL-en eller aliaset ikke allerede er i bruk
- at det ikke finnes en aktiv bestilling med samme alias

Velg **Send inn** når opplysningene er riktige.

En vellykket innsending betyr at bestillingen er registrert. Området opprettes ikke nødvendigvis med én gang. Vanligvis må bestillingen først godkjennes, og deretter behandles den av de automatiske provisjoneringsprosessene. Automatisk godkjenning kan være aktivert i enkelte installasjoner.

## Følge en bestilling

Åpne **Status** fra menyen i Bestillingsportalen. Du ser bestillinger du selv har opprettet eller står oppført som bestiller for.

Du kan:

- søke i bestillingene
- sortere på navn, type, status eller dato
- åpne det ferdige området når URL-en er tilgjengelig
- slette bestillinger som ikke er sendt inn, er avvist, har feilet eller gjelder et område som allerede finnes

Statuslisten oppdateres ikke nødvendigvis umiddelbart. Bakgrunnsprosessene leser normalt SharePoint-listene med omtrent ett minutts intervall, men den totale behandlingstiden varierer med områdetype, godkjenning og belastning i Microsoft 365 og Azure.

### Statusforklaring

| Status                | Betydning                                                                                                                   |
| --------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Not Submitted         | Bestillingen er ikke sendt til godkjenning. Har du sendt den inn, kunne godkjenningen ikke sendes. Kontakt administrator.   |
| Submitted             | Bestillingen er sendt inn og venter på videre behandling.                                                                   |
| Pending Approval      | Bestillingen venter på en godkjenner.                                                                                       |
| Approved              | Bestillingen er godkjent og venter på provisjonering.                                                                       |
| Team Requested        | Opprettelse av team er forespurt.                                                                                           |
| Space Creation        | Området eller teamet opprettes og konfigureres.                                                                             |
| Space Created         | Området er ferdig opprettet.                                                                                                |
| Rejected              | Bestillingen ble avvist. Kommentar fra godkjenner kan være tilgjengelig.                                                    |
| Space Already Exists  | Aliaset eller URL-en var allerede i bruk.                                                                                   |
| Space Creation Failed | Ett eller flere opprettings- eller konfigurasjonssteg feilet. Kontakt administrator med navn og tidspunkt for bestillingen. |

Godkjenning utføres ikke inne i Bestillingsportalen-appen. Godkjenneren svarer i en godkjennings-e-post eller på et godkjenningskort i Teams, avhengig av organisasjonens oppsett.

## Invitere eksterne gjester

Webdelen **Gjesteinvitasjon** kan plasseres på SharePoint-områder der organisasjonen tillater selvbetjent gjesteinvitasjon. Bare eiere av området kan invitere gjester. Andre brukere av området ser en melding om det i webdelen.

![Gjesteinvitasjon](./Images/Gjesteinvitasjonswebdel.png)

### 1. Legg til gjester

Velg **Inviter gjester**, og skriv inn én eller flere e-postadresser. I flergjestemodus kan adressene skilles med komma, semikolon eller linjeskift.

Appen forsøker å finne eksisterende brukere i organisasjonens Entra ID. For eksisterende brukere fylles navn ut automatisk. For nye gjester kan du bli bedt om å fylle inn fornavn, etternavn og selskap.

### 2. Velg tilgang

Administratoren bestemmer hvilke valg som vises. Mulige valg er:

- **Gjest**: gjesten legges til som gjestemedlem i områdets Microsoft 365-gruppe. På et gruppetilknyttet område gir dette normalt tilgang til området og tilhørende tjenester som Teams.
- **Ingen rolle**: gjesten legges ikke til i Microsoft 365-gruppen. Gjesten kan likevel få SharePoint-tilgang dersom du velger en SharePoint-gruppe.
- **Ingen SharePoint-gruppe**: ingen ekstra SharePoint-gruppetilgang gis.
- **Eksisterende SharePoint-gruppe**: gjesten legges til i valgt gruppe.
- **Ny SharePoint-gruppe**: det opprettes en gruppe med valgt tillatelsesnivå.
- **Forhåndsvalgt gruppe**: administratorens faste gruppe brukes.

Tilgangsforhåndsvisningen viser hva valgene normalt innebærer. Velger du både **Ingen rolle** og ingen SharePoint-gruppe, blir gjesten invitert til tenanten uten automatisk tilgang til det aktuelle området.

Ved flere gjester kan profil og tilgang enten være felles eller angis per gjest. Det avhenger av webdelens konfigurasjon.

### 3. Send forespørselen

Kontroller sammendraget og send inn. Appen oppretter én forespørsel per gjest med status `Pending`.

En bekreftelse betyr at forespørslene er registrert, ikke at gjestene allerede har mottatt invitasjonen. Bakgrunnsprosessen inviterer eller finner brukeren, registrerer deg som sponsor i Entra ID og tildeler den valgte tilgangen.

Når tilgangen er tildelt, får gjesten en e-post. Innholdet følger tilgangen gjesten faktisk har fått:

| Tilgangen gjesten har fått                                         | E-posten                                                        |
| ------------------------------------------------------------------ | --------------------------------------------------------------- |
| Området (rollen **Gjest**, eller en gruppe med tilgang til området) | Lenke til området.                                              |
| Bare enkelte bibliotek eller lister, via en SharePoint-gruppe      | Lenke til hvert bibliotek og hver liste gruppen har tilgang til. |
| Ingenting på området                                               | Ingen e-post.                                                   |

Innhold som er delt på mappe- eller filnivå, kommer ikke med i e-posten. Del slikt innhold med gjesten direkte, så sender SharePoint en egen e-post med lenke.

### 4. Følg status

Invitasjonene står i listen «Invitasjoner». Velg overskriften for å åpne eller lukke listen. Tallet i parentes er antall invitasjoner, og merkene ved siden av viser hvor mange som venter eller har feilet.

| Status  | Betydning                                                               |
| ------- | ----------------------------------------------------------------------- |
| Pending | Forespørselen venter på behandling.                                     |
| Invited | Invitasjonen og de valgte tilgangsstegene er fullført.                  |
| Failed  | Behandlingen feilet. Hold pekeren over statusen for å se feilmeldingen. |

Avhengig av konfigurasjonen kan du:

- kopiere innløsningslenken for en fullført invitasjon
- velge **Prøv på nytt** på raden til en mislykket forespørsel
- søke etter gjestens navn eller e-postadresse
- oppdatere statuslisten manuelt

Når du prøver på nytt, opprettes en ny forespørsel. Den gamle mislykkede forespørselen flyttes til papirkurven.

## Fjerne gjester fra et område

Har organisasjonen slått på fjerning av gjester, viser webdelen **Gjesteinvitasjon** også listen «Gjester med tilgang». Bare eiere av området ser listen og kan fjerne gjester. Listen kan også være skjult på siden du står på.

### Se gjestene på området

Listen er lukket når du åpner siden. Velg overskriften «Gjester med tilgang» for å åpne eller lukke den. Tallet i parentes er antall gjester. Har en fjerning mislyktes, står det et rødt merke ved overskriften. Åpne listen for å se hvilken gjest det gjelder.

Listen viser gjestene på området, også de som ikke er invitert med webdelen. Hold musepekeren over en gjest, eller velg gjesten, for å se e-postadresse og selskap. Du kan kopiere adressen med knappen ved siden av. Noen kolonner kan være skjult på siden du står på.

«Selskap», «Invitert» og «Invitert av» er bare fylt ut for gjester som er invitert med webdelen. «Selskap» er skjult som standard, men står i personkortet. «Tilgang via» viser gruppene gjesten er i. En samarbeidspart vises med ikonet sitt, og parttypen står når du holder musepekeren over navnet. I tillegg kan det stå:

| Tilgang via                                                | Betydning                                                                                                    |
| ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| Microsoft 365-gruppen                                      | Gjesten er invitert til gruppen med webdelen.                                                                |
| Delt innhold                                               | Gjesten har også en delingslenke til en fil eller mappe.                                                     |
| Delt innhold eller tidligere tilgang                       | Gjesten er kjent på området, men webdelen finner ingen gruppe.                                               |
| Microsoft 365-gruppe, delt innhold eller tidligere tilgang | Som over, på et område med Microsoft 365-gruppe. Webdelen kan ikke se hvem som er medlem av gruppen.         |
| Se resultatet                                              | Den siste fjerningen ble ikke fullført. Resultatet på raden sier hva som gjenstår.                           |

Gjester som er lagt til i Teams, vises først når de har åpnet området. Listen vises ikke på underområder.

### Fjern en gjest

1. Velg **Fjern** på raden til gjesten.
2. Velg hvor gjesten skal fjernes fra. Valgene står i tabellen under.
3. Skal kontoen slettes, må du også krysse av for «Jeg forstår at kontoen slettes».
4. Velg **Fjern**.

| Valg                                                    | Hva som skjer                                                                                                                |
| ------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| **Fra gruppen «…»** eller **Fra Microsoft 365-gruppen** | Gjesten tas ut av den ene gruppen og beholder annen tilgang til området.                                                     |
| **Fra hele området**                                    | Gjesten fjernes fra alle grupper på området og mister direkte tillatelser. Delingslenker kan være unntatt, se [under](#dette-kan-være-igjen-når-gjesten-er-fjernet). Kontoen slettes ikke. |
| **Fra hele virksomheten**                               | Gjesten fjernes fra alle kjente områder, og kontoen slettes. Valget vises bare når organisasjonen har slått det på.          |

*Kjente områder* er områdene Bestillingsportalen har invitert gjesten til. Slettes kontoen, slutter den å virke overalt, også på områder og i apper Bestillingsportalen ikke kjenner til.

Dialogen viser adressen til gjesten. Se at det er riktig person før du fjerner.

Raden viser «Fjernes …» til resultatet er klart. Det kan ta noen minutter. Du kan lukke siden imens.

### Slik leser du resultatet

| Resultat             | Betydning og hva du gjør                                                                                                                                                                                                          |
| -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Fjernet              | Tilgangen du valgte, er borte. Teksten sier fra om annen tilgang vi vet at gjesten fortsatt har.                                                                                                                                  |
| Delvis fjernet       | Noe av tilgangen er igjen eller kunne ikke kontrolleres, eller kontoen ble ikke slettet. Teksten sier hva. Velg **Prøv igjen** hvis knappen vises. Står det «Kontakt administrator.» til slutt, må en administrator gjøre resten. |
| Fjerningen mislyktes | Fjerningen ble avvist eller stoppet, eller fikk ikke svar innen en time. Gjesten kan fortsatt ha tilgang. Les teksten, og velg **Prøv igjen** eller kontakt administrator. Står det `does not match the guest account`, stemte ikke adressen med kontoen, og ingenting er fjernet. Kontakt da administrator.                                                        |

Er gjesten borte fra området, men fjerningen ikke fullført, blir raden stående i 30 dager. **Fjernede gjester** under listen viser alle fjerninger på området: hvem som ble fjernet, av hvem, når og med hvilket resultat.

### Dette kan være igjen når gjesten er fjernet

- **«Alle med lenken»-lenker.** De er ikke knyttet til en person. Slett lenken på filen eller mappen.
- **Personlige delingslenker.** Det er ikke bekreftet at de slutter å virke, særlig lenker gjesten ikke har åpnet. Er innholdet følsomt, slett lenken på filen eller mappen også.
- **Tilgang via en annen gruppe i Entra ID.** Resultatet sier hvilken gruppe det gjelder.
- **Områder som er delt med alle.** Er området delt med «Alle», kan gjesten fortsatt ha tilgang. Resultatet sier fra.
- **Invitasjoner under behandling.** Er gjesten nettopp invitert til området, kan invitasjonen gi tilgangen tilbake. Resultatet sier fra. Fjern gjesten på nytt når invitasjonen er ferdig.
- **Fellestilgang for gjester.** Noen organisasjoner gir alle gjester tilgang til et fellesområde. Den beholdes så lenge gjesten kan ha eller få tilgang til andre områder.

### Når blir kontoen slettet?

Bestillingsportalen sletter bare kontoer den selv har opprettet. Du må også eie alle de kjente områdene gjesten har tilgang til. Stemmer ikke alle vilkårene, blir gjesten bare fjernet fra området du står på. Resultatet sier da hvorfor kontoen ikke ble slettet, og ber deg kontakte administrator. Alle vilkårene står i [Teknisk referanse](./App-teknisk-referanse.md#når-kontoen-kan-slettes).

En administrator kan gjenopprette en slettet konto i 30 dager.

## Styre tilgangen for eksterne parter

Med webdelen **Samarbeidsparter** ser du hvilke eksterne parter som har tilgang til prosjektområdet, og hva de har tilgang til. Du kan også opprette nye parter og gi, endre eller fjerne tilgang. Webdelen er bare for eiere av området.

En part er en gruppe på området for én konsulent, leverandør eller intern gruppe, for eksempel «Kaiprosjekt – Leverandør A». Du gir tilgang til parten, ikke til enkeltpersoner. Personene inviterer du etterpå til partens gruppe med Gjesteinvitasjon.

### Se hvem som har tilgang

Tabellen viser partene. Er området satt opp med en fast rolle, for eksempel Ekstern prosjektleder, står den øverst. For hver part ser du:

- tilgangen i dag, for eksempel «Eget bibliotek + 2 mapper»
- antall medlemmer
- status

| Status | Betydning |
| --- | --- |
| OK | Parten har medlemmer og tilgang til noe på området. |
| Ingen medlemmer | Ingen er invitert til gruppen ennå. |
| Ingen tilgang | Gruppen har medlemmer, men ingen tilgang til biblioteker eller mapper. |

Velg navnet på en part for å se bibliotekene og mappene parten har tilgang til. Velg **Åpne gruppen** for å se og endre medlemmene på gruppesiden i SharePoint. Velg **Inviter gjester** i panelet for å invitere personer til partens gruppe. Gjesteinvitasjonen åpnes da med gruppen valgt.

Oversikten viser tilgang på biblioteker og mapper på første nivå, slik den er satt opp i SharePoint nå. Den viser ikke tilgang lenger ned i mappene, på enkeltfiler eller gitt med delingslenker. Oversikten er derfor ikke en fasit.

### Opprette en ny part

1. Velg **Ny part**.
2. Skriv navnet på parten, for eksempel «Leverandør A».
3. Velg type.
4. La **Opprett eget bibliotek for parten** være avkrysset hvis parten skal ha sitt eget bibliotek.
5. Kontroller koden. Den blir en del av adressen til biblioteket og kan ikke endres senere.
6. Les «Dette opprettes», og velg **Neste: gi tilganger**.
7. Huk av for bibliotekene og mappene parten skal få tilgang til, og velg Bidra eller Lese for hver.
8. Les «Dette skjer», og velg **Opprett part**.

Ingenting opprettes før du velger **Opprett part**. Deretter ser du hvert steg med status. Når alt er ferdig, inviterer du personene til partens gruppe. Har området en side for gjesteinvitasjon, vises knappen **Inviter gjester**.

### Gi, endre eller fjerne tilgang

1. Velg **Gi tilgang**, eller velg en part og deretter **Endre tilgang**.
2. Velg parten øverst i panelet hvis den ikke er valgt.
3. Huk av for å gi tilgang, velg et annet nivå for å endre, eller fjern haken for å fjerne tilgangen.
4. Les «Dette skjer», og velg **Lagre**. Knappen viser hvor mange endringer som lagres.

Bibliotekene og mappene parten har tilgang til i dag, er avkrysset fra start. Endringene får merkene **Ny**, **Endres** og **Fjernes**.

Når du gir tilgang til et bibliotek eller en mappe som arver tilgangen fra området, gjør webdelen to ting. Den gir stedet egne tillatelser, og den kopierer tilgangen som finnes der fra før. Eiere, medlemmer og en eventuell fast rolle beholder derfor tilgangen sin. Når du fjerner tilgang, fjernes bare partens tilgang. Stedet beholder egne tillatelser.

Biblioteker som er merket «kan ikke deles», kan ikke gis til parter. Hvilke biblioteker det gjelder, bestemmes av oppsettet på området.

**Hele området** står nederst i treet, skilt fra bibliotekene. Gir du parten tilgang der, gjelder den alt på området som arver tilgangen, også nye biblioteker og sider. Når du huker av, får du et varsel om at parten får tilgang til hele området. Biblioteker og mapper med egne tillatelser, som Interne dokumenter, påvirkes ikke. Valget kan være skjult i oppsettet.

**Arvet tilgang:** Har du huket av et bibliotek, står mappene som arver fra det, som «Arver fra biblioteket» og kan ikke velges for seg. De får tilgangen fra biblioteket. Det samme gjelder biblioteker og mapper som arver fra området når «Hele området» er valgt. Bare biblioteker og mapper med egne tillatelser kan velges i tillegg.

**Egne tillatelser:** Biblioteker og mapper som har brutt arven, er merket med et ikon ved navnet. Hold pekeren over ikonet for forklaring. Tilgang du gir på biblioteket eller på hele området, gjelder ikke der. Huk av mappen eller biblioteket for seg hvis parten skal ha tilgang.

### Hvis et steg feiler

Webdelen stopper ved steget som feilet, og viser feilmeldingen fra SharePoint. Velg **Prøv igjen**. Steg som allerede er gjort, hoppes over.

Lukker du panelet før alle stegene er ferdige, kan du opprette parten på nytt med samme navn, type og kode. Veiviseren sier da fra at parten finnes fra før, og **Opprett part** fortsetter der den stoppet.

## Viktige avgrensninger

- Appen oppretter en forespørsel. Logic Apps og Azure Automation utfører godkjenning og provisjonering i bakgrunnen.
- Valg og hjelpetekster kan være tilpasset av organisasjonen. Lokal praksis går foran generelle eksempler i denne veiledningen.
- Innstillingsvisningen i appen er eksperimentell og i praksis skrivebeskyttet. Administratorer vedlikeholder normalt innstillinger i SharePoint-listene eller webdelens egenskaper.
- Feltet **Intern kanal** kan registrere et valg på bestillingen, men standardløsningen oppretter eller fjerner ikke en Teams-kanal basert på dette feltet. En organisasjonsspesifikk utvidelse må implementere selve kanalhandlingen.
- Gjesteinvitasjon gir bare den tilgangen som er valgt. En invitasjon uten gruppe- eller områdetilgang gjør ikke gjesten til deltaker på området.

## Vanlige problemer

| Problem                                       | Hva du kan gjøre                                                                                                    |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| Bestillingsknappen er deaktivert              | Kontroller obligatoriske felt, eiere, duplikate eiere/medlemmer og eventuelle markerte valideringsfeil.             |
| Navnet eller URL-en er opptatt                | Velg et annet navn. Et nylig slettet område kan holde på aliaset en stund.                                          |
| En person kan ikke legges til                 | Kontroller skrivemåte og at personen finnes i organisasjonen. Kontakt administrator hvis oppslaget fortsatt feiler. |
| Jeg ser ikke ønsket områdetype eller felt     | Administrator har ikke aktivert typen, du mangler målgruppetilgang, eller feltet er skjult for typen.               |
| Status står lenge på Submitted eller Approved | Oppdater status. Ved langvarig venting må administrator kontrollere Logic App-kjøringene, blant annet `ProcessApprovalRequest`.     |
| Bestillingen har status Space Creation Failed | Hold musepekeren over statusen for å se årsaken. Oppgi bestillingens navn, tidspunkt og årsaken til administrator. |
| Gjesteinvitasjonen står på Pending            | Oppdater status etter noen minutter. Ved langvarig venting må administrator kontrollere `ProcessGuestRequest`.      |
| Gjesteinvitasjonen har status Failed          | Les feilmeldingen i statusvisningen og prøv på nytt dersom knappen er tilgjengelig.                                 |
| Jeg ser ikke «Gjester med tilgang»            | Du må eie området, og administrator må ha slått på fjerning av gjester. Listen vises ikke på underområder.          |
| En gjest mangler i «Gjester med tilgang»      | En gjest som er lagt til i Teams, vises først når gjesten har åpnet området. Fjern gjesten fra teamet i Teams.      |
| Fjerningen av en gjest mislyktes              | Les teksten i raden, og velg **Prøv igjen**. Fikk den ikke svar, må administrator kontrollere `ProcessGuestRemoval`. |
| Jeg får ikke åpnet appen                      | Kontroller at du har tilgang til Bestillingsportalen-området og siden eller Teams-appen.                            |

## Personvern og ansvar

Bestillinger, gjesteforespørsler og fjerninger av gjester lagres i organisasjonens SharePoint-miljø. Appen bruker din innloggede Microsoft 365-identitet når den leser og skriver data. Bakgrunnsprosessene bruker organisasjonens administrerte identiteter og tjenestekonto.

Ved gjesteinvitasjon registreres bestilleren som sponsor for gjesten i Entra ID. Sponsoropplysningen dokumenterer hvem som står bak invitasjonen, men gir ikke sponsoren ekstra tilgang.

Kontakt organisasjonens Bestillingsportalen-administrator for spørsmål om lagringstid, godkjenningsregler, ekstern deling og lokal bruk av metadata.

## Mer dokumentasjon

- [Teknisk referanse for appen](./App-teknisk-referanse.md)
- [Godkjenningsflyt](./Approval-flow.md)
- [Provisioning Types](./Provisioning-types.md)
- [Navnekonvensjoner](./Naming-conventions.md)
- [Sensitivitetsmerker](./Sensitivity-labels.md)
- [Oppbevaringsmerker](./Retention-labels.md)
- [Feilhåndtering](./Error-handling.md)
