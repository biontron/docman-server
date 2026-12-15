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

(: /rest/db/apps/docman/modules/restxq-tenant.xqy - needs to send accept :)
(: Registrierung über /rest/db/apps/docman/initialize.xqy :) 
xquery version "3.1";

module namespace dmtenant="http://exist-db.org/apps/restxq/docman-tenant";

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace tenant="http://bintellix.com/docman/tenant" at "/db/apps/docman/modules/module_tenant.xqm";
import module namespace user="http://bintellix.com/docman/user" at "/db/apps/docman/modules/module_user.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";
declare namespace rerr= "http://exquery.org/ns/restxq/error";

declare function local:error-response($code as xs:string, $description as xs:string) {
	let $local := if (contains($code, ':')) then substring-after($code, ':') else $code
	return
	(
		<rest:response>
			<http:response status="{if ($local = 'Forbidden') then '403' else if (contains($local, 'NotFound')) then '404' else '400'}" message="{$description}"/>
		</rest:response>
		,
		<error code="{$code}">{$description}</error>
	)
};


(: 
    GET http://localhost:8080/exist/restxq/docman/tenants
    GET /api/(xml|json)/tenants
:) 
declare
    %rest:GET
    %rest:path("/docman/xml/tenants")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:header-param("Authorization", "{$authorization}")
    %rest:header-param("X-Docman-Token", "{$docman-token}")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
    %output:media-type("text/xml")
    %output:method("xml")

function dmtenant:listTenantsXML($user as xs:string*, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	tenant:listTenants($main:home-data, ($authorization, $docman-token, $docman-bearer))
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:header-param("Authorization", "{$authorization}")
    %rest:header-param("X-Docman-Token", "{$docman-token}")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
    %output:media-type("application/json")
    %output:method("json")

function dmtenant:listTenantsJSON($user as xs:string*, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	tenant:listTenants($main:home-data, ($authorization, $docman-token, $docman-bearer))
};

(:
POST /api/xml/tenants
Body: <Tenant id="kurzname" priority="0"><Name>Anzeigename</Name></Tenant>
:)
declare
	%rest:POST("{$body}")
	%rest:path("/docman/xml/tenants")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%rest:consumes("application/xml")
	%rest:consumes("text/xml")
	%output:media-type("text/xml")
	%output:method("xml")
function dmtenant:createTenantXML($user as xs:string*, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	let $credentials := ($authorization, $docman-token, $docman-bearer)
	return
	try {
		if (not(user:isDba-user(user:username-from($credentials)))) then
			local:error-response('Forbidden', 'Nur Docman-Admin (dba).')
		else
			(
				<rest:response>
					<http:response status="201" message="Created"/>
				</rest:response>
				,
				tenant:createTenant($main:home-data, $body, $credentials)
			)
	}
	catch * {
		local:error-response(local-name-from-QName($err:code), string($err:description))
	}
};

declare
	%rest:POST("{$body}")
	%rest:path("/docman/json/tenants")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%rest:consumes("application/xml")
	%rest:consumes("text/xml")
	%output:media-type("application/json")
	%output:method("json")
function dmtenant:createTenantJSON($user as xs:string*, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	dmtenant:createTenantXML($user, $authorization, $docman-token, $docman-bearer, $body)
};


(: 
    GET http://localhost:8080/exist/restxq/docman/tenants/test
    GET /api/tenants/test
:) 
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant-id}")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")

function dmtenant:getTenantXML($user as xs:string*, $tenant-id as xs:string) {
	if (not(tenant:existsTenant($main:home-data, $tenant-id))) then
		(
            <rest:response>
                <http:response status="404" message="Invalid data - tenant ID"/>
            </rest:response>
            ,
            <error>Invalid tenant id '{$tenant-id}'</error>
        )
    else
    	tenant:getTenant($main:home-data, $tenant-id)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant-id}")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")

function dmtenant:getTenantJSON($user as xs:string*, $tenant-id as xs:string) {
	if (not(tenant:existsTenant($main:home-data, $tenant-id))) then
		(
            <rest:response>
                <http:response status="404" message="Invalid data - tenant ID"/>
            </rest:response>
            ,
            <error>Invalid tenant id '{$tenant-id}'</error>
        )
    else
    	tenant:getTenant($main:home-data, $tenant-id)
};


(:
PUT /api/xml/tenants/{tenant}
Body: Tenant-XML (E-Mail-Passwort leer/******** = unverändert)
:)
declare
    %rest:PUT("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant-id}")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %output:media-type("text/xml")
    %output:method("xml")
function dmtenant:putTenantXML($user as xs:string*, $tenant-id as xs:string, $body) {
	try {
		if (not(tenant:existsTenant($main:home-data, $tenant-id))) then
			(
				<rest:response>
					<http:response status="404" message="Invalid data - tenant ID"/>
				</rest:response>
				,
				<error>Invalid tenant id '{$tenant-id}'</error>
			)
		else
			tenant:storeTenant($main:home-data, $tenant-id, $body)
	}
	catch * {
		<rest:response>
			<http:response status="400" message="Invalid tenant data">
				<http:header name="Content-Language" value="en"/>
				<http:header name="Content-Type" value="text/xml; charset=utf-8"/>
			</http:response>
		</rest:response>
		,
		<error>{$err:code, $err:value, $err:description}</error>
	}
};

(: 
    DELETE http://localhost:8080/exist/restxq/docman/tenants/test
    DELETE /api/tenants/test
:) 
declare
    %rest:DELETE
    %rest:path("/docman/xml/tenants/{$tenant-id}")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")
function dmtenant:deleteTenantXML($user as xs:string*, $tenant-id as xs:string) {
	try {
		if (not(user:isDba())) then
			local:error-response('Forbidden', 'Nur Docman-Admin (dba).')
		else
			tenant:deleteTenant($main:home-data, $tenant-id)
	}
	catch * {
		local:error-response(local-name-from-QName($err:code), string($err:description))
	}
};

declare
    %rest:DELETE
    %rest:path("/docman/json/tenants/{$tenant-id}")
    %rest:query-param("user", "{$user}", "Guest") 
    %output:media-type("application/json")
    %output:method("json")
function dmtenant:deleteTenantJSON($user as xs:string*, $tenant-id as xs:string) {
	dmtenant:deleteTenantXML($user, $tenant-id)
};

(:
	POST /api/xml/tenants/{tenant}/permissions — SM-Rechte neu setzen (nicht Access/@rights)
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant-id}/permissions")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%output:media-type("text/xml")
	%output:method("xml")
function dmtenant:permissionsXML($user as xs:string*, $tenant-id as xs:string, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	try {
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		return
			if (not(user:hasPermission($main:home-data, $tenant-id, 'user-access', (), 'CHANGE', $credentials))) then
				local:error-response('Forbidden', 'Keine Berechtigung: user-access/CHANGE')
			else
				tenant:applyPermissions($main:home-data, $tenant-id)
	}
	catch * {
		local:error-response(local-name-from-QName($err:code), string($err:description))
	}
};

declare
	%rest:POST
	%rest:path("/docman/json/tenants/{$tenant-id}/permissions")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%output:media-type("application/json")
	%output:method("json")
function dmtenant:permissionsJSON($user as xs:string*, $tenant-id as xs:string, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	dmtenant:permissionsXML($user, $tenant-id, $authorization, $docman-token, $docman-bearer)
};

(:
	POST /api/xml/tenants/{tenant}/reindex
:)
declare
	%rest:POST
	%rest:path("/docman/xml/tenants/{$tenant-id}/reindex")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("text/xml")
	%output:method("xml")
function dmtenant:reindexXML($user as xs:string*, $tenant-id as xs:string) {
	try {
		if (not(user:hasPermission($main:home-data, $tenant-id, 'tenant_settings', (), 'CHANGE'))) then
			local:error-response('Forbidden', 'Keine Berechtigung: tenant_settings/CHANGE')
		else
			tenant:reindex($main:home-data, $tenant-id)
	}
	catch * {
		local:error-response(local-name-from-QName($err:code), string($err:description))
	}
};

declare
	%rest:POST
	%rest:path("/docman/json/tenants/{$tenant-id}/reindex")
	%rest:query-param("user", "{$user}", "Guest")
	%output:media-type("application/json")
	%output:method("json")
function dmtenant:reindexJSON($user as xs:string*, $tenant-id as xs:string) {
	dmtenant:reindexXML($user, $tenant-id)
};

