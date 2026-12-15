(:
========================================================================
LICENSE AGREEMENT:
This software is distributed WITHOUT ANY WARRANTY and without even the
implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. 
========================================================================
This copy of Docman (a Document managgement an accounting system) 
is licensed under the Server Side Public License (SSPL), v 1 ("the License").

See the License for details about distribution rights, 
modification and transformation of it.

========================================================================
All rights reserved by bintellix GmbH, Germany
========================================================================
@Author: Eduard Huber
@Version: 1.0
======================================================================== 
:)

(: /rest/db/apps/docman/modules/restxq-binder.xqy :)
(: Registrierung über /rest/db/apps/docman/initialize.xqy :)
xquery version "3.1";

module namespace dmbinder="http://exist-db.org/apps/restxq/docman-binder";

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace binder="http://bintellix.com/docman/binder" at "/db/apps/docman/modules/module_binder.xqm";
import module namespace document="http://bintellix.com/docman/document" at "/db/apps/docman/modules/module_document.xqm";
import module namespace datev="http://bintellix.com/docman/datev" at "/db/apps/docman/modules/module_datev.xqm";
import module namespace user="http://bintellix.com/docman/user" at "/db/apps/docman/modules/module_user.xqm";
import module namespace transfer="http://bintellix.com/docman/transfer" at "/db/apps/docman/modules/module_transfer.xqm";
import module namespace di="http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";
declare namespace rerr= "http://exquery.org/ns/restxq/error";


(:
    GET http://localhost:8080/exist/restxq/docman/tenant/test/years/2020/binders
    GET /restxq/docman/tenants/test/years/2020/binders
    GET /api/(xml|json)/docman/test/2020/binders
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")    

function dmbinder:listBindersXML($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	binder:listBinders($main:home-data,$tenant,$year)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/binders")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")

function dmbinder:listBindersJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	binder:listBinders($main:home-data,$tenant,$year)
};

(: Basis = Outline. Volle Tasks/Files nur mit ?extended=true (Alias: ?details=true). :)
declare function local:binder-extended($extended as xs:string*, $details as xs:string*) as xs:boolean {
	let $ext := lower-case(normalize-space(string(($extended[1], "")[1])))
	let $det := lower-case(normalize-space(string(($details[1], "")[1])))
	return $ext = ("true", "1", "yes") or $det = ("true", "1", "yes")
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("extended", "{$extended}", "")
    %rest:query-param("details", "{$details}", "false")
    %output:media-type("text/xml")
    %output:method("xml")
function dmbinder:getBinderXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $extended as xs:string*, $details as xs:string*) {
	document:listDocumentsForBinder($main:home-data, $tenant, $year, $binder, local:binder-extended($extended, $details))
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/binders/{$binder}")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("extended", "{$extended}", "")
    %rest:query-param("details", "{$details}", "false")
    %output:media-type("application/json")
    %output:method("json")
function dmbinder:getBinderJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $extended as xs:string*, $details as xs:string*) {
	dmbinder:getBinderXML($user, $tenant, $year, $binder, $extended, $details)
};

(:
POST /xml/tenants/{tenant}/years/{year}/binders
Body: <Binder name="Vertraege" type="ARCHIVE"/>
:)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %output:media-type("text/xml")
    %output:method("xml")
function dmbinder:createBinderXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $body) {
	try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'year_settings', (), 'ADD')
		let $name :=
			if ($body/self::Binder) then string($body/@name)
			else if ($body/Binder) then string($body/Binder/@name)
			else string($body)
		return binder:createArchive($main:home-data, $tenant, string($year), $name)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Binder create failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
PUT /xml/tenants/{tenant}/years/{year}/binders/{binder}?name=Neu
:)
declare
    %rest:PUT
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("name", "{$name}", "")
    %output:media-type("text/xml")
    %output:method("xml")
function dmbinder:renameBinderXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $name as xs:string*) {
	try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'year_settings', (), 'CHANGE')
		return binder:renameArchive($main:home-data, $tenant, string($year), $binder, string(($name[1], $binder)[1]))
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Binder rename failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
DELETE /xml/tenants/{tenant}/years/{year}/binders/{binder}
:)
declare
    %rest:DELETE
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")
function dmbinder:deleteBinderXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string) {
	try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'year_settings', (), 'DELETE')
		return binder:deleteArchive($main:home-data, $tenant, string($year), $binder)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Binder delete failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
GET /xml/tenants/{tenant}/years/{year}/binders/{binder}/files
Dateien im Archivordner (ohne .dm.xml-Sidecars).
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/files")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmbinder:listArchiveFilesXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string) {
	try {
		binder:listArchiveFiles($main:home-data, $tenant, string($year), $binder)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Binder files failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
GET /xml/tenants/{tenant}/years/{year}/binders/{binder}/files/{file}
Rohdatei aus dem Archivordner (auch ohne Sidecar).
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/files/{$file}")
	%rest:query-param("user", "{$user}", "Guest")
	%output:method("binary")
function dmbinder:getArchiveFileXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $file as xs:string) {
	try {
		if (di:is-sidecar($file)) then
			(
				<rest:response>
					<http:response status="404" message="Not found"/>
				</rest:response>
				,
				<error>Not found</error>
			)
		else
			let $path := binder:archiveFilePath($main:home-data, $tenant, string($year), $binder, $file)
			let $mime := transfer:mime-for($file)
			return
			(
				<rest:response xmlns:rest="http://exquery.org/ns/restxq">
					<output:serialization-parameters xmlns:output="http://www.w3.org/2010/xslt-xquery-serialization">
						<output:method value="binary"/>
						<output:media-type value="{$mime}"/>
					</output:serialization-parameters>
					<http:response status="200">
						<http:header name="Content-Type" value="{$mime}"/>
						<http:header name="Content-Disposition" value="inline"/>
					</http:response>
				</rest:response>
				,
				util:binary-doc(xs:anyURI($path))
			)
	}
	catch * {
		(
			<rest:response>
				<http:response status="404" message="Not found"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
POST /xml/tenants/{tenant}/years/{year}/binders/{binder}/files/{file}/rename?name=…
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/files/{$file}/rename")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("name", "{$name}", "")
	%output:media-type("text/xml")
	%output:method("xml")
function dmbinder:renameArchiveFileXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $file as xs:string, $name as xs:string*) {
	try {
		binder:renameArchiveFile($main:home-data, $tenant, string($year), $binder, $file, string(($name[1], '')[1]))
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Rename failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
POST /xml/tenants/{tenant}/years/{year}/binders/{binder}/files/{file}/trash
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/files/{$file}/trash")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmbinder:trashArchiveFileXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $file as xs:string) {
	try {
		binder:trashArchiveFile($main:home-data, $tenant, string($year), $binder, $file)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Trash failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
POST /xml/tenants/{tenant}/years/{year}/binders/{binder}/files/{file}/transfer
Eine Datei nach Transfer; zugehörige .dm.xml werden gelöscht.
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/files/{$file}/transfer")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmbinder:moveFileToTransferXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string, $file as xs:string) {
	try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'year_settings', (), 'CHANGE')
		return binder:moveFileToTransfer($main:home-data, $tenant, string($year), $binder, $file)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Move to transfer failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
POST /xml/tenants/{tenant}/years/{year}/binders/{binder}/move-to-transfer
Alle Dateien nach Transfer; verbleibende .dm.xml werden gelöscht.
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/move-to-transfer")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmbinder:moveAllToTransferXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string) {
	try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'year_settings', (), 'CHANGE')
		return binder:moveAllToTransfer($main:home-data, $tenant, string($year), $binder)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Move all to transfer failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
GET /xml/tenants/{tenant}/years/{year}/binders/{month}/datev-export
Liegt in diesem Modul, weil eXist nur bereits registrierte restxq-Module
beim Start neu lädt. Eine neue Datei bleibt unsichtbar und der
RestXqServlet antwortet dann mit HTTP 405.
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/binders/{$binder}/datev-export")
	%rest:query-param("user", "{$user}", "Guest")
	%output:method("text")
	%output:media-type("text/plain")
function dmbinder:datevExport($user as xs:string*, $tenant as xs:string, $year as xs:integer, $binder as xs:string) {
	try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'bookings', (), 'SEE')
		let $month :=
			if (matches($binder, '^(0[1-9]|1[0-2])$')) then xs:integer($binder)
			else error(xs:QName('datev:month'), 'Der DATEV-Export gilt für einen Monatsordner.')
		let $fileName := datev:fileName($year, $month)
		return (
			<rest:response>
				<http:response status="200">
					<http:header name="Content-Type" value="text/csv; charset=ISO-8859-15"/>
					<http:header name="Content-Disposition" value="{concat('attachment; filename=&quot;', $fileName, '&quot;')}"/>
				</http:response>
			</rest:response>,
			datev:csv($main:home-data, $tenant, $year, $month)
		)
	} catch * {
		(
			<rest:response>
				<http:response status="400" message="DATEV export failed"/>
			</rest:response>,
			string-join(($err:description, $err:value), ' ')
		)
	}
};

