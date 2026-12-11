# What ListViews.ps1 needs to know about the standard view of the lists on the
# provisioning site. See ListViews.ps1 and 'Listevisninger' in Upgrade.md.
@{
    # SharePoint's own title for the standard view of a new list and of a new library, by
    # the site's language (LCID). The template gives its view the same title, so PnP
    # replaces SharePoint's view instead of adding one more. KeptSuffix is added to the
    # title of a view that has been changed, when the template is about to replace it.
    Languages        = @{
        1044 = @{ ListViewTitle = 'Alle elementer'; LibraryViewTitle = 'Alle dokumenter'; KeptSuffix = 'tilpasset' }
        1033 = @{ ListViewTitle = 'All Items'; LibraryViewTitle = 'All Documents'; KeptSuffix = 'customized' }
    }

    # A site in another language gets the English titles. SharePoint's own standard view
    # then stays next to the template's.
    FallbackLanguage = 1033

    # Titles earlier versions of the template gave the view: 'All Items' (until March
    # 2025), 'Alle elementer' (March 2025 - January 2026), 'AllItems' (from January 2026)
    # and 'All Documents' (the PnP Templates library, all along).
    FormerTitles     = @('AllItems', 'All Items', 'Alle elementer', 'All Documents')

    # Every view below pages by 30 rows, as the views in the template.
    RowLimit         = 30

    # SharePoint's standard view of a new list and of a new library. A query that is
    # empty counts as sorting by ID, which is what SharePoint does without one.
    SharePointViews  = @{
        List    = @(
            @{ Fields = 'LinkTitle'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
            @{ Fields = 'Attachments, LinkTitle'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
        )
        Library = @(
            @{ Fields = 'DocIcon, LinkFilename, Modified, Editor'; Query = '<OrderBy><FieldRef Name="FileLeafRef" /></OrderBy>' }
        )
    }

    # Every view each list has had in the template, newest first, taken from the git
    # history of Source/Templates up to December 2026. A view the template made with one
    # of these definitions is the template's own, whatever it is called.
    #
    # Changing the columns, the query or the row limit of a view in the template? Add the
    # view as it was before the change here. Otherwise the next upgrade takes the old view
    # for one a customer has changed, and keeps it under a new name next to the new one.
    TemplateViews    = @{
        'Provisioning Requests'         = @(
            @{ Fields = 'ID, LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, Approver, SiteURL, SpaceType, SpaceTypeInternal, Owners, Members, RequestedBy, RequestedSource, Teamify, Classification, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, ExpirationDate, SpaceImage, Prefix, Suffix, SiteTemplate, TeamsTemplate, ApplyPnPTemplate, JoinHub, HubSite, HubSiteTitle, ParentSite' }
            @{ Fields = 'ID, LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, Approver, SiteURL, SpaceType, SpaceTypeInternal, Owners, Members, RequestedBy, RequestedSource, Teamify, Classification, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, ExpirationDate, SpaceImage, Prefix, Suffix, SiteTemplate, TeamsTemplate, ApplyPnPTemplate, JoinHub, HubSite, HubSiteTitle, ParentSite, BusinessUnit' }
            @{ Fields = 'ID, LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, Approver, SiteURL, SpaceType, SpaceTypeInternal, Owners, Members, RequestedBy, RequestedSource, Teamify, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, ExpirationDate, SpaceImage, Prefix, Suffix, SiteTemplate, TeamsTemplate, ApplyPnPTemplate, JoinHub, HubSite, HubSiteTitle, ParentSite' }
            @{ Fields = 'ID, LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, Approver, SiteURL, SpaceType, SpaceTypeInternal, Owners, Members, RequestedBy, RequestedSource, Teamify, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, ExpirationDate, SpaceImage, Prefix, Suffix, SiteTemplate, TeamsTemplate, ApplyPnPTemplate, JoinHub, HubSite, HubSiteTitle, ParentSite, BusinessUnit' }
            @{ Fields = 'ID, LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, Approver, SiteURL, SpaceType, SpaceTypeInternal, Owners, Members, RequestedBy, RequestedSource, Teamify, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, ExpirationDate, SpaceImage, Prefix, Suffix, SiteTemplate, TeamsTemplate, ApplyPnPTemplate, JoinHub, HubSite, HubSiteTitle, BusinessUnit' }
            @{ Fields = 'ID, LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, SiteURL, SpaceType, SpaceTypeInternal, Owners, Members, RequestedBy, RequestedSource, Teamify, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, ExpirationDate, SpaceImage, Prefix, Suffix, SiteTemplate, TeamsTemplate, ApplyPnPTemplate, JoinHub, HubSite, HubSiteTitle, BusinessUnit' }
            @{ Fields = 'LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, SpaceType, Owners, Members, SiteURL, RequestedSource, RequestedBy, Teamify, SensitivityLabelName, SensitivityLabelLibraryName, RetentionLabelName, Guests, InternalChannel, ReadOnlyGroup, ExpirationDate, SpaceImage, Metadata, Prefix, Suffix, BusinessUnit' }
            @{ Fields = 'LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, SpaceType, Owners, Members, SiteURL, RequestedSource, RequestedBy, Teamify, SensitivityLabelName, RetentionLabelName, Guests, InternalChannel, ReadOnlyGroup, ExpirationDate, SpaceImage, Metadata, Prefix, Suffix, BusinessUnit' }
            @{ Fields = 'LinkTitle, Description, BusinessJustification, Status, ApprovedDate, Comments, SpaceType, Owners, Members, SiteURL, RequestedSource, RequestedBy, Teamify, SensitivityLabelName, RetentionLabelName, Guests, InternalChannel, ReadOnlyGroup, ExpirationDate, SpaceImage, Metadata, Prefix, Suffix' }
            @{ Fields = 'LinkTitle, SpaceDisplayName, Description, BusinessJustification, Requirements, SpaceType, Owners, Members, RequestedBy, RequestedSource, Visibility, ConfidentialData, ExternalSharingRequired, ExternalSharingJustification, SiteURL, Teamify, JoinHub, HubSiteTitle, Status, Comments, ApprovedDate, SpaceImage, Metadata' }
            @{ Fields = 'LinkTitle, SpaceDisplayName, Description, BusinessJustification, Requirements, SpaceType, Owners, Members, RequestedBy, RequestedSource, Visibility, ConfidentialData, ExternalSharingRequired, ExternalSharingJustification, SiteURL, Teamify, JoinHub, HubSiteTitle, Status, Comments, ApprovedDate' }
            @{ Fields = 'LinkTitle, SpaceDisplayName, Description, BusinessJustification, Requirements, SpaceType, Owners, Members, Visibility, ConfidentialData, ExternalSharingRequired, ExternalSharingJustification, SiteURL, Teamify, JoinHub, HubSiteTitle, Status, Comments, ApprovedDate' }
            @{ Fields = 'LinkTitle, SpaceDisplayName, Description, BusinessJustification, Requirements, SpaceType, Owners, Members, Visibility, ConfidentialData, ExternalSharingRequired, ExternalSharingJustification, SiteURL, SiteTemplateTitle, TeamsTemplateTitle, JoinHub, HubSiteTitle, Status, Comments, ApprovedDate' }
        )
        'Provisioning Types'            = @(
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, Image, Icon, PrefixText, SuffixText, InternalTitle, TemplateId, JoinHub, DefaultHub, Teamify, TeamsChannelID, VisibleTo, ManagedPath, DefaultVisibility, DefaultConfidentialData, DefaultMetadata, ExternalSharing, DefaultSensitivityLabel, DefaultSensitivityLabelLibrary, DefaultRetentionLabel, PrefixUseAttribute, PrefixAttribute, SuffixUseAttribute, SuffixAttribute' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, Image, Icon, PrefixText, SuffixText, InternalTitle, TemplateId, WebTemplateId, JoinHub, DefaultHub, Teamify, TeamsChannelID, VisibleTo, ManagedPath, DefaultVisibility, DefaultConfidentialData, DefaultMetadata, ExternalSharing, DefaultSensitivityLabel, DefaultSensitivityLabelLibrary, DefaultRetentionLabel, LearnVideoURL, PrefixUseAttribute, PrefixAttribute, SuffixUseAttribute, SuffixAttribute' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, Image, Icon, PrefixText, SuffixText, InternalTitle, TemplateId, WebTemplateId, JoinHub, DefaultHub, Teamify, TeamsChannelID, VisibleTo, ManagedPath, DefaultVisibility, DefaultConfidentialData, ExternalSharing, DefaultSensitivityLabel, DefaultSensitivityLabelLibrary, DefaultRetentionLabel, LearnVideoURL, PrefixUseAttribute, PrefixAttribute, SuffixUseAttribute, SuffixAttribute' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, Image, Icon, PrefixText, SuffixText, InternalTitle, TemplateId, WebTemplateId, JoinHub, DefaultHub, TeamsChannelID, VisibleTo, ManagedPath, DefaultVisibility, DefaultConfidentialData, ExternalSharing, DefaultSensitivityLabel, DefaultSensitivityLabelLibrary, DefaultRetentionLabel, LearnVideoURL, PrefixUseAttribute, PrefixAttribute, SuffixUseAttribute, SuffixAttribute' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, TemplateId, Image, WebTemplateId, LearnVideoURL, Icon, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute, VisibleTo, InternalTitle, ManagedPath, DefaultVisibility, DefaultConfidentialData, ExternalSharing, DefaultHub, DefaultSensitivityLabel, DefaultSensitivityLabelLibrary, DefaultRetentionLabel, TeamsChannelID' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, TemplateId, Image, WebTemplateId, LearnVideoURL, Icon, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute, VisibleTo, InternalTitle, ManagedPath, DefaultVisibility, DefaultConfidentialData, ExternalSharing, DefaultHub, DefaultSensitivityLabel, DefaultSensitivityLabelLibrary, DefaultRetentionLabel' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, TemplateId, Image, WebTemplateId, LearnVideoURL, Icon, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute, VisibleTo, InternalTitle, ManagedPath, DefaultVisibility, DefaultConfidentialData, ExternalSharing, DefaultHub, DefaultSensitivityLabel, DefaultRetentionLabel' }
            @{ Fields = 'SortOrder, LinkTitle, Description, Allowed, TemplateId, Image, WebTemplateId, LearnVideoURL, Icon, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute, VisibleTo, InternalTitle, ManagedPath, DefaultVisibility, DefaultConfidentialData' }
            @{ Fields = 'LinkTitle, Description, Allowed, TemplateId, Image, WebTemplateId, LearnVideoURL, Icon, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute, VisibleTo, InternalTitle, ManagedPath, DefaultVisibility, DefaultConfidentialData' }
        )
        'Provisioning Request Settings' = @(
            @{ Fields = 'LinkTitle, Description, Value, PrefixAttribute, SuffixAttribute, PrefixText, SuffixText, PrefixUseAttribute, SuffixUseAttribute, ExternalSharingSetting, BlockedWordsValue' }
            @{ Fields = 'LinkTitle, Description, Value, PrefixAttribute, SuffixAttribute, PrefixText, SuffixText, PrefixUseAttribute, SuffixUseAttribute, ExternalSharingSetting, BlockedWordsValue, LogoImage' }
            @{ Fields = 'LinkTitle, Description, Value, PrefixAttribute, SuffixAttribute, PrefixText, SuffixText, PrefixUseAttribute, SuffixUseAttribute, ExternalSharingSetting' }
            @{ Fields = 'LinkTitle, Description, Value, PrefixAttribute, SuffixAttribute, PrefixText, SuffixText, PrefixUseAttribute, SuffixUseAttribute, ExternalSharingSetting, BlockedWordsValue, LogoImage, PowerAppOnly' }
        )
        'Site Templates'                = @(
            @{ Fields = 'LinkTitle, Description, SiteTemplateId, PreviewImage, WebTemplate, Store, ApplyPnPTemplate, PnPTemplateURL, ThemeName' }
            @{ Fields = 'LinkTitle, Description, SiteTemplateId, PreviewImage, WebTemplate, Store, Enabled, ApplyPnPTemplate, PnPTemplateURL, ThemeName, VisibleTo' }
        )
        'Teams Templates'               = @(
            @{ Fields = 'LinkTitle, ID, TemplateId, Description, AdminCenterTemplate, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
            @{ Fields = 'LinkTitle, ID, TemplateId, TeamId, Description, AdminCenterTemplate, PrefixText, PrefixUseAttribute, PrefixAttribute, SuffixText, SuffixUseAttribute, SuffixAttribute'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
            @{ Fields = 'LinkTitle, ID, TemplateId, Description, AdminCenterTemplate'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
        )
        'Hub Sites'                     = @(
            @{ Fields = 'LinkTitle, HubSiteId'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
            @{ Fields = 'LinkTitle, HubSiteId, Owner, SecondOwner, isPP365, Enabled'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
            @{ Fields = 'LinkTitle, HubSiteId, Owner, SecondOwner, Enabled'; Query = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
        )
        'Guest Requests'                = @(
            @{ Fields = 'ID, LinkTitle, FirstName, LastName, Company, Status, SiteUrl, SiteTitle, M365GroupRole, SPGroupAction, SPGroupName, SPPermissionLevel, GuestId, ErrorMessage, RequestedBy, Created'; Query = '<OrderBy><FieldRef Name="Created" Ascending="FALSE" /></OrderBy>' }
            @{ Fields = 'ID, LinkTitle, Status, SiteUrl, SiteTitle, M365GroupRole, SPGroupAction, SPGroupName, SPPermissionLevel, GuestId, ErrorMessage, RequestedBy, Created'; Query = '<OrderBy><FieldRef Name="Created" Ascending="FALSE" /></OrderBy>' }
            @{ Fields = 'ID, LinkTitle, Status, SiteUrl, SiteTitle, GuestId, ErrorMessage, RequestedBy, Created'; Query = '<OrderBy><FieldRef Name="Created" Ascending="FALSE" /></OrderBy>' }
        )
        'IP Labels'                     = @(
            @{ Fields = 'LinkTitle, LabelName, LabelId, LabelDescription, Enabled, IsLibrary' }
            @{ Fields = 'LinkTitle, LabelName, LabelId, LabelDescription, Enabled' }
        )
        'Locales'                       = @(
            @{ Fields = 'LinkTitle, LCID' }
        )
        'Time Zones'                    = @(
            @{ Fields = 'LinkTitle, TimeZoneId' }
        )
        'Retention Labels'              = @(
            @{ Fields = 'LinkTitle, LabelName, LabelDescription' }
        )
        'PnP Templates'                 = @(
            @{ Fields = 'DocIcon, LinkFilename, Modified, Editor'; Query = '<OrderBy><FieldRef Name="FileLeafRef" /></OrderBy>' }
        )
    }
}
