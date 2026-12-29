# Testkatalogen for integrasjonstestene. Se README.md i samme mappe.
#
# Hver rad er ett testtilfelle med en fast ID. Testen har nøyaktig én It som begynner med
# ID-en og et kolon, i mappen for nivået. Static-testen STAT-CAT-02 sjekker at katalogen og
# testene stemmer med hverandre.
#
# Felt:
#   Id        Fast ID: STAT-, INST-, PROV-, GUEST-, UPG- eller MAN- og så store bokstaver og tall.
#   Level     Static, Install, Provisioning, Guests, Upgrade eller Manual.
#   Title     Hva tilfellet tester, kort.
#   Changes   Hva tilfellet endrer eller lager i tenanten.
#   Expected  Hva som skal skje.
#   Cleanup   Hvordan det ryddes.
#   Guards    Funnene (F<n>), PR-ene (#<n>) og sikkerhetsmeldingene (GHSA-xxxx-xxxx-xxxx)
#             tilfellet sikrer mot.
#   Tags      Valgfritt. Disruptive: endrer en innstilling alle bestillinger bruker, og
#             kjøres derfor alene til slutt. TenantWide: endrer hele tenanten, og kjøres
#             bare med -AllowTenantWide og et skrevet ja. AccountDeletion: ber om sletting av
#             gjestekontoer, og kjøres bare med -AllowAccountDeletion og et skrevet ja.
#             Attended: stopper og ber deg gjøre noe, og kjøres bare med -Attended.
#   Minutes   Valgfritt. Omtrent hvor lenge tilfellet tar.
#   Planned   Valgfritt. $true for tilfeller som ikke er automatisert ennå.
#   Source    Valgfritt. Hvor tilfellet kommer fra i testrunden for 1.3.0.
@{
    # Funn fra testrunden for 1.3.0 som er rettet. Hvert funn må stå i Guards på minst én rad.
    FixedFindings = @('F2', 'F3', 'F8', 'F9', 'F10', 'F12', 'F14', 'F17', 'F18', 'F21', 'F24', 'F25', 'GHSA-gh2j-hpwr-4jjg', 'GHSA-hqv3-3828-74v5')

    Cases         = @(
        # ------------------------------------------------------------------
        # Static: uten tenant. Kjøres i CI på hver PR.
        # ------------------------------------------------------------------
        @{
            Id       = 'STAT-CAT-01'
            Level    = 'Static'
            Title    = 'Katalogen er gyldig'
            Changes  = 'Ingenting'
            Expected = 'Hver rad har ID, nivå, tittel, hva den endrer, forventet resultat, opprydning og funn eller PR. ID-ene er unike og har prefikset for nivået.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-CAT-02'
            Level    = 'Static'
            Title    = 'Katalogen og testene stemmer'
            Changes  = 'Ingenting'
            Expected = 'Hver rad som ikke er planlagt, har nøyaktig én It i mappen for nivået. Describe-blokken har nivået og radens ekstra tagger. Hver It begynner med en ID fra katalogen.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-CAT-03'
            Level    = 'Static'
            Title    = 'Hvert rettet funn har en test'
            Changes  = 'Ingenting'
            Expected = 'Hvert funn i FixedFindings står i Guards på minst én rad.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-SEC-01'
            Level    = 'Static'
            Title    = 'Ingen tenant-detaljer i testsettet'
            Changes  = 'Ingenting'
            Expected = 'Filene i Tests/Integration har ingen GUID-er som ikke står i Source/, ingen e-postadresser eller SharePoint-adresser utenom contoso og example, og ingen brukerstier. Det lokale oppsettet og rapportene er ikke med.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-SEC-02'
            Level    = 'Static'
            Title    = 'Lokalt oppsett og rapporter holdes utenfor git'
            Changes  = 'Ingenting'
            Expected = 'git ignorerer tests.local.psd1 og reports/ i Tests/Integration.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-CFG-01'
            Level    = 'Static'
            Title    = 'Eksempeloppsettet er komplett og kan ikke kjøres som det er'
            Changes  = 'Ingenting'
            Expected = 'tests.example.psd1 har alle nøklene modulen kjenner. IsTestTenant er $false, og plassholderne avvises.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-01'
            Level    = 'Static'
            Title    = 'Tenantvakten'
            Changes  = 'Ingenting'
            Expected = 'Testene stopper før noe endres når PnP eller Azure CLI er koblet til en annen tenant, et annet område eller et annet abonnement enn i oppsettet, eller når en verdi mangler.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet', 'F1')
        }
        @{
            Id       = 'STAT-KIT-02'
            Level    = 'Static'
            Title    = 'Oppsett som ikke kan brukes, avvises'
            Changes  = 'Ingenting'
            Expected = 'Oppsettet avvises når IsTestTenant ikke er $true, en verdi mangler, en ID ikke er en GUID, området ligger i en annen tenant eller AzureConfigDir er standardmappen til Azure CLI.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet', 'F1')
        }
        @{
            Id       = 'STAT-KIT-03'
            Level    = 'Static'
            Title    = 'Navn på det testene lager'
            Changes  = 'Ingenting'
            Expected = 'Tittelen er BPTEST-<kjørings-ID> <test-ID>. Aliaset er bptest<kjørings-ID><test-ID>, bare med små bokstaver og tall.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-04'
            Level    = 'Static'
            Title    = 'Innstillinger lagres og settes tilbake'
            Changes  = 'Ingenting'
            Expected = 'Den første verdien lagres før endringen, også når innstillingen endres flere ganger. Tilbakestillingen skriver den tilbake én gang. En innstilling som mangler, legges ikke til.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-05'
            Level    = 'Static'
            Title    = 'Opprydningen'
            Changes  = 'Ingenting'
            Expected = 'Uten ja slettes ingenting. Med ja går grupper, områder, listerader og sider i papirkurven, og ingenting slettes permanent. Bestillingene blir stående.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-06'
            Level    = 'Static'
            Title    = 'Rapporten'
            Changes  = 'Ingenting'
            Expected = 'Én rad per test i samme form som resultatene fra testrunden for 1.3.0. Loddrett strek og linjeskift ødelegger ikke tabellen. Planlagte tilfeller står i en egen tabell.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-07'
            Level    = 'Static'
            Title    = 'Sammenligning av øyeblikksbilder'
            Changes  = 'Ingenting'
            Expected = 'En endret innstilling, en fjernet klonerad og et endret prefiks er FEIL. Rader GetTeamsTemplates eier, er INFO. Rader kjøringen laget selv, telles ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-08'
            Level    = 'Static'
            Title    = 'Sjekklisten fra Test-Installation leses riktig'
            Changes  = 'Ingenting'
            Expected = 'Punktene (status, navn og detalj) og oppsummeringslinjen leses fra utdataene.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-09'
            Level    = 'Static'
            Title    = 'Funksjoner hentes ut av et skript uten å kjøre det'
            Changes  = 'Ingenting'
            Expected = 'Get-BpScriptText henter de navngitte funksjonene og variablene, og feiler når en av dem mangler.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-10'
            Level    = 'Static'
            Title    = 'Lister fra testverktøyet pakkes ikke inn en gang til'
            Changes  = 'Ingenting'
            Expected = 'Ingen test eller hjelpefunksjon legger en liste fra BP.TestKit i @(...) eller sender den videre i en pipe. Da blir .Count alltid 1, og en test som venter 0 grupper, feiler.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-11'
            Level    = 'Static'
            Title    = 'En dato i et øyeblikksbilde er lik etter lagring'
            Changes  = 'Ingenting (en midlertidig fil)'
            Expected = 'En ISO-dato lagres og leses som samme tekst, og to øyeblikksbilder lest fra fil har ingen forskjeller.'
            Cleanup  = 'Filen slettes'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-12'
            Level    = 'Static'
            Title    = 'Gjestetestene avviser oppsett, gjester og områder de ikke skal røre'
            Changes  = 'Ingenting'
            Expected = 'Bare adresser laget av kjøringen og ExistingGuestAddress kan brukes, og bare på områder kjøringen laget.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-KIT-13'
            Level    = 'Static'
            Title    = 'Gjestetestene skriver bare felt som finnes i listene'
            Changes  = 'Ingenting'
            Expected = 'Feltnavnene finnes i malen for Guest Requests og Guest Removals.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-KIT-14'
            Level    = 'Static'
            Title    = 'Opprydningen sletter bare gjester fra kjøringen'
            Changes  = 'Ingenting'
            Expected = 'En ansatt eller en gjest uten kjørings-ID i adressen blir ikke slettet, selv om den står i created.jsonl.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-KIT-15'
            Level    = 'Static'
            Title    = 'En ødelagt Logic App settes tilbake slik den var'
            Changes  = 'Ingenting'
            Expected = 'Definisjonen, parameterne og tilstanden er som før.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-KIT-16'
            Level    = 'Static'
            Title    = 'Et POST-kall uten innhold sender et tomt objekt'
            Changes  = 'Ingenting'
            Expected = 'Gjestetestene sender {} når kallet ikke har innhold. Ellers avviser SharePoint kallet, og testområdene blir ikke klare.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-17'
            Level    = 'Static'
            Title    = 'Rapporten får med feil i oppsettet til testene'
            Changes  = 'Ingenting'
            Expected = 'Feiler en BeforeAll eller en testfil, står feilen i resultater.md.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-18'
            Level    = 'Static'
            Title    = 'Et nytt listeelement gir ID-en sin, også når svaret har både Id og ID'
            Changes  = 'Ingenting'
            Expected = 'Invoke-BpOwnerRest gir et objekt med Id, ikke JSON-teksten.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-KIT-19'
            Level    = 'Static'
            Title    = 'Gjenoppretting av en konto sendes som JSON'
            Changes  = 'Ingenting'
            Expected = 'Et POST-kall til Graph uten innhold sender {} som application/json. Ellers svarer Graph 415, og kontoen blir ikke gjenopprettet.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
        }
        @{
            Id       = 'STAT-F08-01'
            Level    = 'Static'
            Title    = 'Graph svarer 404 på en ny gruppe to ganger'
            Changes  = 'Ingenting'
            Expected = 'CreateGroupWithLanguage prøver tre ganger, med pause på 5 og 10 sekunder, og skriver en logglinje per nytt forsøk.'
            Cleanup  = 'Ingen'
            Guards   = @('F8', '#98')
            Source   = 'resultater 1.3.0, A3'
        }
        @{
            Id       = 'STAT-F08-02'
            Level    = 'Static'
            Title    = 'En annen feil enn 404 prøves ikke på nytt'
            Changes  = 'Ingenting'
            Expected = 'Feilen kastes med en gang, uendret og uten pause.'
            Cleanup  = 'Ingen'
            Guards   = @('F8', '#98')
        }
        @{
            Id       = 'STAT-F08-03'
            Level    = 'Static'
            Title    = '404 som ikke går over'
            Changes  = 'Ingenting'
            Expected = 'Seks forsøk og 80 sekunder pause til sammen. Så kastes den opprinnelige feilen.'
            Cleanup  = 'Ingen'
            Guards   = @('F8', '#98')
        }
        @{
            Id       = 'STAT-F08-04'
            Level    = 'Static'
            Title    = 'Opprydningen tar ikke 404 på en ny gruppe som borte'
            Changes  = 'Ingenting'
            Expected = 'En gruppe runbooken ikke har sett slettet, spørres om på nytt til Graph ser den. Da slettes den og fjernes fra papirkurven i Entra ID.'
            Cleanup  = 'Ingen'
            Guards   = @('F8', '#98')
        }
        @{
            Id       = 'STAT-F10-01'
            Level    = 'Static'
            Title    = 'Test-BadRequest kjenner igjen 400 fra Graph'
            Changes  = 'Ingenting'
            Expected = 'Feilteksten fra PnP.PowerShell 3.x med BadRequest og «status code 400» gir true. 404, 403 og andre feil gir false.'
            Cleanup  = 'Ingen'
            Guards   = @('F10', '#100')
        }
        @{
            Id       = 'STAT-F10-02'
            Level    = 'Static'
            Title    = 'Runbooken stopper ved første BadRequest'
            Changes  = 'Ingenting'
            Expected = 'CreateGroupWithLanguage kaller Test-BadRequest når POST /groups feiler, og kaster en feil med Graph-feilen og hint om ClassificationList i stedet for å prøve flere kandidater.'
            Cleanup  = 'Ingen'
            Guards   = @('F10', '#100')
        }
        @{
            Id       = 'STAT-HSD-01'
            Level    = 'Static'
            Title    = 'Området kobles ikke til en hub'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'WaitForHubSiteDesign blir Skipped uten å koble til SharePoint når JoinHub er av, området selv er en hub, hub-ID-en er tom eller JoinOrRegisterHubSite feilet.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-02'
            Level    = 'Static'
            Title    = 'Huben har ingen områdemal'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Steget blir Skipped uten å vente når SiteDesignId er tom eller tom GUID, og når malen er slettet i tenanten.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-03'
            Level    = 'Static'
            Title    = 'Områdemalen er kjørt fra køen'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Steget sjekker en gang uten å vente, og går videre.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-04'
            Level    = 'Static'
            Title    = 'Steget venter på køen'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Tom kø uten kjøring, og kjøring med oppgave i kø, er ikke ferdig. En feil under sjekken feiler ikke steget. Ny sjekk hvert 15. sekund.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-05'
            Level    = 'Static'
            Title    = 'Køen henger'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Etter to minutter fjernes bare køoppgaven for dette området og denne malen, og malen kjøres direkte. Veiviseren kontrolleres 30 sekunder etterpå.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-06'
            Level    = 'Static'
            Title    = 'Direkte kjøring feiler'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Tre forsøk. Lykkes det tredje, er steget Succeeded. Ellers er det Failed med malen og den siste feilen, og veiviseren legges på likevel.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-07'
            Level    = 'Static'
            Title    = 'Oppsettsveiviseren mangler'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Veiviseren legges på med de samme verdiene som i New-PPSiteWithLanguageRetry.ps1. Går ikke det, er steget Failed med årsaken.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-08'
            Level    = 'Static'
            Title    = 'Oppsettsveiviseren ligger på flere ganger'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Den med lavest Sequence beholdes, og resten fjernes, også på områdesamlingen. Er det fortsatt flere, er steget Failed.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-09'
            Level    = 'Static'
            Title    = 'Handlinger i områdemalen feilet'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Steget er Failed og navngir handlingene som feilet, både fra køen (OutcomeCode) og ved direkte kjøring (Outcome). NoOp og SucceededWithException er ikke feil.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-10'
            Level    = 'Static'
            Title    = 'En annen områdemal enn Prosjektområde'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Malen kjøres, men oppsettsveiviseren leses, legges på eller fjernes ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-11'
            Level    = 'Static'
            Title    = 'Rekkefølgen på stegene'
            Changes  = 'Ingenting'
            Expected = 'WaitForHubSiteDesign står rett etter JoinOrRegisterHubSite i configurationSteps.'
            Cleanup  = 'Ingen'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'STAT-HSD-12'
            Level    = 'Static'
            Title    = 'En tidligere kjøring av hubens mal'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Kjøringer fra før hubtilknytningen teller ikke, så steget venter på en ny. Kan de ikke leses, kobles området til huben likevel, og malen kjøres direkte.'
            Cleanup  = 'Ingen'
            Guards   = @('#131')
        }
        @{
            Id       = 'STAT-HSD-13'
            Level    = 'Static'
            Title    = 'ApplySiteDesign etter hubens mal'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Når huben har malen Prosjektområde, kontrolleres oppsettsveiviseren igjen etter ApplySiteDesign, og en ekstra instans fjernes. For andre huber røres den ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('#131')
        }
        @{
            Id       = 'STAT-F10-03'
            Level    = 'Static'
            Title    = 'ProcessProvisionRequest skriver Graph-feilen i StatusReason'
            Changes  = 'Ingenting'
            Expected = 'Provision_Group og Clone_team har hvert sitt feilsteg som kjører ved Failed og TimedOut, setter status Space Creation Failed med Graph-feilen og stopper kjøringen.'
            Cleanup  = 'Ingen'
            Guards   = @('F10', '#100')
        }
        @{
            Id       = 'STAT-DESC-01'
            Level    = 'Static'
            Title    = 'Beskrivelsen til Microsoft 365 er alltid 1-1024 tegn'
            Changes  = 'Ingenting'
            Expected = 'Compose_space_description gir navnet på området når beskrivelsen er tom eller bare har mellomrom, korter ned en beskrivelse over 1024 tegn og endrer ikke andre beskrivelser.'
            Cleanup  = 'Ingen'
            Guards   = @('#138')
        }
        @{
            Id       = 'STAT-DESC-02'
            Level    = 'Static'
            Title    = 'Gruppe, team og fellesskap bruker den gyldige beskrivelsen'
            Changes  = 'Ingenting'
            Expected = 'Gruppen, det klonede teamet og Viva Engage-fellesskapet får beskrivelsen fra Compose_space_description, som kjører før Check_space_type.'
            Cleanup  = 'Ingen'
            Guards   = @('#138')
        }
        @{
            Id       = 'STAT-USER-01'
            Level    = 'Static'
            Title    = 'Eiere og medlemmer slås opp på påloggingsnavnet'
            Changes  = 'Ingenting'
            Expected = 'Get_owner_user_profile og Get_member_user_profile slår opp brukeren på påloggingsnavnet fra Claims når det er en membership-claim, og bruker Email bare ellers. En bruker med en annen e-postadresse enn påloggingsnavnet blir da funnet.'
            Cleanup  = 'Ingen'
            Guards   = @('#124')
        }
        @{
            Id       = 'STAT-USER-02'
            Level    = 'Static'
            Title    = 'Feil i oppslaget av eiere og medlemmer gir Space Creation Failed'
            Changes  = 'Ingenting'
            Expected = 'Feilstegene for Loop_through_Owners og Loop_through_Members leser feilmeldingen fra iterasjonen som feilet, ikke fra outputs på handlingen, som er en tabell i en Foreach.'
            Cleanup  = 'Ingen'
            Guards   = @('#124')
        }
        @{
            Id       = 'STAT-F09-01'
            Level    = 'Static'
            Title    = 'Gruppeområde velger mal ut fra internnavnet'
            Changes  = 'Ingenting'
            Expected = 'Initialize_WebTemplate_variable leser SpaceTypeInternal. Ingen Logic App sammenligner verdien i SpaceType med et internnavn.'
            Cleanup  = 'Ingen'
            Guards   = @('F9', '#99')
        }
        @{
            Id       = 'STAT-F12-01'
            Level    = 'Static'
            Title    = 'GetTeamsTemplates har ingen felles variabel i sletteløkken'
            Changes  = 'Ingenting'
            Expected = 'Variabelen TeamsTemplateExists finnes ikke. Hver runde i sletteløkken har sitt eget filter (Find_teams_template_in_Graph) og setter ingen variabel.'
            Cleanup  = 'Ingen'
            Guards   = @('F12', '#101')
        }
        @{
            Id       = 'STAT-F03-01'
            Level    = 'Static'
            Title    = 'GetTeamsTemplates sletter bare egne rader'
            Changes  = 'Ingenting'
            Expected = 'En rad slettes bare når AdminCenterTemplate er true, Graph ikke har malen, svaret fra Graph har maler og svaret ikke er delt i sider.'
            Cleanup  = 'Ingen'
            Guards   = @('F3', '#101')
        }
        @{
            Id       = 'STAT-F02-01'
            Level    = 'Static'
            Title    = 'Malen legger ikke inn Teams-maler'
            Changes  = 'Ingenting'
            Expected = 'Teams Templates.xml har ingen DataRows, så en deploy legger ikke tilbake maler synkroniseringen har slettet.'
            Cleanup  = 'Ingen'
            Guards   = @('F2', '#101')
        }
        @{
            Id       = 'STAT-NAV-01'
            Level    = 'Static'
            Title    = 'Bestillingsområdet har ingen toppmeny'
            Changes  = 'Ingenting'
            Expected = 'Navigation.xml er med i hovedmalen, tømmer toppmenyen (RemoveExistingNodes) og legger ingen lenker der. Venstremenyen røres ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('#115')
        }
        @{
            Id       = 'STAT-NAV-02'
            Level    = 'Static'
            Title    = 'Alle listene står i venstremenyen'
            Changes  = 'Ingenting'
            Expected = 'Hver liste som @.xml tar med, også Guest Requests, har OnQuickLaunch="true".'
            Cleanup  = 'Ingen'
            Guards   = @('#116')
        }
        @{
            Id       = 'STAT-SYNC-01'
            Level    = 'Static'
            Title    = 'GetSiteTemplates beholder PnP-rader'
            Changes  = 'Ingenting'
            Expected = 'En rad slettes bare når den har SiteTemplateId. Sletteløkken bruker en felles variabel og kjører derfor én runde om gangen.'
            Cleanup  = 'Ingen'
            Guards   = @('#84', 'F12')
        }
        @{
            Id       = 'STAT-F14-01'
            Level    = 'Static'
            Title    = 'Test-Installation leser æøå fra az'
            Changes  = 'Ingenting'
            Expected = 'ConvertAzText gir «Åpen» både fra UTF-8 og fra cp1252. cp1252-delen hoppes over på maskiner med en annen ANSI-kodetabell.'
            Cleanup  = 'Ingen'
            Guards   = @('F14', '#102')
        }
        @{
            Id       = 'STAT-F17-01'
            Level    = 'Static'
            Title    = 'Partgruppen får eiergruppen som eier'
            Changes  = 'Ingenting'
            Expected = 'PartiesProvisioningService setter eieren med CSOM og leser den tilbake, og kaller ikke setUserAsOwner. Jest-testen groupOwnerCsom.test.ts finnes.'
            Cleanup  = 'Ingen'
            Guards   = @('F17', '#103')
        }
        @{
            Id       = 'STAT-F21-01'
            Level    = 'Static'
            Title    = 'Listen på forsiden er middels høy, og siden har ikke kommentarer'
            Changes  = 'Ingenting'
            Expected = 'I FrontPage.xml har listewebdelen webpartHeightKey 2 og skjult kommandolinje, og siden har EnableComments="false".'
            Cleanup  = 'Ingen'
            Guards   = @('F21', '#105')
        }
        @{
            Id       = 'STAT-F24-01'
            Level    = 'Static'
            Title    = 'Tekst fra bestillingen escapes i JSON i Logic Appene'
            Changes  = 'Ingenting'
            Expected = 'Ingen Logic App setter tittel, beskrivelse eller kommentar fra bestillingen inn i JSON-tekst med @{...} uten replace-kjeden som escaper bakstrek og anførselstegn.'
            Cleanup  = 'Ingen'
            Guards   = @('F24', '#113')
        }
        @{
            Id       = 'STAT-GUEST-01'
            Level    = 'Static'
            Title    = 'Bare eiere av området kan invitere gjester'
            Changes  = 'Ingenting'
            Expected = 'AddGuestToSite avviser alle som ikke eier målområdet, også PoC-en fra sikkerhetsmeldingen, og godtar administratorer for områdesamlingen, eiergruppen og eiere av Microsoft 365-gruppen, også via Entra-grupper.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-02'
            Level    = 'Static'
            Title    = 'En eier kan ikke gi gjesten administrative rettigheter'
            Changes  = 'Ingenting'
            Expected = 'AddGuestToSite avviser Full kontroll, tillatelsesnivåer med ManagePermissions, eiergruppen og grupper med slike rettigheter, og rollen Owner i Microsoft 365-gruppen.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-03'
            Level    = 'Static'
            Title    = 'Mål som aldri får gjester'
            Changes  = 'Ingenting'
            Expected = 'AddGuestToSite avviser OneDrive, administrasjonssenteret, app-kataloger, adresser uten https og Bestillingsportalen-området.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-04'
            Level    = 'Static'
            Title    = 'Forespørselen må være uendret og fra den som opprettet den'
            Changes  = 'Ingenting'
            Expected = 'AddGuestToSite avviser en forespørsel som er endret etter innsending, der Requested By er en annen enn den som opprettet elementet, eller som kommer fra en eldre Logic App uten element-ID.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-05'
            Level    = 'Static'
            Title    = 'ProcessGuestRequest kontrollerer før invitasjonen'
            Changes  = 'Ingenting'
            Expected = 'Authorize_Guest_Request kjører runbooken med authorizeOnly = true og element-ID-en, en avvist forespørsel avslutter kjøringen, og Process_Guests kjører bare når kontrollen lyktes.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-06'
            Level    = 'Static'
            Title    = 'Verdier fra forespørselen escapes i OData-filtre'
            Changes  = 'Ingenting'
            Expected = 'Hver verdi fra triggerBody() i et $filter dobler enkle anførselstegn, og URL-kodes når filteret står i en adresse.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-07'
            Level    = 'Static'
            Title    = 'deploy.ps1 sikrer Guest Requests også uten områdetrinnet'
            Changes  = 'Ingenting'
            Expected = 'EnsureGuestRequestsItemSecurity kalles både når områdetrinnet kjører og når det hoppes over.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
        }
        @{
            Id       = 'STAT-GUEST-08'
            Level    = 'Static'
            Title    = 'En ugyldig fjerning av en gjest avvises'
            Changes  = 'Ingenting'
            Expected = 'RemoveGuestFromSite avviser fjerningen, og fjerner ingenting, når EnableGuestRemoval ikke er på, den som ba om det ikke eier området, elementet er endret, personen ikke er gjest, tittelen på elementet ikke er en adresse til gjesten, området aldri skal behandles, eller omfanget eller gruppen er ugyldig.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-09'
            Level    = 'Static'
            Title    = 'Gjesten fjernes fra gruppen eller området'
            Changes  = 'Ingenting'
            Expected = 'RemoveGuestFromSite fjerner bare det omfanget sier. Resultatet er Removed når tilbakelesingen er ren, ellers PartiallyRemoved med det som gjenstår. Er alt fjernet fra før, er resultatet Removed. Finnes ikke kontoen lenger, fjernes ingenting, og resultatet sier om gjesten står igjen på området. Meldingen navngir kontoen, og sier fra om invitasjoner under behandling og områder som er delt med alle.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-10'
            Level    = 'Static'
            Title    = 'Eierkontrollen er lik i begge gjesterunbookene'
            Changes  = 'Ingenting'
            Expected = 'De seks felles funksjonene har samme tekst i AddGuestToSite og RemoveGuestFromSite.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-11'
            Level    = 'Static'
            Title    = 'Den felles gjestegruppen vernes'
            Changes  = 'Ingenting'
            Expected = 'Med omfang Site mister gjesten den felles gjestegruppen bare når alt annet er kontrollert og gjesten verken har andre områder eller en invitasjon under behandling. Ellers beholdes den, og meldingen sier det. Omfang SPGroup og M365Group rører den ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-12'
            Level    = 'Static'
            Title    = 'Kontoen slettes bare når alle kontrollene er bestått'
            Changes  = 'Ingenting'
            Expected = 'deleteAccount er true bare når eieren eier alle kjente områder og grupper gjesten har tilgang til, Bestillingsportalen opprettet kontoen, ingen invitasjon er under behandling, og all tilgang er fjernet. Ellers fjernes gjesten bare fra området, og resultatet er PartiallyRemoved.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-13'
            Level    = 'Static'
            Title    = 'Listen for fjerning av gjester og de to innstillingene er i malen'
            Changes  = 'Ingenting'
            Expected = 'Guest Removals har feltene og valgene runbooken og webdelen bruker, versjonering, plass i venstremenyen og felt-ID-er som ikke finnes i Guest Requests. Kolonnene webdelen søker i, har indeks på begge listene. EnableGuestRemoval og EnableGuestAccountDeletion er false, og en oppgradering endrer dem ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-14'
            Level    = 'Static'
            Title    = 'ProcessGuestRemoval sletter kontoen bare når runbooken svarer at den kan slettes'
            Changes  = 'Ingenting'
            Expected = 'Kontoen slettes bare etter en fullført jobb med deleteAccount = true på den siste linjen, og med ID-en fra runbooken. Runbooken får verdiene triggeren leste. Feiler oppslaget av grupper, er gruppene ukjente og fjerningen fortsetter. Feiler slettingen, er status PartiallyRemoved.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-15'
            Level    = 'Static'
            Title    = 'Installasjonen har med alt for fjerning av gjester'
            Changes  = 'Ingenting'
            Expected = 'deploy.ps1 og Test-Installation.ps1 har listen, runbooken og Logic Appen. Tillatelsene settes også når områdetrinnet hoppes over. Mangler listen, hoppes bare ProcessGuestRemoval over, med en advarsel.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-16'
            Level    = 'Static'
            Title    = 'Brukerne kan legge til fjerninger, men ikke endre dem'
            Changes  = 'Ingenting'
            Expected = 'Alle som kan legge til i Guest Requests, kan legge til i Guest Removals. Bare eiere, medlemmer og tjenestekontoen kan endre. En ny kjøring endrer ingenting når tillatelsene er riktige, og gir ikke tilbake tilgang en administrator har fjernet. Fikk ingen nivået i den første kjøringen, gir den neste det.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-17'
            Level    = 'Static'
            Title    = 'Test-Installation.ps1 kontrollerer tillatelsene på Guest Removals'
            Changes  = 'Ingenting'
            Expected = 'MISSING når brukerne kan endre eller slette elementer eller listen arver tillatelser, WARNING når bestillergruppen ikke kan legge til, SKIPPED når listen ikke finnes.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-18'
            Level    = 'Static'
            Title    = 'Diagnosen fjerner fra delingslenker slik runbooken gjør'
            Changes  = 'Ingenting'
            Expected = 'Test-GuestRemoval.ps1 og RemoveGuestFromSite.ps1 kaller Remove-PnPGroupMember med -LoginName og -Group, og gruppen er en tall-ID.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-19'
            Level    = 'Static'
            Title    = 'ProcessGuestRequest skriver hvem gjesten er sammen med statusen'
            Changes  = 'Ingenting'
            Expected = 'Handlingen som setter Invited, setter også GuestId og InviteRedeemUrl fra invitasjonen, så en endring gjort underveis blir skrevet over. Handlingene som setter Failed etter invitasjonen, setter også GuestId.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-20'
            Level    = 'Static'
            Title    = 'ProcessGuests gir fra seg invitasjonslenken også når profilen ikke er fullstendig'
            Changes  = 'Ingenting'
            Expected = 'Tomme profilfelt sendes ikke, så det gjesten har fra før, blir stående. Kan ikke profilen skrives, får ProcessGuestRequest likevel GuestId og InviteRedeemUrl.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-21'
            Level    = 'Static'
            Title    = 'En invitasjon Entra ID avviser, gir årsaken på elementet'
            Changes  = 'Ingenting'
            Expected = 'ProcessGuests svarer med feilen fra Entra ID. Elementet får Failed med årsaken i ErrorMessage, og AddGuestToSite gir ingen tilgang.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-22'
            Level    = 'Static'
            Title    = 'RemoveGuestFromSite leser på nytt når SharePoint ikke svarer'
            Changes  = 'Ingenting'
            Expected = 'Runbooken prøver et lesekall opptil tre ganger. Svarer SharePoint aldri, feiler den uten å fjerne noe.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-23'
            Level    = 'Static'
            Title    = 'AddGuestToSite leser på nytt når SharePoint ikke svarer'
            Changes  = 'Ingenting'
            Expected = 'Runbooken prøver et lesekall opptil tre ganger. Svarer SharePoint aldri, feiler den uten å gi tilgang.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-24'
            Level    = 'Static'
            Title    = 'To samtidige fjerninger av samme gjest blir begge fullført'
            Changes  = 'Ingenting'
            Expected = 'Er gjesten alt borte fra området, får fjerningen Removed, og gjesten tas ut av den felles gjestegruppen. Står gjesten fortsatt i brukerlisten, blir resultatet PartiallyRemoved.'
            Cleanup  = 'Ingen'
            Guards   = @('#67')
        }
        @{
            Id       = 'STAT-GUEST-25'
            Level    = 'Static'
            Title    = 'En gjest Entra ID avviser, stopper ikke bestillingen'
            Changes  = 'Ingenting'
            Expected = 'ProcessProvisionRequest legger bare gjester med konto i gruppen. Bestillingen får Space Created, og StatusReason sier hvem som ikke ble invitert, og hvorfor. Ble alle invitert, blir StatusReason tømt. Andre feil i Invite_guests gir fortsatt Space Creation Failed.'
            Cleanup  = 'Ingen'
            Guards   = @('#130')
        }
        @{
            Id       = 'STAT-GUEST-26'
            Level    = 'Static'
            Title    = 'Hver gjest i bestillingen inviteres for seg'
            Changes  = 'Ingenting'
            Expected = 'ProcessProvisionRequest deler Guests ved semikolon og kaller ProcessGuests én gang per adresse.'
            Cleanup  = 'Ingen'
            Guards   = @('#130')
        }
        @{
            Id       = 'STAT-APPR-01'
            Level    = 'Static'
            Title    = 'ProcessProvisionRequest krever godkjenning i listen'
            Changes  = 'Ingenting'
            Expected = 'Verify_approval er det eneste steget som starter kjøringen. Den krever innholdsgodkjenning, godkjenningsstatus 0, Status Approved og uendret Modified, og ellers lager kjøringen ingenting.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-hqv3-3828-74v5')
        }
        @{
            Id       = 'STAT-APPR-02'
            Level    = 'Static'
            Title    = 'ProcessApprovalRequest godkjenner i listen som siste skriving'
            Changes  = 'Ingenting'
            Expected = 'Godkjenningen settes med ValidateUpdateListItem og _ModerationStatus 0, og ingen steg etter den skriver til bestillingen.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-hqv3-3828-74v5')
        }
        @{
            Id       = 'STAT-APPR-03'
            Level    = 'Static'
            Title    = 'Teams-malen kommer fra Teams Templates'
            Changes  = 'Ingenting'
            Expected = 'Malen slås opp uten OData-filter, TeamsTemplate fra bestillingen leses bare der, AdminCenterTemplate fra bestillingen leses ikke, og Clone_team bruker Template Id fra raden.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-hqv3-3828-74v5')
        }
        @{
            Id       = 'STAT-APPR-04'
            Level    = 'Static'
            Title    = 'deploy.ps1 sikrer Provisioning Requests også uten områdetrinnet'
            Changes  = 'Ingenting'
            Expected = 'SecureRequestsList kalles både når områdetrinnet kjører og når det hoppes over.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-hqv3-3828-74v5')
        }
        @{
            Id       = 'STAT-APPR-05'
            Level    = 'Static'
            Title    = 'Et svar på godkjenningen brukes bare mens bestillingen venter'
            Changes  = 'Ingenting'
            Expected = 'Etter et svar på kortet eller e-posten leses bestillingen på nytt. Er Status ikke Pending Approval, får den som svarte, en e-post, kjøringen stopper, og ingenting skrives til bestillingen. Tidsavbrudd og påminnelser gjør bare noe når bestillingen fortsatt venter på godkjenning.'
            Cleanup  = 'Ingen'
            Guards   = @('F25', 'GHSA-hqv3-3828-74v5')
        }
        @{
            Id       = 'STAT-APPR-06'
            Level    = 'Static'
            Title    = 'Kanal for godkjenning per type'
            Changes  = 'Ingenting'
            Expected = 'Typen slås opp i Provisioning Types på tittel og InternalTitle, uten OData-filter. Teams Channel ID og Teams Team ID på typen brukes foran innstillingene, og aldri verdier fra bestillingen. Feiler oppslaget, eller stemmer ikke typen, får bestillingen Not Submitted, og kjøringen stopper. deploy.ps1 sender med liste-ID-en.'
            Cleanup  = 'Ingen'
            Guards   = @('#136')
        }
        @{
            Id       = 'STAT-TI-01'
            Level    = 'Static'
            Title    = 'Test-Installation viser kanalen per type'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Typer med egen kanal vises med teamet de bruker. Et team uten kanal, og en kanal uten team, gir WARNING. Er PostToTeams av, sier sjekken at kanalene ikke brukes. SharePoint: approver gir MISSING bare for typer som mangler godkjenner.'
            Cleanup  = 'Ingen'
            Guards   = @('#136')
        }
        @{
            Id       = 'STAT-FP-01'
            Level    = 'Static'
            Title    = 'Forsiden ved ny installasjon'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'FrontPage.ps1 lager visningen (10 rader, sider), så siden, og gjør den til forside. Alle resultater er OK.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-02'
            Level    = 'Static'
            Title    = 'Oppgradering med endret Home.aspx'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Siden lages og blir forside, selv om Home.aspx er endret. Resultatet for forsiden er OK.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-03'
            Level    = 'Static'
            Title    = 'Oppgradering med visningen fra før'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Den eksisterende visningen brukes, og forsiden byttes.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-04'
            Level    = 'Static'
            Title    = 'Bestillingswebdelen mangler på den nye siden'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Siden legges i papirkurven, og forsiden byttes ikke. WARNING nevner Order (0 of 1) og FrontPage.ps1 -IsUpgrade. Visningen blir liggende.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-05'
            Level    = 'Static'
            Title    = 'FrontPage.ps1 -WhatIf'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Ingenting endres. Visning, side og forside gir hver sin INFO.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-06'
            Level    = 'Static'
            Title    = 'Siden finnes, men visningen er slettet'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Ingenting endres: siden er forside fra før. Siden er Kept, og visningen gir WARNING med FrontPage.ps1 -IsUpgrade.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-07'
            Level    = 'Static'
            Title    = 'Get-PnPPage feiler én gang'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Kundens side røres ikke: ingen sletting, ingen mal og ingen ny forside.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-08'
            Level    = 'Static'
            Title    = 'Område på et språk uten egne tekster'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Visningen heter «Simple view», og resultatet sier at tekstene for LCID 1033 er brukt.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-FP-09'
            Level    = 'Static'
            Title    = 'Malen kaster en feil, men siden er hel'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'WARNING med feilen fra malen, og forsiden byttes.'
            Cleanup  = 'Ingen'
            Guards   = @('#104')
        }
        @{
            Id       = 'STAT-VIEW-01'
            Level    = 'Static'
            Title    = 'Gamle standardvisninger fjernes før malen'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'BeforeTemplate fjerner AllItems, All Items og kopiene med (tilpasset), med sikkerhetskopi. Malens egen visning, skjulte visninger og visninger med andre navn blir stående. Én OK-linje.'
            Cleanup  = 'Ingen'
            Guards   = @('#119')
        }
        @{
            Id       = 'STAT-VIEW-02'
            Level    = 'Static'
            Title    = '-WhatIf fjerner ingen visninger'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Ingen visning fjernes, og ingen resultater.'
            Cleanup  = 'Ingen'
            Guards   = @('#119')
        }
        @{
            Id       = 'STAT-VIEW-03'
            Level    = 'Static'
            Title    = 'Én standardvisning på AllItems.aspx etter malen'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'AfterTemplate gir én OK-linje og fjerner ingenting.'
            Cleanup  = 'Ingen'
            Guards   = @('#119')
        }
        @{
            Id       = 'STAT-VIEW-04'
            Level    = 'Static'
            Title    = 'Feil adresse eller to standardvisninger etter malen'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'WARNING for hver liste: standardvisningen er ikke på AllItems.aspx, eller listen har to standardvisninger.'
            Cleanup  = 'Ingen'
            Guards   = @('#119')
        }
        @{
            Id       = 'STAT-VIEW-05'
            Level    = 'Static'
            Title    = 'Én visning per liste i malen'
            Changes  = 'Ingenting'
            Expected = 'Hver liste i @.xml har én visning med DefaultView="TRUE", standardnavnet som parameter og adressen AllItems.aspx.'
            Cleanup  = 'Ingen'
            Guards   = @('#119')
        }
        @{
            Id       = 'STAT-FP-10'
            Level    = 'Static'
            Title    = 'En urørt side med eldre design byttes ut'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'En side med eldre design i versjon 1.0 legges i papirkurven og lages på nytt med samme visning. Resultatet er OK og nevner designet.'
            Cleanup  = 'Ingen'
            Guards   = @('#110')
        }
        @{
            Id       = 'STAT-FP-11'
            Level    = 'Static'
            Title    = 'En endret side med eldre design beholdes'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'En side med eldre design som er endret på området (versjon 2.0), og som er forside, står urørt. INFO sier at -Replace bytter den ut.'
            Cleanup  = 'Ingen'
            Guards   = @('#110')
        }
        @{
            Id       = 'STAT-FP-12'
            Level    = 'Static'
            Title    = 'Teksten om hvem som kan bestille, lenker til bestillergruppen'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'RequestersText får en lenke til medlemssiden for gruppen Bestillingsportalen-bestillere. Teksten har ingen [group] og ingen " eller \ igjen.'
            Cleanup  = 'Ingen'
            Guards   = @('#110')
        }
        @{
            Id       = 'STAT-FP-13'
            Level    = 'Static'
            Title    = 'Uten bestillergruppen lenker teksten til tillatelsene'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Når gruppen ikke finnes, lenker teksten til user.aspx, med INFO. Siden lages likevel.'
            Cleanup  = 'Ingen'
            Guards   = @('#110')
        }
        @{
            Id       = 'STAT-FP-14'
            Level    = 'Static'
            Title    = 'Oppgradering med en annen side som forside'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Siden lages og blir forside i stedet for siden området hadde som forside. Resultatet for forsiden er OK.'
            Cleanup  = 'Ingen'
            Guards   = @('#125')
        }
        @{
            Id       = 'STAT-FP-15'
            Level    = 'Static'
            Title    = 'Siden finnes fra før og er ikke forside'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Siden blir forside uten å bli skrevet over: Set-PnPHomePage er det eneste kallet, og siden er Kept.'
            Cleanup  = 'Ingen'
            Guards   = @('#125')
        }
        @{
            Id       = 'STAT-FP-16'
            Level    = 'Static'
            Title    = 'FrontPage.ps1 -WhatIf når siden finnes'
            Changes  = 'Ingenting (falske PnP-kommandoer)'
            Expected = 'Ingenting endres. Forsiden gir INFO om at siden blir forside.'
            Cleanup  = 'Ingen'
            Guards   = @('#125')
        }
        @{
            Id       = 'STAT-TEAMS-01'
            Level    = 'Static'
            Title    = 'Teams-pakken har ingen jokertegn i validDomains'
            Changes  = 'Ingenting (pakken bygges i en midlertidig mappe)'
            Expected = 'PublishTeamsApp bygger bestillingsportalen-teams-app.zip med nøyaktig to domener i validDomains: tenantens egen SharePoint-vert og login.microsoftonline.com. Ingen jokertegn og ingen plassholder. Versjonen er de tre første delene av solution-versjonen, og ikonene ligger i zip-en.'
            Cleanup  = 'Ingen'
            Guards   = @('#128')
        }

        # ------------------------------------------------------------------
        # Install: leser bare.
        # ------------------------------------------------------------------
        @{
            Id       = 'INST-TI-01'
            Level    = 'Install'
            Title    = 'Test-Installation melder ingen MISSING'
            Changes  = 'Ingenting. Test-Installation.ps1 leser bare.'
            Expected = 'Exit-koden er 0, og sjekklisten har 0 MISSING.'
            Cleanup  = 'Ingen'
            Guards   = @('#91', 'F14')
            Minutes  = 3
            Source   = 'testplan 1.3.0, oppgave 1 og 3'
        }
        @{
            Id       = 'INST-GRP-01'
            Level    = 'Install'
            Title    = 'Bestillergruppen har riktige tillatelser'
            Changes  = 'Ingenting. Leser bare.'
            Expected = 'Gruppen Bestillingsportalen-bestillere finnes og har Lese på området og Bidra på Provisioning Requests og Guest Requests, men ikke Rediger eller mer.'
            Cleanup  = 'Ingen'
            Guards   = @('#110')
        }
        @{
            Id       = 'INST-SNAP-01'
            Level    = 'Install'
            Title    = 'Øyeblikksbilde før kjøringen'
            Changes  = 'Ingenting. Bildet lagres i rapportmappen.'
            Expected = 'Innstillinger, lister, kolonner og radene i Provisioning Types, Site Templates og Teams Templates er lest. De ni listene installasjonen skal ha, finnes.'
            Cleanup  = 'Ingen'
            Guards   = @('#94')
            Minutes  = 1
            Source   = 'kartlegg.ps1'
        }
        @{
            Id       = 'INST-SNAP-02'
            Level    = 'Install'
            Title    = 'Kjøringen etterlater installasjonen som den var'
            Changes  = 'Ingenting. Setter tilbake det kjøringen ikke har satt tilbake ennå, og leser så på nytt.'
            Expected = 'Innstillinger, lister, kolonner, typer, Site Templates, Teams Templates og sider er som før kjøringen. Bare rader GetTeamsTemplates eier, kan ha endret seg (INFO). Det kjøringen laget selv, telles ikke.'
            Cleanup  = 'Ingen'
            Guards   = @('testsettet')
            Minutes  = 1
            Source   = 'sammenlign.py'
        }
        @{
            Id       = 'INST-SEC-01'
            Level    = 'Install'
            Title    = 'Provisioning Requests har innholdsgodkjenning og elementnivåtillatelser'
            Changes  = 'Ingenting. Leser listeinnstillingene.'
            Expected = 'EnableModeration er på, utkast er synlige for alle som kan lese listen, ReadSecurity = 1 og WriteSecurity = 2.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-hqv3-3828-74v5')
            Minutes  = 1
        }
        @{
            Id       = 'INST-SEC-02'
            Level    = 'Install'
            Title    = 'Brukerne kan bare endre sine egne gjesteforespørsler'
            Changes  = 'Ingenting. Leser listeinnstillingene.'
            Expected = 'WriteSecurity = 2 på Guest Requests. Hoppes over når listen ikke finnes.'
            Cleanup  = 'Ingen'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
            Minutes  = 1
        }

        # ------------------------------------------------------------------
        # Provisioning: bestillinger med automatisk godkjenning. Mens de kjører, er
        # SiteClassifications, DefaultTeamSettings, UseNamingConventions og
        # ApplyClassificationToSpace satt for hele bestillingsportalen.
        # ------------------------------------------------------------------
        @{
            Id       = 'PROV-GROUP-01'
            Level    = 'Provisioning'
            Title    = 'Microsoft 365-gruppe med klasse, ApplyClassificationToSpace = false'
            Changes  = 'Lager en privat Microsoft 365-gruppe med område.'
            Expected = 'Space Created. Gruppen er privat og har ingen klasse; klassen står bare på bestillingen. Området har DefaultLCID og DefaultTimeZone.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager. Bestillingen blir stående.'
            Guards   = @('F8', '#98', '#93', '#88')
            Minutes  = 5
            Source   = 'testplan 1.3.0, B1 og F8'
        }
        @{
            Id       = 'PROV-GROUP-02'
            Level    = 'Provisioning'
            Title    = 'Gruppe uten språk og tidssone'
            Changes  = 'Lager en privat Microsoft 365-gruppe med område.'
            Expected = 'Space Created. Området får DefaultLCID og DefaultTimeZone.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#88')
            Minutes  = 5
            Source   = 'testplan 1.3.0, B4'
        }
        @{
            Id       = 'PROV-TEAM-01'
            Level    = 'Provisioning'
            Title    = 'Team uten mal får DefaultTeamSettings'
            Changes  = 'Lager et privat team.'
            Expected = 'Space Created. Teamet har allowCreateUpdateChannels = false og allowGiphy = false fra DefaultTeamSettings.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#85', 'F8')
            Minutes  = 10
            Source   = 'testplan 1.3.0, B1'
        }
        @{
            Id       = 'PROV-TEAM-02'
            Level    = 'Provisioning'
            Title    = 'Team fra en mal i Teams admin center'
            Changes  = 'Lager et privat team fra malen AdminCenterTemplateId.'
            Expected = 'Space Created. Teamet har kanalene fra malen, og DefaultTeamSettings gjelder over malen.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#85', '#89')
            Minutes  = 10
            Source   = 'testplan 1.3.0, B2'
        }
        @{
            Id       = 'PROV-SITE-01'
            Level    = 'Provisioning'
            Title    = 'Gruppeområde blir teamområde uten gruppe'
            Changes  = 'Lager et område uten gruppe.'
            Expected = 'Space Created, og området har malen STS#3.'
            Cleanup  = 'Området legges i papirkurven.'
            Guards   = @('F9', '#99')
            Minutes  = 5
            Source   = 'testplan 1.3.0, F9'
        }
        @{
            Id       = 'PROV-HUB-01'
            Level    = 'Provisioning'
            Title    = 'Gruppe koblet til en hub'
            Changes  = 'Lager en privat Microsoft 365-gruppe med område, koblet til huben HubSiteId. Hoppes over når HubSiteId ikke er satt.'
            Expected = 'Space Created uten «Cannot get site» i StatusReason, og området er koblet til huben.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#86')
            Minutes  = 5
            Source   = 'testplan 1.3.0, W1'
        }
        @{
            Id       = 'PROV-HUB-02'
            Level    = 'Provisioning'
            Title    = 'Hubens områdemal er kjørt når bestillingen er ferdig'
            Changes  = 'Ingenting utover PROV-HUB-01, som lager området. Hoppes over når HubSiteId ikke er satt, eller når huben ikke har noen områdemal.'
            Expected = 'Områdemalen har en registrert kjøring og ingen oppgave i kø. Er malen Prosjektområde, ligger oppsettsveiviseren på området nøyaktig én gang.'
            Cleanup  = 'Se PROV-HUB-01.'
            Guards   = @('#30', '#131')
        }
        @{
            Id       = 'PROV-NAME-01'
            Level    = 'Provisioning'
            Title    = 'Navnekonvensjon med prefiks og suffiks'
            Changes  = 'Lager en privat Microsoft 365-gruppe med område.'
            Expected = 'Space Created, og gruppenavnet er prefiks + tittel + suffiks fra bestillingen.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#89')
            Minutes  = 5
            Source   = 'testplan 1.3.0, W1 og W2'
        }
        @{
            Id       = 'PROV-CHAR-01'
            Level    = 'Provisioning'
            Title    = 'Spesialtegn i tittel og beskrivelse'
            Changes  = 'Lager en privat Microsoft 365-gruppe med område.'
            Expected = 'Space Created med anførselstegn, bakstrek, linjeskift og æøå. Gruppenavnet er likt tittelen.'
            Cleanup  = 'Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#92', '#93', 'F24')
            Minutes  = 5
            Source   = 'testplan 1.3.0, «Det som er mest sannsynlig å gå galt» punkt 4'
        }
        @{
            Id       = 'PROV-CLASS-01'
            Level    = 'Provisioning'
            Title    = 'Kommunikasjonsområde får klassen'
            Changes  = 'Lager et kommunikasjonsområde. ApplyClassificationToSpace er true mens det lages.'
            Expected = 'Space Created, og området har klassen fra bestillingen.'
            Cleanup  = 'Området legges i papirkurven.'
            Guards   = @('#93')
            Minutes  = 3
            Source   = 'testplan 1.3.0, B7'
        }
        @{
            Id       = 'PROV-CLASS-02'
            Level    = 'Provisioning'
            Title    = 'Område uten gruppe får klasse med Å'
            Changes  = 'Lager et område uten gruppe. ApplyClassificationToSpace er true mens det lages.'
            Expected = 'Space Created, og området har klassen med Å.'
            Cleanup  = 'Området legges i papirkurven.'
            Guards   = @('#93', 'F9')
            Minutes  = 3
            Source   = 'testplan 1.3.0, B5'
        }
        @{
            Id       = 'PROV-F10-01'
            Level    = 'Provisioning'
            Title    = 'Gruppe med klasse som ikke står i ClassificationList'
            Changes  = 'Bestiller en gruppe som skal feile. ApplyClassificationToSpace og EnableGroupLanguageRetry er true.'
            Expected = 'Space Creation Failed innen få minutter. StatusReason har Graph-feilen og hintet om ClassificationList, med klassen én gang. Ingen gruppe og ingen område er igjen.'
            Cleanup  = 'Ingenting skal være igjen. Ellers slettes gruppen eller området.'
            Guards   = @('F10', '#100', 'F8')
            Minutes  = 3
            Source   = 'resultater 1.3.0, F10 punkt 1'
        }
        @{
            Id       = 'PROV-F10-03'
            Level    = 'Provisioning'
            Title    = 'Kloning med klasse som ikke står i ClassificationList'
            Changes  = 'Legger inn en klonerad for teamet fra PROV-TEAM-01 i Teams Templates, og bestiller en kloning som skal feile.'
            Expected = 'Space Creation Failed innen få minutter, med «Failed to clone the team» i StatusReason. Ingen gruppe er igjen.'
            Cleanup  = 'Ingenting skal være igjen. Ellers slettes gruppen. Kloneraden i Teams Templates legges i papirkurven.'
            Guards   = @('F10', '#100', 'GHSA-hqv3-3828-74v5')
            Minutes  = 3
            Source   = 'resultater 1.3.0, F10 punkt 4'
        }
        @{
            Id       = 'PROV-APPR-02'
            Level    = 'Provisioning'
            Title    = 'Status Approved uten godkjenning i listen'
            Changes  = 'Lager en bestilling med Status Approved som ikke er godkjent i listen.'
            Expected = 'ProcessProvisionRequest stopper i Verify_approval med Cancelled. Bestillingen står fortsatt som Approved med godkjenningsstatus Venter, og ingen gruppe eller område er laget.'
            Cleanup  = 'Bestillingen settes til Rejected etter testen.'
            Guards   = @('GHSA-hqv3-3828-74v5')
            Minutes  = 3
        }
        @{
            Id       = 'PROV-APPR-03'
            Level    = 'Provisioning'
            Title    = 'Endring etter godkjenning i listen'
            Changes  = 'Godkjenner en bestilling i listen og endrer den etterpå til Status Approved, som bestilleren kan.'
            Expected = 'Endringen setter godkjenningsstatusen tilbake til Venter, og kjøringen stopper i Verify_approval uten å lage noe.'
            Cleanup  = 'Bestillingen settes til Rejected etter testen.'
            Guards   = @('GHSA-hqv3-3828-74v5')
            Minutes  = 3
        }
        @{
            Id       = 'PROV-TMPL-01'
            Level    = 'Provisioning'
            Title    = 'Teams-mal som ikke står i Teams Templates'
            Changes  = 'Bestiller et team med en mal-ID som ikke finnes i listen.'
            Expected = 'Space Creation Failed innen få minutter med Teams Templates i StatusReason. Ingen gruppe er laget.'
            Cleanup  = 'Ingenting skal være igjen.'
            Guards   = @('GHSA-hqv3-3828-74v5')
            Minutes  = 3
        }
        @{
            Id       = 'PROV-SYNC-01'
            Level    = 'Provisioning'
            Title    = 'GetTeamsTemplates to ganger'
            Changes  = 'Legger inn en klonerad og en rad for en mal som ikke finnes, gir malen AdminCenterTemplateId et prefiks, og kjører GetTeamsTemplates. Synkroniseringen sletter også andre rader for maler Teams ikke har lenger.'
            Expected = 'Kjøring 1 sletter nøyaktig radene med AdminCenterTemplate = true som Graph ikke har. Kloneraden og prefikset blir stående. Kjøring 2 sletter ingenting.'
            Cleanup  = 'Kloneraden legges i papirkurven, og prefikset settes tilbake.'
            Guards   = @('F12', 'F3', '#101')
            Minutes  = 5
            Source   = 'resultater 1.3.0, F12 og S3'
        }
        @{
            Id       = 'PROV-SYNC-02'
            Level    = 'Provisioning'
            Title    = 'GetSiteTemplates beholder en PnP-rad'
            Changes  = 'Legger inn en rad uten SiteTemplateId i Site Templates, og kjører GetSiteTemplates.'
            Expected = 'Raden finnes etter kjøringen.'
            Cleanup  = 'Raden legges i papirkurven.'
            Guards   = @('#84')
            Minutes  = 5
            Source   = 'testplan 1.3.0, S1'
        }
        @{
            Id       = 'PROV-SYNC-03'
            Level    = 'Provisioning'
            Title    = 'SyncGroupSettings og SiteClassifications'
            Changes  = 'Kjører SyncGroupSettings.'
            Expected = 'Med tom ClassificationList i Entra ID står SiteClassifications urørt. Har listen verdier, får SiteClassifications de samme.'
            Cleanup  = 'SiteClassifications settes tilbake.'
            Guards   = @('#93')
            Minutes  = 3
            Source   = 'testplan 1.3.0, S2'
        }
        @{
            Id       = 'PROV-DTS-01'
            Level    = 'Provisioning'
            Title    = 'Ugyldig DefaultTeamSettings'
            Changes  = 'Setter DefaultTeamSettings til ugyldig JSON i ca. 2 minutter. Alle teambestillinger feiler så lenge.'
            Expected = 'Teambestillingen får Space Creation Failed med «Invalid DefaultTeamSettings» i StatusReason, før gruppen lages.'
            Cleanup  = 'Innstillingen settes tilbake med en gang.'
            Guards   = @('#85')
            Tags     = @('Disruptive')
            Minutes  = 2
            Source   = 'testplan 1.3.0, B3'
        }
        @{
            Id       = 'PROV-APPR-01'
            Level    = 'Provisioning'
            Title    = 'Godkjenning uten mottaker'
            Changes  = 'Tømmer ApproverEmail og setter PostToTeams til false i ca. 2 minutter. Bestillinger som venter på godkjenning så lenge, blir Not Submitted.'
            Expected = 'Bestillingen blir Not Submitted, ikke Rejected. Comments begynner med «Godkjenningen kunne ikke sendes».'
            Cleanup  = 'Innstillingene settes tilbake med en gang. Bestillingen blir stående som Not Submitted.'
            Guards   = @('#87')
            Tags     = @('Disruptive')
            Minutes  = 2
            Source   = 'testplan 1.3.0, A4'
        }
        @{
            Id       = 'PROV-F10-02'
            Level    = 'Provisioning'
            Title    = 'Klasse utenfor ClassificationList uten runbooken'
            Changes  = 'Setter EnableGroupLanguageRetry til false i ca. 2 minutter. Grupper som bestilles så lenge, lages uten språkrunbooken.'
            Expected = 'Space Creation Failed med «Failed to create the Microsoft 365 group», Graph-feilen og hintet om ClassificationList.'
            Cleanup  = 'Innstillingen settes tilbake med en gang.'
            Guards   = @('F10', '#100')
            Tags     = @('Disruptive')
            Minutes  = 2
            Source   = 'resultater 1.3.0, F10 punkt 3'
        }
        @{
            Id       = 'PROV-USER-01'
            Level    = 'Provisioning'
            Title    = 'En eier med en annen e-postadresse enn påloggingsnavnet blir funnet'
            Changes  = 'Bestiller en gruppe der eieren har en annen e-postadresse enn påloggingsnavnet, og en der eieren er en gjest.'
            Expected = 'Begge bestillingene blir Space Created, og eieren står som eier av gruppen.'
            Cleanup  = 'Gruppene og bestillingene slettes.'
            Guards   = @('#124')
            Planned  = $true
            Source   = 'PR #124: testtenanten trenger en bruker med en annen e-postadresse enn påloggingsnavnet'
        }
        @{
            Id       = 'PROV-USER-02'
            Level    = 'Provisioning'
            Title    = 'En eier eller et medlem som ikke finnes, gir Space Creation Failed med årsak'
            Changes  = 'Bestiller en gruppe med en eier, og en med et medlem, som er slettet fra Entra ID etter at bestillingen ble lagt inn.'
            Expected = 'Begge bestillingene blir Space Creation Failed, og StatusReason har feilmeldingen fra oppslaget. Ingen gruppe blir opprettet.'
            Cleanup  = 'Bestillingene slettes.'
            Guards   = @('#124')
            Planned  = $true
            Source   = 'PR #124: krever en bruker som kan slettes mens bestillingen venter'
        }
        @{
            Id       = 'PROV-TW-01'
            Level    = 'Provisioning'
            Title    = 'Klasse som står i ClassificationList'
            Changes  = 'Legger klassene fra Classifications til ClassificationList i Entra ID for hele tenanten i ca. 5 minutter, og lager en gruppe.'
            Expected = 'Space Created, og gruppen har klassen med Å.'
            Cleanup  = 'ClassificationList settes tilbake i finally. Gruppen slettes og kan gjenopprettes i 30 dager.'
            Guards   = @('#93', 'F10')
            Tags     = @('TenantWide')
            Minutes  = 5
            Source   = 'testplan 1.3.0, B6a'
        }
        @{
            Id       = 'PROV-TW-02'
            Level    = 'Provisioning'
            Title    = 'Klasse utenfor en ClassificationList med verdier'
            Changes  = 'Bestiller en gruppe som skal feile, mens ClassificationList har verdier.'
            Expected = 'Space Creation Failed innen få minutter, med Graph-feilen og hintet om ClassificationList.'
            Cleanup  = 'Ingenting skal være igjen. Ellers slettes gruppen.'
            Guards   = @('F10', '#100')
            Tags     = @('TenantWide')
            Minutes  = 3
            Source   = 'testplan 1.3.0, B6b'
        }
        @{
            Id       = 'PROV-TW-03'
            Level    = 'Provisioning'
            Title    = 'Test-Installation med like klasselister og æøå'
            Changes  = 'Kjører Test-Installation.ps1 mens ClassificationList og SiteClassifications er like og ApplyClassificationToSpace er true.'
            Expected = 'Punktet for klassifisering er OK, ikke MISSING. Å leses riktig fra Azure CLI.'
            Cleanup  = 'Ingen'
            Guards   = @('F14', '#102')
            Tags     = @('TenantWide')
            Minutes  = 3
            Source   = 'resultater 1.3.0, F14 (ikke testet da)'
        }

        # ------------------------------------------------------------------
        # Guests: gjester inn og ut, mot testtenanten. Se planen i docs/superpowers/plans.
        # ------------------------------------------------------------------
        @{
            Id       = 'GUEST-INV-01'
            Level    = 'Guests'
            Title    = 'Ny gjest får konto, gruppe og gjestegruppe'
            Changes  = 'Inviterer testgjester til område A og C.'
            Expected = 'Invited. GuestId er kontoen i Entra ID. Gjesten er i gruppen og i gjestegruppen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 12
        }
        @{
            Id       = 'GUEST-INV-02'
            Level    = 'Guests'
            Title    = 'Gjest som fantes fra før, beholder kontoen sin'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Invited, med tom InviteRedeemUrl og GuestId til kontoen som fantes.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-INV-03'
            Level    = 'Guests'
            Title    = 'Samme adresse en gang til finner den samme kontoen'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Invited, med samme GuestId og tom InviteRedeemUrl. Adresser med pluss blir funnet igjen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 4
        }
        @{
            Id       = 'GUEST-INV-04'
            Level    = 'Guests'
            Title    = 'Invitasjon til et område bestilleren ikke eier, blir avvist'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Failed. Ingen konto blir laget.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-INV-05'
            Level    = 'Guests'
            Title    = 'En endret GuestId blir skrevet over'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Når invitasjonen er ferdig, er GuestId riktig igjen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-INV-06'
            Level    = 'Guests'
            Title    = 'En gjest Entra ID avviser, gir Failed med årsaken'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'ErrorMessage har årsaken fra Entra ID. GuestId fra et tidligere forsøk står fortsatt. Ingen konto er laget.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#130')
        }
        @{
            Id       = 'GUEST-INV-07'
            Level    = 'Guests'
            Title    = 'En invitasjon med bare fornavn blir ferdig'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Gjesten får konto med fornavnet og en invitasjonslenke. Etternavn og selskap er tomme.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#130')
        }
        @{
            Id       = 'GUEST-ORD-01'
            Level    = 'Guests'
            Title    = 'En bestilling med gjester blir ferdig, også når én blir avvist'
            Changes  = 'Bestiller et område med to nye gjester og én adresse i tenantens eget domene, som Entra ID avviser.'
            Expected = 'Bestillingen får Space Created. De to gyldige gjestene er med i gruppen. StatusReason har den avviste adressen og årsaken fra Entra ID.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#130')
        }
        @{
            Id       = 'GUEST-ABU-01'
            Level    = 'Guests'
            Title    = 'En som ikke eier området, kan ikke fjerne gjester der'
            Changes  = 'Legger falske elementer i Guest Removals og Guest Requests.'
            Expected = 'Failed. Gjesten har samme tilgang som før.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 12
        }
        @{
            Id       = 'GUEST-ABU-02'
            Level    = 'Guests'
            Title    = 'En ansatt kan ikke fjernes'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Failed: bare gjester kan fjernes.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-03'
            Level    = 'Guests'
            Title    = 'Tittelen må være den samme gjesten som GuestUserId'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Failed. Ingen av de to gjestene mister tilgang.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-04'
            Level    = 'Guests'
            Title    = 'Ingenting fjernes når fjerning er slått av'
            Changes  = 'Slår av fjerning.'
            Expected = 'Failed: fjerning er ikke slått på.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 4
        }
        @{
            Id       = 'GUEST-ABU-05'
            Level    = 'Guests'
            Title    = 'Den som skrev i loggen, kan ikke endre eller slette'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Begge deler blir nektet av SharePoint.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-06'
            Level    = 'Guests'
            Title    = 'Et element som sier Removed fra starten, starter ingen jobb'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Ingen kjøring av ProcessGuestRemoval, og elementet er sist skrevet av den som laget det.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-07'
            Level    = 'Guests'
            Title    = 'Adresser som ikke er et vanlig område, blir avvist'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Failed for Bestillingsportalen selv, en annen tenant, OneDrive og tekst som ikke er en adresse.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-09'
            Level    = 'Guests'
            Title    = 'En bestiller kan ikke utgi seg for en eier når hen inviterer'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'SharePoint beholder Author. Invitasjonen feiler, og ingen konto blir laget.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-10'
            Level    = 'Guests'
            Title    = 'En bestiller kan ikke utgi seg for en eier når hen fjerner'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'SharePoint beholder Author. Fjerningen feiler, og gjesten beholder tilgangen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ABU-11'
            Level    = 'Guests'
            Title    = 'En ukjent konto-ID med adressen til en annen gjest gir ikke Removed'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'PartiallyRemoved med beskjed om at en annen konto har samme adresse. Gjesten beholder tilgangen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#130')
        }
        @{
            Id       = 'GUEST-REM-01'
            Level    = 'Guests'
            Title    = 'Fjernet fra én gruppe, beholder den andre'
            Changes  = 'Inviterer og fjerner testgjester på område A, B og C.'
            Expected = 'Removed. Ute av gruppen, fortsatt i den andre, og meldingen nevner den.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 20
        }
        @{
            Id       = 'GUEST-REM-02'
            Level    = 'Guests'
            Title    = 'Fjernet fra hele området, med grupper, direkte tilgang og en fil'
            Changes  = 'Gir en testgjest direkte tilgang til område A og en fil.'
            Expected = 'Removed. Ute av området, filen og gjestegruppen. Kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-REM-03'
            Level    = 'Guests'
            Title    = 'Gjest på to områder beholder det andre og gjestegruppen'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Removed. Beholder område C og gjestegruppen. Meldingen røper ikke navnet på område C.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-REM-04'
            Level    = 'Guests'
            Title    = 'Fjernet fra det siste området, også ute av gjestegruppen'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Removed. Også ute av gjestegruppen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 6
        }
        @{
            Id       = 'GUEST-REM-05'
            Level    = 'Guests'
            Title    = 'Gjest som bare er i Microsoft 365-gruppen'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Removed. Ute av gruppen. Kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-REM-06'
            Level    = 'Guests'
            Title    = 'Område uten Microsoft 365-gruppe'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Removed. Ute av området og gjestegruppen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-REM-07'
            Level    = 'Guests'
            Title    = 'En fjernet gjest kan inviteres på nytt'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Invited. Gjesten er tilbake i gruppen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-REM-08'
            Level    = 'Guests'
            Title    = 'Å fjerne to ganger er ikke en feil'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Removed den andre gangen også. Kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-REM-09'
            Level    = 'Guests'
            Title    = 'Store bokstaver og skråstrek i adressen gir samme resultat'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Removed, og ute av området.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ERR-01'
            Level    = 'Guests'
            Title    = 'En ny invitasjon mens fjerningen pågår, gir den tilgangen den skal'
            Changes  = 'Fjerner og inviterer samtidig.'
            Expected = 'Ute av område A, inne på område C og fortsatt i gjestegruppen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Minutes  = 18
        }
        @{
            Id       = 'GUEST-ERR-02'
            Level    = 'Guests'
            Title    = 'To like fjerninger samtidig blir begge ferdige'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Ingen av dem er Failed. Gjesten er ute, og kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-ERR-03'
            Level    = 'Guests'
            Title    = 'To eiere fjerner den samme gjesten samtidig'
            Changes  = 'Bruker testgjestene og testområdene.'
            Expected = 'Ingen av dem er Failed. Gjesten er ute av begge områdene.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
        }
        @{
            Id       = 'GUEST-MAN-01'
            Level    = 'Guests'
            Title    = 'Gjesten mister området og delte lenker'
            Changes  = 'Deler to filer med en testgjest.'
            Expected = 'Gjesten kan ikke åpne området eller noen av de to lenkene etter fjerningen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('Attended')
            Minutes  = 20
        }
        @{
            Id       = 'GUEST-MAN-02'
            Level    = 'Guests'
            Title    = 'Webdelen viser listen, de tre valgene og historikken'
            Changes  = 'Legger webdelen på en side på område A.'
            Expected = 'Listen, dialogen, historikken og bryteren per område virker.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('Attended')
            Minutes  = 10
        }
        @{
            Id       = 'GUEST-MAN-03'
            Level    = 'Guests'
            Title    = 'Et vanlig medlem ser ikke listen'
            Changes  = 'Gjør Eier 2 til medlem av område A.'
            Expected = 'Listen vises ikke.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('Attended')
            Minutes  = 5
        }
        @{
            Id       = 'GUEST-DEL-01'
            Level    = 'Guests'
            Title    = 'Kontoen slettes når eieren eier alle områdene'
            Changes  = 'Sletter kontoen til en testgjest.'
            Expected = 'Removed. Kontoen ligger blant slettede brukere.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
            Minutes  = 30
        }
        @{
            Id       = 'GUEST-DEL-02'
            Level    = 'Guests'
            Title    = 'Kontoen består når gjesten har tilgang til et område eieren ikke eier'
            Changes  = 'Ber om å slette en testgjest.'
            Expected = 'PartiallyRemoved med Kontakt administrator. Ute av A, fortsatt på C. Kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-DEL-03'
            Level    = 'Guests'
            Title    = 'En konto som fantes fra før, består'
            Changes  = 'Ber om å slette gjesten som fantes fra før.'
            Expected = 'PartiallyRemoved. Kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-DEL-04'
            Level    = 'Guests'
            Title    = 'Kontoen består når gjesten når et annet område via gruppen til området'
            Changes  = 'Gir gruppen til område A tilgang til område C.'
            Expected = 'PartiallyRemoved. Kontoen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-DEL-05'
            Level    = 'Guests'
            Title    = 'Kontoen består når en mislykket invitasjon ga tilgang'
            Changes  = 'Setter en invitasjon fra kjøringen til Failed.'
            Expected = 'PartiallyRemoved. Kontoen og tilgangen til område C består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-DEL-06'
            Level    = 'Guests'
            Title    = 'Kontoen består når gjesten er i en gruppe eieren ikke eier'
            Changes  = 'Lager en Microsoft 365-gruppe.'
            Expected = 'PartiallyRemoved. Kontoen og medlemskapet i den andre gruppen består.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-DEL-07'
            Level    = 'Guests'
            Title    = 'Kontoen består når sletting er slått av'
            Changes  = 'Slår av sletting.'
            Expected = 'Failed: sletting er ikke slått på. Gjesten beholder tilgangen.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-DEL-08'
            Level    = 'Guests'
            Title    = 'En slettet konto kan gjenopprettes'
            Changes  = 'Gjenoppretter kontoen fra GUEST-DEL-01.'
            Expected = 'Kontoen finnes igjen. Rapporten viser hvilken tilgang som fulgte med.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
        }
        @{
            Id       = 'GUEST-ABU-08'
            Level    = 'Guests'
            Title    = 'En forfalsket invitasjon gir ikke sletting av en konto som fantes fra før'
            Changes  = 'Ber om å slette gjesten som fantes fra før.'
            Expected = 'Kontoen består, også når eieren prøver å tilbakedatere elementet.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('AccountDeletion')
            Minutes  = 6
        }
        @{
            Id       = 'GUEST-ERR-04'
            Level    = 'Guests'
            Title    = 'En feil i gruppeoppslaget stopper ikke fjerningen'
            Changes  = 'Ødelegger Get_guest_groups i ProcessGuestRemoval mens tilfellet kjører.'
            Expected = 'Removed. Kjøringen er Succeeded, og Catch er hoppet over.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('Disruptive')
            Minutes  = 14
        }
        @{
            Id       = 'GUEST-ERR-05'
            Level    = 'Guests'
            Title    = 'Invitasjonen beholder riktig GuestId når e-posten feiler'
            Changes  = 'Ødelegger Send_guest_invitation_email i ProcessGuestRequest mens tilfellet kjører.'
            Expected = 'Failed, men med riktig GuestId, og gjesten har tilgang.'
            Cleanup  = 'Testgjester, områder og grupper slettes og kan gjenopprettes i 30 dager. Elementene går i papirkurven.'
            Guards   = @('#67')
            Tags     = @('Disruptive')
        }
        # ------------------------------------------------------------------
        # Upgrade og Manual: planlagt, ikke automatisert ennå.
        # ------------------------------------------------------------------
        @{
            Id       = 'UPG-PEND-01'
            Level    = 'Upgrade'
            Title    = 'Bestilling som venter på godkjenning gjennom oppgraderingen'
            Changes  = 'Installerer forrige release og oppgraderer.'
            Expected = 'Bestillingen kan godkjennes etter oppgraderingen og blir Space Created.'
            Cleanup  = 'Gruppen slettes.'
            Guards   = @('#94')
            Planned  = $true
            Source   = 'testplan 1.3.0, A0'
        }
        @{
            Id       = 'UPG-POST-01'
            Level    = 'Upgrade'
            Title    = 'Opprydningsskriptet ved oppgradering'
            Changes  = 'Oppgraderer to ganger.'
            Expected = 'Første gang fjernes det PostDeploy-filen lister, etter sikkerhetskopi. Andre gang finnes ingenting å fjerne, og ingenting feiler.'
            Cleanup  = 'Ingen'
            Guards   = @('#94')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 2 og 3'
        }
        @{
            Id       = 'UPG-KEEP-01'
            Level    = 'Upgrade'
            Title    = 'Egne verdier beholdes'
            Changes  = 'Oppgraderer en installasjon med egne verdier.'
            Expected = 'DefaultLCID, DefaultTimeZone, SiteClassifications, prefiks og suffiks på Teams-maler og PnP-rader i Site Templates er som før. Øyeblikksbildene før og etter er like utenom det oppgraderingen skal endre.'
            Cleanup  = 'Ingen'
            Guards   = @('#94', '#84')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 3 steg 4'
        }
        @{
            Id       = 'UPG-VIEW-01'
            Level    = 'Upgrade'
            Title    = 'Listevisninger ved oppgradering fra 1.2.0'
            Changes  = 'Oppgraderer fra 1.2.0.'
            Expected = 'Hver liste har én standardvisning med malens tittel. F20 er ikke rettet ennå.'
            Cleanup  = 'Ingen'
            Guards   = @('#97', 'F20')
            Planned  = $true
            Source   = 'resultater 1.3.0, F20'
        }
        @{
            Id       = 'MAN-APPR-01'
            Level    = 'Manual'
            Title    = 'Godkjenning med Teams-kort'
            Changes  = 'Bestiller med PostToTeams = true.'
            Expected = 'Kortet viser klasse og ekstern deling, tegn er escapet, og godkjenning med kommentar gir Space Created og svarkort.'
            Cleanup  = 'Gruppen slettes.'
            Guards   = @('#87', '#90', '#92', '#93')
            Planned  = $true
            Source   = 'testplan 1.3.0, A1'
        }
        @{
            Id       = 'MAN-APPR-02'
            Level    = 'Manual'
            Title    = 'Avvisning i Teams krever begrunnelse'
            Changes  = 'Bestiller med PostToTeams = true og HideSiteClassifications = true.'
            Expected = 'Kortet har ingen klasse, krever begrunnelse ved avvisning, og avvisningen gir Rejected med begrunnelsen i Comments.'
            Cleanup  = 'Ingen'
            Guards   = @('#92', '#93')
            Planned  = $true
            Source   = 'testplan 1.3.0, A2'
        }
        @{
            Id       = 'MAN-APPR-03'
            Level    = 'Manual'
            Title    = 'Godkjenning i e-post'
            Changes  = 'Bestiller med PostToTeams = false.'
            Expected = 'E-posten går til ApproverEmail med klasse og ekstern deling. Godkjenning gir godkjenningsstatus Godkjent i listen og Space Created.'
            Cleanup  = 'Gruppen slettes.'
            Guards   = @('#87', '#90', '#94', 'GHSA-hqv3-3828-74v5')
            Planned  = $true
            Source   = 'testplan 1.3.0, A3'
        }
        @{
            Id       = 'MAN-WP-01'
            Level    = 'Manual'
            Title    = 'Webdelen: hub, prefiks og klassefelt'
            Changes  = 'Bestiller i webdelen.'
            Expected = 'Klassefeltet er obligatorisk, språk og tidssone vises med navn, prefikset vises, og området kobles til huben.'
            Cleanup  = 'Gruppen slettes.'
            Guards   = @('#86', '#89', '#93')
            Planned  = $true
            Source   = 'testplan 1.3.0, W1'
        }
        @{
            Id       = 'MAN-WP-02'
            Level    = 'Manual'
            Title    = 'Webdelen: Teams-mal med prefiks'
            Changes  = 'Bestiller i webdelen med en mal fra Teams admin center.'
            Expected = 'Navnet får malens prefiks, og teamet lages fra malen.'
            Cleanup  = 'Gruppen slettes.'
            Guards   = @('#89', 'F15', 'F16')
            Planned  = $true
            Source   = 'testplan 1.3.0, W2'
        }
        @{
            Id       = 'MAN-WP-03'
            Level    = 'Manual'
            Title    = 'Webdelen: språk og tidssone'
            Changes  = 'Endrer DefaultLCID og DefaultTimeZone, og bestiller i webdelen.'
            Expected = 'Skjemaet viser de nye verdiene som låste felt, og området får dem. Med allowRegionalChoice kan feltene endres.'
            Cleanup  = 'Innstillingene settes tilbake, og området slettes.'
            Guards   = @('#88')
            Planned  = $true
            Source   = 'testplan 1.3.0, W3'
        }
        @{
            Id       = 'MAN-PART-01'
            Level    = 'Manual'
            Title    = 'Samarbeidsparter: eier av partgruppen'
            Changes  = 'Oppretter en part med Ny part.'
            Expected = 'Partgruppen eies av eiergruppen, ikke av den som opprettet den.'
            Cleanup  = 'Parten slettes.'
            Guards   = @('F17', '#103')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 9 punkt 2.2'
        }
        @{
            Id       = 'MAN-PART-02'
            Level    = 'Manual'
            Title    = 'Samarbeidsparter: en avbrutt part kan fullføres'
            Changes  = 'Avbryter Ny part mens biblioteket lages, og kjører Ny part på nytt med samme navn, type og kode.'
            Expected = 'Parten fullføres: riktig tittel, egne tillatelser, Bidra og menylenke. Samme navn med en annen type stoppes.'
            Cleanup  = 'Parten slettes.'
            Guards   = @('F18', '#103')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 9 punkt 2.14'
        }
        @{
            Id       = 'MAN-PART-03'
            Level    = 'Manual'
            Title    = 'Samarbeidsparter: resten av testplanen'
            Changes  = 'Oppretter og endrer parter.'
            Expected = 'Punktene 2.1–2.27 i testplanen for Samarbeidsparter.'
            Cleanup  = 'Partene slettes.'
            Guards   = @('#58', 'F19')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 9'
        }
        @{
            Id       = 'MAN-GUEST-01'
            Level    = 'Manual'
            Title    = 'Gjester og medlem uten eierrett'
            Changes  = 'Inviterer testkontoer som gjester.'
            Expected = 'Punktene 2.8, 2.17 og 3.x i testplanen for Samarbeidsparter.'
            Cleanup  = 'Gjestene fjernes.'
            Guards   = @('#58')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 9 steg 2 og 3'
        }
        @{
            Id       = 'MAN-APPR-04'
            Level    = 'Manual'
            Title    = 'En vanlig bruker setter Status til Approved'
            Changes  = 'En bruker med Bidra endrer sin egen bestilling til Status Approved, og prøver å godkjenne den i listen.'
            Expected = 'Brukeren får ikke godkjent bestillingen i listen, og den blir ikke provisjonert. En eier som godkjenner den i listen, får den provisjonert.'
            Cleanup  = 'Bestillingen settes til Rejected.'
            Guards   = @('GHSA-hqv3-3828-74v5')
            Planned  = $true
            Source   = 'PR-en for GHSA-hqv3-3828-74v5, testplanen'
        }
        @{
            Id       = 'MAN-GUEST-02'
            Level    = 'Manual'
            Title    = 'Gjesteinvitasjon med eier og medlem'
            Changes  = 'Inviterer en testkonto som gjest, først som eier av området og så som medlem.'
            Expected = 'Eieren ser webdelen, og gjesten får tilgang. Medlemmet ser ikke webdelen, og en forespørsel medlemmet legger inn i listen, får status Failed med en ErrorMessage om at bare eiere kan invitere. Et medlem med Bidra får ikke satt Author med ValidateUpdateListItem.'
            Cleanup  = 'Gjesten fjernes.'
            Guards   = @('GHSA-gh2j-hpwr-4jjg')
            Planned  = $true
            Source   = 'PR-en for GHSA-gh2j-hpwr-4jjg, «Ikke testet»'
        }
        @{
            Id       = 'MAN-TEAMS-01'
            Level    = 'Manual'
            Title    = 'Kortene og bestillingsskjemaet i Teams-klientene'
            Changes  = 'Ingenting nytt.'
            Expected = 'Kortene er lesbare i PC, nett og mobil, i lyst, mørkt og høykontrast tema. Bestillingsskjemaet i Teams-appen laster den nye koden.'
            Cleanup  = 'Ingen'
            Guards   = @('#92')
            Planned  = $true
            Source   = 'testplan 1.3.0, oppgave 10'
        }
    )
}
