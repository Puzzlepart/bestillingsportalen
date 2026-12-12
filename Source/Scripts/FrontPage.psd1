# What FrontPage.ps1 needs to make the front page of the provisioning site from
# Templates/FrontPage.xml. See FrontPage.ps1 and 'Forsiden' in Configuration-guide.md.
@{
    # The page the template makes, in Site Pages. It is made once and never overwritten.
    # Home.aspx is never changed.
    PageName            = 'Bestillingsportalen.aspx'

    # A site in another language gets the English texts. bestillingsportalen.no is only in
    # Norwegian, so the links go to the Norwegian pages in every language.
    FallbackLanguage    = 1033

    # The web parts the page must have, by component id, and how many of each. Text is the
    # text web part with the introduction. A web part the template could not add - most
    # often the order web part, before its package is deployed and published in the app
    # catalog - leaves the page with fewer.
    RequiredWebParts    = @{
        Order      = 'e88cea29-09a0-4ce4-a38c-e0d74b65f619'
        List       = 'f92bf067-bc19-489e-a556-7fe95f508720'
        QuickLinks = 'c70391ea-0b10-4ee9-b2b4-006d3fcad0cd'
    }
    RequiredCounts      = @{ Text = 1; Order = 1; List = 1; QuickLinks = 2 }

    # The web parts on SharePoint's own Home.aspx of a new group site: News, Site activity,
    # Quick links and Document library. On an upgrade the new page becomes the front page
    # only if Home.aspx is the front page and still has exactly these, and no text.
    DefaultHomeWebParts = @(
        '8c88f208-6c77-4bdb-86a0-0c47b4316588'
        'eb95c819-ab8f-4689-bd03-0c2d65d47b1f'
        'c70391ea-0b10-4ee9-b2b4-006d3fcad0cd'
        'f92bf067-bc19-489e-a556-7fe95f508720'
    )

    # The view the list web part on the page shows: the newest requests first. It sorts by
    # ID, which is always indexed, so it also works on a list with more than 5 000 items.
    # FrontPage.ps1 makes it once, with the title ViewTitle below, and never again: the
    # list template does not have it, because PnP would delete and make it again at each
    # deploy, and the web part would lose it.
    View                = @{
        List     = 'Provisioning Requests'
        Fields   = @('LinkTitle', 'Status', 'SpaceType', 'Created')
        Query    = '<OrderBy><FieldRef Name="ID" Ascending="FALSE" /></OrderBy>'
        RowLimit = 10
    }

    # FrontPage.ps1 and Test-Installation.ps1 warn with this when the page is there, but the
    # view its list web part shows is no longer in the list. The view is checked by id, so
    # a view that was only renamed is fine. Nothing is made again by itself.
    ViewGoneMessage     = 'The view the list on the front page uses is gone. Choose another view in the web part, or move the page to the recycle bin and run FrontPage.ps1 -IsUpgrade again.'

    # The texts on the page, by the site's language (LCID). They go into the web parts'
    # JSON, so they must not contain " or \. FrontPageIntro is the HTML of the text web part.
    Languages           = @{
        1044 = @{
            ViewTitle      = 'Enkel visning'
            FrontPageTitle = 'Bestillingsportalen'
            FrontPageIntro = '<h2>Velkommen til Bestillingsportalen</h2><p>Her bestiller du nye områder i Microsoft 365: team i Teams, SharePoint-områder og grupper. Velg typen du trenger, fyll ut skjemaet og send bestillingen. Noen typer må godkjennes før området lages.</p><p>Nederst på siden ser du de siste bestillingene og hvor langt de har kommet.</p>'
            LinksTitle     = 'Les mer på bestillingsportalen.no'
            LinkAbout      = 'Om Bestillingsportalen'
            LinkGuide      = 'Brukerveiledning'
            LinkDocs       = 'Dokumentasjon'
            LinkChangelog  = 'Endringslogg'
            LinkIssues     = 'Meld feil eller ønsker'
            AdminTitle     = 'Administrasjon'
            LinkRequests   = 'Bestillinger'
            LinkTypes      = 'Typer'
            LinkSettings   = 'Innstillinger'
            RecentTitle    = 'Siste bestillinger'
        }
        1033 = @{
            ViewTitle      = 'Simple view'
            FrontPageTitle = 'Bestillingsportalen'
            FrontPageIntro = '<h2>Welcome to Bestillingsportalen</h2><p>Here you order new spaces in Microsoft 365: teams in Teams, SharePoint sites and groups. Choose the type you need, fill in the form and send the request. Some types must be approved before the space is created.</p><p>At the bottom of the page you see the latest requests and how far they have come.</p>'
            LinksTitle     = 'Read more at bestillingsportalen.no'
            LinkAbout      = 'About Bestillingsportalen'
            LinkGuide      = 'User guide'
            LinkDocs       = 'Documentation'
            LinkChangelog  = 'Change log'
            LinkIssues     = 'Report an issue'
            AdminTitle     = 'Administration'
            LinkRequests   = 'Requests'
            LinkTypes      = 'Provisioning types'
            LinkSettings   = 'Settings'
            RecentTitle    = 'Recent requests'
        }
    }
}
