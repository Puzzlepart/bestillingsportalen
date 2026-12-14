/** TypeId of SP.RequestContext, whose static property Current is the start of every CSOM path. */
const REQUEST_CONTEXT_TYPE_ID = '{3747adcd-a3c3-41b9-bfab-4a64dd2f1e0a}'

/**
 * CSOM request that sets a site group's owner to another site group and saves
 * it: web.SiteGroups.GetById(groupId).Owner = web.SiteGroups.GetById(ownerId).
 * REST has no way to do this: SetUserAsOwner answers 200 but leaves the owner
 * unchanged when the new owner is a group.
 */
export const buildSetGroupOwnerXml = (groupId: number, ownerId: number): string =>
  '<Request xmlns="http://schemas.microsoft.com/sharepoint/clientquery/2009" ' +
  'SchemaVersion="15.0.0.0" LibraryVersion="16.0.0.0" ApplicationName="Bestillingsportalen">' +
  '<Actions>' +
  '<SetProperty Id="1" ObjectPathId="5" Name="Owner"><Parameter ObjectPathId="6" /></SetProperty>' +
  '<Method Name="Update" Id="2" ObjectPathId="5" />' +
  '</Actions>' +
  '<ObjectPaths>' +
  `<StaticProperty Id="3" TypeId="${REQUEST_CONTEXT_TYPE_ID}" Name="Current" />` +
  '<Property Id="4" ParentId="3" Name="Web" />' +
  '<Property Id="7" ParentId="4" Name="SiteGroups" />' +
  `<Method Id="5" ParentId="7" Name="GetById"><Parameters><Parameter Type="Number">${Math.trunc(groupId)}</Parameter></Parameters></Method>` +
  `<Method Id="6" ParentId="7" Name="GetById"><Parameters><Parameter Type="Number">${Math.trunc(ownerId)}</Parameter></Parameters></Method>` +
  '</ObjectPaths>' +
  '</Request>'
