# What 1.3.0 removes from an existing installation: settings, columns, a list and a
# Logic App that nothing reads any more. 1.3.0.ps1 removes them; Test-Installation.ps1
# warns about anything still left. New installations never get them - the PnP template
# and the ARM templates no longer contain them. See 'Oppgradere til 1.3.0' in Upgrade.md.
@{
    SettingsList = 'Provisioning Request Settings'

    # Rows in the settings list. None of them is read by the web part, the Logic Apps,
    # the runbooks or the scripts.
    Settings     = @(
        'AdminGroupId'
        'AllowHubJoin'
        'AppPriAccentColor'
        'AppSecAccentColor'
        'CustomBlockedWords'
        'CustomerLogo'
        'DefaultSiteTemplateItemId'
        'DefaultTeamsTemplateItemId'
        'DisableApprovalNotifications'
        'EnableBusinessUnits'
        'EnableBusinessUnitsApproval'
        'HideDataClassification'
        'HideExternalSharing'
        'HideSiteTemplate'
        'RequireRetentionLabel'
        'RequireSensitivityLabel'
        'RequireSiteTemplate'
        'RequireTeamsTemplate'
        'ShowCustomerLogo'
        'SiteClassifications'
        'TenantURL'
    )

    # Columns nothing reads or writes. Removed in this order: the BusinessUnit lookup
    # goes before the Business Units list it points at.
    Fields       = @(
        @{ List = 'Provisioning Request Settings'; Field = 'BlockedWordsValue' }
        @{ List = 'Provisioning Request Settings'; Field = 'LogoImage' }
        @{ List = 'Provisioning Requests'; Field = 'BusinessUnit' }
        @{ List = 'Provisioning Requests'; Field = 'HubSiteJustification' }
        @{ List = 'Provisioning Requests'; Field = 'RequirementIds' }
        @{ List = 'Provisioning Types'; Field = 'LearnVideoURL' }
        @{ List = 'Provisioning Types'; Field = 'WebTemplateId' }
        @{ List = 'Site Templates'; Field = 'Enabled' }
        @{ List = 'Site Templates'; Field = 'VisibleTo' }
        @{ List = 'Hub Sites'; Field = 'Enabled' }
        @{ List = 'Hub Sites'; Field = 'isPP365' }
        @{ List = 'Hub Sites'; Field = 'Owner' }
        @{ List = 'Hub Sites'; Field = 'SecondOwner' }
        @{ List = 'Teams Templates'; Field = 'TeamId' }
        @{ List = 'Teams Templates'; Field = 'PrefixAttribute' }
        @{ List = 'Teams Templates'; Field = 'PrefixText' }
        @{ List = 'Teams Templates'; Field = 'PrefixUseAttribute' }
        @{ List = 'Teams Templates'; Field = 'SuffixAttribute' }
        @{ List = 'Teams Templates'; Field = 'SuffixText' }
        @{ List = 'Teams Templates'; Field = 'SuffixUseAttribute' }
    )

    # Lists. Business Units: the web part has no business unit field, so the approvers
    # in it were only used for orders created outside the web part.
    Lists        = @(
        'Business Units'
    )

    # Logic Apps in the installation's resource group. SyncGroupSettings only wrote the
    # CustomBlockedWords and SiteClassifications rows above.
    LogicApps    = @(
        'SyncGroupSettings'
    )
}
