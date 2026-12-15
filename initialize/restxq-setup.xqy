xquery version "3.1";

(:
	Setup-REST ist aufgeteilt, damit ein kaputtes DI-Import nicht Demo/HBCI/Initialize mit 405 killt:

	- modules/restxq-setup-demo.xqy  → /setup/demo, /initialize/docman, test-seed
	- modules/restxq-setup-hbci.xqy  → /setup/hbci/module

	DI-Setup folgt separat, sobald module_document-intelligence_setup.xqy wieder RESTXQ-tauglich ist.
	Diese Datei bleibt absichtlich ohne %rest:*-Annotationen (nur Platzhalter für die Collection).
:)

module namespace dmsetup="http://exist-db.org/apps/restxq/docman-setup";

declare function dmsetup:placeholder() as xs:string {
	"see modules/restxq-setup-demo.xqy and modules/restxq-setup-hbci.xqy"
};
