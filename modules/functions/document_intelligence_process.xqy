xquery version "3.1";

(:
Hintergrundjob für Document Intelligence.
Muss setuid admin und für guest lesbar sein: rwsr-xr-x.
Mit unschedule=false geplant, damit ein Fehler den Job nicht beendet.
:)

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";

try {
	let $home := '/db/apps/docman/data'
	let $path := $home || '/document-intelligence-status.xml'
	let $status := if (doc-available($path)) then doc($path)/* else ()
	let $state := string($status/@state)
	let $at := di:millis($status/@at)
	let $fresh := $at != '' and $at > di:millis(current-dateTime() - xs:dayTimeDuration('PT10M'))
	let $busy := $fresh and $state = ('read', 'busy', 'tick')
	(: Kurz nach einer Datei nicht sofort die nächste starten.
	   In der Lücke kommen Mandantenliste und andere Aufrufe an die Datenbank. :)
	let $pause := $state = 'done' and $at != '' and $at > di:millis(current-dateTime() - xs:dayTimeDuration('PT4S'))
	return
		if ($busy or $pause) then
			<processed count="0" skipped="{if ($busy) then 'busy' else 'pause'}"/>
		else
			let $ping := di:heartbeat($home, 'tick', (), ())
			return di:process($home)
} catch * {
	try {
		di:heartbeat('/db/apps/docman/data', 'error', (), ())
	} catch * {
		()
	},
	<error>{substring($err:description, 1, 500)}</error>
}
