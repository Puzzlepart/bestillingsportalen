# What FrontPage.ps1 needs to make the front page of the provisioning site from
# Templates/FrontPage.xml. See FrontPage.ps1 and 'Forsiden' in Configuration-guide.md.
@{
    # The page the template makes, in Site Pages. It is made once and never overwritten -
    # except a page in an older design that no one has changed, see Layouts. Home.aspx is
    # never changed.
    PageName            = 'Bestillingsportalen.aspx'

    # The design FrontPage.xml makes, and the layout of each design: '<section type>:
    # <background>:<web parts>' for each section, top to bottom (background 0 none, 1 neutral,
    # 2 soft, 3 strong). A page with the layout of an older design that is still at version
    # 1.0 - published once by FrontPage.ps1 and never edited - gets the new design at the next
    # deploy. A page that has been edited keeps its design until FrontPage.ps1 -Replace.
    # When FrontPage.xml gets a new layout, add it here with the next number.
    Design              = 3
    Layouts             = @{
        1 = 'TwoColumnLeft:0:Text,QuickLinks|OneColumn:0:Order|TwoColumnLeft:0:List,QuickLinks'
        2 = 'OneColumn:3:Text|TwoColumnLeft:0:Text,Order|ThreeColumn:2:Text,QuickLinks,QuickLinks|OneColumn:0:List'
        3 = 'OneColumn:3:Text|TwoColumnLeft:0:Text,Order|ThreeColumn:2:Text,QuickLinks,QuickLinks,Text|OneColumn:0:List'
    }

    # A site in another language gets the English texts. bestillingsportalen.no is only in
    # Norwegian, so the links go to the Norwegian pages in every language.
    FallbackLanguage    = 1033

    # The web parts the page must have, by component id, and how many of each. Text is a
    # text web part: the banner, how to order, the text about Prosjektportalen and who can
    # order. A web part the template could not add - most often the order web part, before
    # its package is deployed and published in the app catalog - leaves the page with fewer.
    RequiredWebParts    = @{
        Order      = 'e88cea29-09a0-4ce4-a38c-e0d74b65f619'
        List       = 'f92bf067-bc19-489e-a556-7fe95f508720'
        QuickLinks = 'c70391ea-0b10-4ee9-b2b4-006d3fcad0cd'
    }
    RequiredCounts      = @{ Text = 4; Order = 1; List = 1; QuickLinks = 2 }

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
    # JSON, so they must not contain " or \. FrontPageBanner, FrontPageIntro, ProjectsText and
    # RequestersText are the HTML of the text web parts. In RequestersText, FrontPage.ps1 puts
    # a link to the group for the people who order where [group] is. RequestersGroup is the
    # name of that group: deploy.ps1 makes it, with RequestersGroupDescription (see
    # EnsureRequestersGroup in deploy.ps1). The type Prosjektområde has that name on every
    # site, also in English.
    Languages           = @{
        1044 = @{
            ViewTitle      = 'Enkel visning'
            FrontPageTitle = 'Bestillingsportalen'
            FrontPageBanner = '<h2>Bestillingsportalen</h2><p>Her bestiller du team i Teams, prosjektområder, SharePoint-områder og grupper.</p>'
            FrontPageIntro = '<h3>Slik bestiller du</h3><p>Bruk bestillingsknappen, velg typen du trenger, og fyll ut skjemaet. Noen typer må godkjennes før området lages.</p><p>Nederst på siden ser du de siste bestillingene og hvor langt de har kommet.</p>'
            ProjectsText   = '<h3>Prosjekter i Prosjektportalen</h3><p>Bruker dere Prosjektportalen, velger du typen Prosjektområde når du bestiller. Området er laget for Prosjektportalen og bygger på prosjektveiviseren.</p>'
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
            RequestersText = '<h4>Hvem kan bestille?</h4><p>Legg inn dem som skal kunne bestille, i gruppen [group]. Da kan de sende inn bestillinger og gjesteinvitasjoner. Du kan også legge inn en gruppe fra Entra ID, for eksempel alle ansatte.</p>'
            RequestersGroup = 'Bestillingsportalen-bestillere'
            RequestersGroupDescription = 'De som kan bestille i Bestillingsportalen. Gruppen har lesetilgang til området og kan legge inn bestillinger og gjesteinvitasjoner.'
        }
        1033 = @{
            ViewTitle      = 'Simple view'
            FrontPageTitle = 'Bestillingsportalen'
            FrontPageBanner = '<h2>Bestillingsportalen</h2><p>Here you order teams in Teams, project sites, SharePoint sites and groups.</p>'
            FrontPageIntro = '<h3>How to order</h3><p>Use the order button, choose the type you need, and fill in the form. Some types must be approved before the space is created.</p><p>At the bottom of the page you see the latest requests and how far they have come.</p>'
            ProjectsText   = '<h3>Projects in Prosjektportalen</h3><p>If your organisation uses Prosjektportalen, choose the type Prosjektområde when you order. The space is made for Prosjektportalen and is based on the project wizard.</p>'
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
            RequestersText = '<h4>Who can order?</h4><p>Add the people who should be able to order to the group [group]. They can then send requests and guest invitations. You can also add a group from Entra ID, such as all employees.</p>'
            RequestersGroup = 'Bestillingsportalen Requesters'
            RequestersGroupDescription = 'The people who can order in Bestillingsportalen. The group can read the site and add requests and guest invitations.'
        }
    }
}
