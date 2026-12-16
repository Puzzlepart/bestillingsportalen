# What ListViews.ps1 needs to know about the standard view of the lists on the
# provisioning site. See ListViews.ps1 and 'Listevisninger' in Upgrade.md.
@{
    # SharePoint's own title for the standard view of a new list and of a new library, by
    # the site's language (LCID). The template gives its view the same title, so PnP
    # replaces SharePoint's view instead of adding one more.
    Languages        = @{
        1044 = @{ ListViewTitle = 'Alle elementer'; LibraryViewTitle = 'Alle dokumenter' }
        1033 = @{ ListViewTitle = 'All Items'; LibraryViewTitle = 'All Documents' }
    }

    # A site in another language gets the English titles. SharePoint's own standard view
    # then stays next to the template's.
    FallbackLanguage = 1033

    # Titles earlier versions of the template gave the view: 'All Items' (until March
    # 2025), 'Alle elementer' (March 2025 - January 2026), 'AllItems' (from January 2026)
    # and 'All Documents' (the PnP Templates library, all along). 'All Teams' and 'All Log
    # Entries' were the standard views of Teams Governance and Governance Log before they
    # followed this convention.
    FormerTitles     = @('AllItems', 'All Items', 'Alle elementer', 'All Documents', 'All Teams', 'All Log Entries')

    # Before 1.3.0 was released, a changed standard view was kept as
    # '<title> (tilpasset)' or '<title> (customized)', perhaps followed by a number. The
    # upgrade removes these copies too.
    KeptSuffixes     = @('tilpasset', 'customized')
}
