xquery version "3.1";

(:
Status oder Leeren der Document-Intelligence-Queue eines Mandanten.
Der Scheduler wird nicht angefasst: ein laufender Tick darf nicht per
delete-scheduled-job aus dem Plan genommen werden.
Aufruf per util:eval. Attribute: tenant, action (status|clear).
:)

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";

let $tenant := normalize-space(try { string(request:get-attribute('tenant')) } catch * { '' })
let $action := normalize-space(try { string(request:get-attribute('action')) } catch * { 'status' })
return
	if (not(matches($tenant, '^[A-Za-z0-9][A-Za-z0-9._-]{0,80}$'))) then
		<error>Mandant fehlt.</error>
	else if ($action = 'clear') then
		di:clear-tenant-queue('/db/apps/docman/data', $tenant)
	else
		di:tenant-queue-status('/db/apps/docman/data', $tenant)
