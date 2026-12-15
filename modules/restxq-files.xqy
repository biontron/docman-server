(:
========================================================================
LICENSE AGREEMENT:
This software is distributed WITHOUT ANY WARRANTY and without even the
implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
========================================================================
This copy of Docman (a Document managgement an accounting system)
is licensed under the Server Side Public License (SSPL), v 1 ("the License").

    10|See the License for details about distribution rights,
modification and transformation of it.

========================================================================
All rights reserved by bintellix GmbH, Germany
========================================================================
@Author: Eduard Huber
@Version: 1.0
========================================================================
:)

xquery version "3.1";

module namespace dmfiles="http://exist-db.org/apps/restxq/docman-files";

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace tenant="http://bintellix.com/docman/tenant" at "/db/apps/docman/modules/module_tenant.xqm";
import module namespace files="http://bintellix.com/docman/files" at "/db/apps/docman/modules/module_files.xqm";
import module namespace di="http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";
import module namespace transfer="http://bintellix.com/docman/transfer" at "/db/apps/docman/modules/module_transfer.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";

declare function local:paper-folder($tenant as xs:string, $folder as xs:string) as xs:boolean {
	files:valid-folder($folder)
	and xmldb:collection-available(files:collection($main:home-data, $tenant, $folder))
};

declare function local:ok-tenant($tenant as xs:string) as xs:boolean {
	tenant:existsTenant($main:home-data, $tenant)
};

(:
	GET /api/xml/tenants/{tenant}/papers
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/papers")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:listFoldersXML($user as xs:string*, $tenant as xs:string) {
	if (not(local:ok-tenant($tenant))) then
		(
			<rest:response>
				<http:response status="404" message="Invalid tenant"/>
			</rest:response>
			,
			<error>Invalid tenant id '{$tenant}'</error>
		)
	else
		<CompanyPaperFiles version="1.0" tenantId="{$tenant}">
		{
			for $folder in files:list-folders($main:home-data, $tenant)
			return <CompanyPaperFile>{$folder}</CompanyPaperFile>
		}
		</CompanyPaperFiles>
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/papers")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:listFoldersJSON($user as xs:string*, $tenant as xs:string) {
	dmfiles:listFoldersXML($user, $tenant)
};

(:
	GET /api/xml/tenants/{tenant}/papers/{folder}
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:listXML($user as xs:string*, $tenant as xs:string, $folder as xs:string) {
	if (not(local:ok-tenant($tenant))) then
		(
			<rest:response>
				<http:response status="404" message="Invalid tenant"/>
			</rest:response>
			,
			<error>Invalid tenant id '{$tenant}'</error>
		)
	else if (not(local:paper-folder($tenant, $folder))) then
		(
			<rest:response>
				<http:response status="404" message="Invalid folder"/>
			</rest:response>
			,
			<error>Invalid papers folder '{$folder}'</error>
		)
	else
		files:index($main:home-data, $tenant, $folder)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:listJSON($user as xs:string*, $tenant as xs:string, $folder as xs:string) {
	dmfiles:listXML($user, $tenant, $folder)
};

(:
	POST /api/xml/tenants/{tenant}/papers/{folder} — multipart upload
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}")
	%rest:consumes("multipart/form-data")
	%rest:form-param("files[]", "{$filesArray}", "no files[]")
	%rest:form-param("files", "{$files}", "no files")
	%rest:form-param("file", "{$file}", "no file")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:uploadXML(
	$user as xs:string*,
	$tenant as xs:string,
	$folder as xs:string,
	$filesArray,
	$files,
	$file
) {
	if (not(local:ok-tenant($tenant)) or not(files:valid-folder($folder)) or $folder = 'trash') then
		(
			<rest:response>
				<http:response status="404" message="Not found"/>
			</rest:response>
			,
			<error>Not found</error>
		)
	else
		let $collection := files:ensure-folder($main:home-data, $tenant, $folder)
		let $year := files:accounts-year()
		let $uploads := transfer:collect-uploads(($filesArray, $files, $file))
		return
			if (map:size($uploads) = 0) then
				<files count="0">
					<error>No multipart files received. Use form field files[].</error>
				</files>
			else
				<files count="{map:size($uploads)}">
				{
					for $stored in transfer:store-uploads($collection, $uploads)
					return
						if ($stored/self::file) then
							let $storename := string($stored/@filename)
							let $intel := try { di:ensure-at($collection, $storename, '', '', $year) } catch * { () }
							return
								<file
									filename="{$storename}"
									filenameOrig="{$stored/@filenameOrig}"
									url="/api/xml/tenants/{$tenant}/papers/{$folder}/{$storename}"
									contentType="{$stored/@contentType}"/>
						else
							$stored
				}
				</files>
};

declare
	%rest:POST
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}")
	%rest:consumes("multipart/form-data")
	%rest:form-param("files[]", "{$filesArray}", "no files[]")
	%rest:form-param("files", "{$files}", "no files")
	%rest:form-param("file", "{$file}", "no file")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:uploadJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$folder as xs:string,
	$filesArray,
	$files,
	$file
) {
	dmfiles:uploadXML($user, $tenant, $folder, $filesArray, $files, $file)
};

(:
	GET /api/xml/tenants/{tenant}/papers/{folder}/{document}
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}/{$document}")
	%rest:query-param("user", "{$user}", "Guest")
	%output:method("binary")
function dmfiles:fileXML($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	if (not(local:ok-tenant($tenant)) or not(local:paper-folder($tenant, $folder)) or di:is-sidecar($document)) then
		(
			<rest:response>
				<http:response status="404" message="Not found"/>
			</rest:response>
			,
			<error>Not found</error>
		)
	else
		let $filename := xs:anyURI(files:collection($main:home-data, $tenant, $folder) || "/" || $document)
		let $lower := lower-case(string($document))
		let $mime :=
			if (ends-with($lower, ".pdf")) then "application/pdf"
			else if (ends-with($lower, ".png")) then "image/png"
			else if (ends-with($lower, ".gif")) then "image/gif"
			else if (ends-with($lower, ".jpg") or ends-with($lower, ".jpeg")) then "image/jpeg"
			else if (ends-with($lower, ".tif") or ends-with($lower, ".tiff")) then "image/tiff"
			else xmldb:get-mime-type($filename)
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
			util:binary-doc($filename)
		)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}/{$document}")
	%rest:query-param("user", "{$user}", "Guest")
	%output:method("binary")
function dmfiles:fileJSON($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	dmfiles:fileXML($user, $tenant, $folder, $document)
};

declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}/{$document}/rename")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("name", "{$name}", "")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:renameXML($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string, $name as xs:string*) {
	if (not(local:ok-tenant($tenant)) or not(local:paper-folder($tenant, $folder))) then
		(
			<rest:response>
				<http:response status="404" message="Not found"/>
			</rest:response>
			,
			<error>Not found</error>
		)
	else
		files:rename($main:home-data, $tenant, $folder, $document, string(($name)[1]))
};

declare
	%rest:POST
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}/{$document}/rename")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("name", "{$name}", "")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:renameJSON($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string, $name as xs:string*) {
	dmfiles:renameXML($user, $tenant, $folder, $document, $name)
};

declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}/{$document}/trash")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:trashXML($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	try {
		files:toTrash($main:home-data, $tenant, $folder, $document)
	} catch * {
		(
			<rest:response>
				<http:response status="400" message="Trash failed"/>
			</rest:response>
			,
			<error>{$err:description}</error>
		)
	}
};

declare
	%rest:POST
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}/{$document}/trash")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:trashJSON($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	dmfiles:trashXML($user, $tenant, $folder, $document)
};

declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}/{$document}/intelligence")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:intelGetXML($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	if (not(local:ok-tenant($tenant)) or not(local:paper-folder($tenant, $folder))) then
		<error>Not found</error>
	else
		di:load-at(files:collection($main:home-data, $tenant, $folder), $document)
};

declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant}/papers/{$folder}/{$document}/intelligence")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmfiles:intelPostXML($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	if (not(local:ok-tenant($tenant)) or not(local:paper-folder($tenant, $folder))) then
		<error>Not found</error>
	else
		di:refresh-at(files:collection($main:home-data, $tenant, $folder), $document, files:accounts-year())
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}/{$document}/intelligence")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:intelGetJSON($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	dmfiles:intelGetXML($user, $tenant, $folder, $document)
};

declare
	%rest:POST
	%rest:path("/docman/json/tenants/{$tenant}/papers/{$folder}/{$document}/intelligence")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmfiles:intelPostJSON($user as xs:string*, $tenant as xs:string, $folder as xs:string, $document as xs:string) {
	dmfiles:intelPostXML($user, $tenant, $folder, $document)
};
