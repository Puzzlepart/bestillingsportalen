# Eksempel på oppsett for integrasjonstestene. Kopier filen til tests.local.psd1 i samme
# mappe og fyll ut verdiene for testtenanten. git ignorerer tests.local*.psd1, og
# tenant-detaljer skal aldri inn i repoet. Se README.md.
#
# Bare en testtenant: aldri en kundetenant eller et produksjonsmiljø. Testene lager grupper,
# team og områder, og endrer innstillinger i Provisioning Request Settings mens de kjører.
@{
    # Sett til $true når verdiene under er for en testtenant
    IsTestTenant              = $false

    # Tenant-ID-en i Entra ID. Testene stopper hvis PnP eller Azure CLI er logget inn i en
    # annen tenant.
    TenantId                  = '00000000-0000-0000-0000-000000000000'

    # Navnet foran .sharepoint.com
    TenantName                = 'contoso'

    # Bestillingsportalen-området
    SiteUrl                   = 'https://contoso.sharepoint.com/sites/bestillingsportalen'

    # Klient-ID-en til appen PnP.PowerShell logger inn med (Connect-PnPOnline -ClientId)
    PnPClientId               = '00000000-0000-0000-0000-000000000000'

    # Abonnementet og ressursgruppen med Logic Apps og Automation-kontoen
    SubscriptionId            = '00000000-0000-0000-0000-000000000000'
    ResourceGroup             = 'rg-bestillingsportalen'
    AutomationAccount         = 'bestillingsportalen-auto'

    # Parameterfilen fra installasjonen, for Test-Installation.ps1. En relativ sti regnes fra
    # denne mappen.
    ParametersPath            = '..\..\Source\Scripts\parameters-contoso.json'

    # En egen mappe for Azure CLI, så standardoppsettet ditt (~/.azure) ikke endres.
    # Logg inn én gang med: $env:AZURE_CONFIG_DIR = '<mappen>'; az login --tenant <TenantId>
    AzureConfigDir            = '~/.azure-bestillingsportalen-test'

    # PnP.PowerShell 3.2 eller nyere. Tom: Import-Module PnP.PowerShell
    PnPModulePath             = ''

    # $true: Connect-PnPOnline -PersistLogin, så du slipper å logge inn for hvert område
    PnPPersistLogin           = $false

    # En hub i testtenanten for PROV-HUB-01. Tom: testen hoppes over.
    HubSiteId                 = ''

    # En mal i Teams admin center for PROV-TEAM-02
    AdminCenterTemplateId     = 'com.microsoft.teams.template.ManageAnEvent'

    # Klassene testene bestiller med. Den første må ha en norsk bokstav, som Å i Åpen.
    Classifications           = @('Åpen', 'Intern', 'Fortrolig')

    # Flere parametere til Test-Installation.ps1, for eksempel @('-SkipTeamsApp')
    TestInstallationArguments = @()

    # Hvor lenge en bestilling får bruke før testen gir opp
    OrderTimeoutMinutes       = 40

    # --- Bare for nivået Guests ---
    # To vanlige brukere (brukernavn i Entra ID) som kan bestille, men ikke er administrator av
    # Bestillingsportalen. Testene ber deg logge inn som begge.
    Owner1                    = 'eier1@contoso.com'
    Owner2                    = 'eier2@contoso.com'

    # Adressene til nye testgjester, med {0} foran @. Testene setter inn kjørings-ID og et navn.
    # Entra ID avviser adresser med +. Bruk et domene utenfor tenanten som dere har kontroll over.
    GuestAddressPattern       = 'navn-{0}@example.com'

    # En gjest som finnes i tenanten fra før, og som kan mistes. Aldri en konto noen bruker.
    # Tom: tilfellene som trenger den, hoppes over.
    ExistingGuestAddress      = ''
}
