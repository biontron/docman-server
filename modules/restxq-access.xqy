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
@Version: 1.1
========================================================================
:)

xquery version "3.1";

module namespace dmaccess="http://exist-db.org/apps/restxq/docman-access";

import module namespace auth="http://bintellix.com/docman/auth" at "/db/apps/docman/modules/module_auth.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";

declare variable $dmaccess:realm := "Login to DocMan";

declare function local:login-result($authorization as xs:string*) as item()+ {
	(: Jetty may consume Basic Authorization; sm:id() is authoritative after container auth. :)
	if (auth:sm-authenticated()) then
		let $username := auth:sm-username()
		let $token := auth:issue-token($username)
		return
			<Login version="1.0">
				<Status>SUCCESS</Status>
				<Username>{$username}</Username>
				<Token>{$token}</Token>
			</Login>
	else
		auth:unauthorized-response($dmaccess:realm)
};

declare function local:logout-result($authorization as xs:string*, $extra as xs:string*) as item()+ {
	let $header := auth:effective-authorization($authorization, $extra)
	let $bearer := auth:bearer-token($header)
	return
		if (empty($bearer) or not(auth:revoke-token($bearer))) then
			auth:unauthorized-response($dmaccess:realm)
		else
			auth:no-content-response()
};

(:
	GET/POST /api/xml|json/access/login — Basic → opaque API token
:)
declare
	%rest:GET
	%rest:path("/docman/xml/access/login")
	%rest:header-param("Authorization", "{$authorization}")
	%output:media-type("text/xml")
	%output:method("xml")
function dmaccess:loginGetXML($authorization as xs:string*) {
	local:login-result($authorization)
};

declare
	%rest:GET
	%rest:path("/docman/json/access/login")
	%rest:header-param("Authorization", "{$authorization}")
	%output:media-type("application/json")
	%output:method("json")
function dmaccess:loginGetJSON($authorization as xs:string*) {
	local:login-result($authorization)
};

declare
	%rest:POST
	%rest:path("/docman/xml/access/login")
	%rest:header-param("Authorization", "{$authorization}")
	%output:media-type("text/xml")
	%output:method("xml")
function dmaccess:loginXML($authorization as xs:string*) {
	local:login-result($authorization)
};

declare
	%rest:POST
	%rest:path("/docman/json/access/login")
	%rest:header-param("Authorization", "{$authorization}")
	%output:media-type("application/json")
	%output:method("json")
function dmaccess:loginJSON($authorization as xs:string*) {
	local:login-result($authorization)
};

(:
	GET /api/xml/access/auth — NGINX auth_request (Basic or Bearer → 204/401)
:)
declare
	%rest:GET
	%rest:path("/docman/xml/access/auth")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%output:media-type("text/xml")
	%output:method("xml")
function dmaccess:authGetXML($authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	let $header := auth:effective-authorization($authorization, ($docman-token, $docman-bearer))
	return
		if (auth:sm-authenticated() or auth:is-authorized($header)) then
			auth:no-content-response()
		else
			auth:unauthorized-response($dmaccess:realm)
};

(:
	POST /api/xml|json/access/logout — Bearer token revoke
:)
declare
	%rest:POST
	%rest:path("/docman/xml/access/logout")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%output:media-type("text/xml")
	%output:method("xml")
function dmaccess:logoutXML($authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	local:logout-result($authorization, ($docman-token, $docman-bearer))
};

declare
	%rest:POST
	%rest:path("/docman/json/access/logout")
	%rest:header-param("Authorization", "{$authorization}")
	%rest:header-param("X-Docman-Token", "{$docman-token}")
	%rest:header-param("X-Docman-Bearer", "{$docman-bearer}")
	%output:media-type("application/json")
	%output:method("json")
function dmaccess:logoutJSON($authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	local:logout-result($authorization, ($docman-token, $docman-bearer))
};
