xquery version "3.1";

(:
Leert die Auftragsqueue eines Mandanten.
Ohne Mandant passiert nichts: die Queue ist nicht global und nicht pro Jahr.
Kein Scheduler-Eingriff.
:)

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";

let $tenant := normalize-space(try { string(request:get-attribute('tenant')) } catch * { '' })
return
	if (not(matches($tenant, '^[A-Za-z0-9][A-Za-z0-9._-]{0,80}$'))) then
		<error>Mandant fehlt. Die Auftragsqueue wird nur für einen Mandanten geleert.</error>
	else
		di:clear-tenant-queue('/db/apps/docman/data', $tenant)
