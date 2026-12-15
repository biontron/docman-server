xquery version "3.1";

(:
	Demo-Mandant + Initialize-Bootstrap.
	Liegt unter modules/, damit die Registrierung nicht an DI-/HBCI-Imports scheitert.
:)

module namespace dmsetupdemo="http://exist-db.org/apps/restxq/docman-setup-demo";

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace user="http://bintellix.com/docman/user" at "/db/apps/docman/modules/module_user.xqm";
import module namespace demo-tenant="http://bintellix.com/docman/demo-tenant-setup" at "/db/apps/docman/initialize/module_demo-tenant_setup.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";

declare function local:require-dba() as empty-sequence() {
	if (user:isDba()) then ()
	else fn:error(QName("http://www.w3.org/2005/xqt-errors", "FOER0000"), "DBA required")
};

declare function local:year-param($year as xs:string*) as xs:integer {
	let $raw := normalize-space(string(($year[1], "")[1]))
	return
		if ($raw castable as xs:integer) then xs:integer($raw)
		else year-from-date(current-date())
};

declare function local:ok($body as item()*) {
	(
		<rest:response>
			<http:response status="200"/>
		</rest:response>
		,
		$body
	)
};

declare function local:error-response($code as xs:string, $description as xs:string) {
	let $local := if (contains($code, ":")) then substring-after($code, ":") else $code
	return
	(
		<rest:response>
			<http:response status="{if ($local = "Forbidden") then "403" else if ($local = "NotFound") then "404" else "400"}" message="{$description}"/>
		</rest:response>
		,
		<error code="{$code}">{$description}</error>
	)
};

declare
	%rest:POST
	%rest:path("/docman/xml/setup/demo")
	%rest:query-param("year", "{$year}", "")
	%output:media-type("text/xml")
	%output:method("xml")
function dmsetupdemo:demoXML($year as xs:string*) {
	try {
		local:require-dba(),
		local:ok(demo-tenant:rebuild($main:home-data, local:year-param($year)))
	} catch * {
		local:error-response(string($err:code), string($err:description))
	}
};

declare
	%rest:POST
	%rest:path("/docman/json/setup/demo")
	%rest:query-param("year", "{$year}", "")
	%output:media-type("application/json")
	%output:method("json")
function dmsetupdemo:demoJSON($year as xs:string*) {
	dmsetupdemo:demoXML($year)
};

declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/test-seed")
	%output:media-type("text/xml")
	%output:method("xml")
function dmsetupdemo:seedXML($tenant as xs:string, $year as xs:integer) {
	try {
		local:require-dba(),
		local:ok(demo-tenant:build($main:home-data, $tenant, $year))
	} catch * {
		local:error-response(string($err:code), string($err:description))
	}
};

declare
	%rest:POST
	%rest:path("/docman/xml/initialize/docman")
	%output:media-type("text/xml")
	%output:method("xml")
function dmsetupdemo:initializeDocmanXML() {
	try {
		local:require-dba(),
		local:ok(util:eval(xs:anyURI("/db/apps/docman/initialize.xqy")))
	} catch * {
		local:error-response(string($err:code), string($err:description))
	}
};

declare
	%rest:POST
	%rest:path("/docman/json/initialize/docman")
	%output:media-type("application/json")
	%output:method("json")
function dmsetupdemo:initializeDocmanJSON() {
	dmsetupdemo:initializeDocmanXML()
};
