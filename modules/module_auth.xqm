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

xquery version "3.1";

module namespace auth = "http://bintellix.com/docman/auth";

import module namespace main = "http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";

declare namespace sm = "http://exist-db.org/xquery/securitymanager";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";
declare namespace util = "http://exist-db.org/xquery/util";
declare namespace request = "http://exist-db.org/xquery/request";

(: Opaque API tokens in /db/apps/docman/token-store; only SHA-256 hash stored.
   Access: admin-only + setuid module_auth (not under /data). :)
declare variable $auth:store-col := $main:home-token-store;
declare variable $auth:tokens-col := $main:home-token-store || '/tokens';
declare variable $auth:ttl := xs:dayTimeDuration('PT12H');

declare function auth:restrict-token-store($col as xs:string) as empty-sequence() {
	try {
		(
			sm:chmod(xs:anyURI($col), 'rwx------'),
			sm:chown(xs:anyURI($col), 'admin'),
			sm:chgrp(xs:anyURI($col), 'dba'),
			sm:clear-acl(xs:anyURI($col))
		)
	} catch * { () }
};

declare function auth:ensure-tokens-collection() as xs:string {
	let $_ :=
		if (xmldb:collection-available($auth:store-col)) then ()
		else xmldb:create-collection('/db/apps/docman', 'token-store')
	let $_ :=
		if (xmldb:collection-available($auth:tokens-col)) then ()
		else xmldb:create-collection($auth:store-col, 'tokens')
	let $_ := auth:restrict-token-store($auth:store-col)
	let $_ := auth:restrict-token-store($auth:tokens-col)
	return $auth:tokens-col
};

declare function auth:hash-token($plaintext as xs:string) as xs:string {
	(: Hex — filename-safe as token document name. :)
	lower-case(util:hash($plaintext, 'SHA-256', false()))
};

declare function auth:token-uri($hash as xs:string) as xs:string {
	auth:ensure-tokens-collection() || '/' || $hash || '.xml'
};

declare function auth:optional-header($name as xs:string) as xs:string? {
	(: RESTXQ has no request object unless a servlet context exists — never throw. :)
	let $raw :=
		try { normalize-space(string(request:get-header($name))) }
		catch * { '' }
	return if ($raw = '') then () else $raw
};

declare function auth:authorization-header() as xs:string? {
	auth:optional-header('Authorization')
};

(: Raw token, "Bearer …" or "Basic …" → one credential string. :)
declare function auth:as-credential($raw as xs:string?) as xs:string? {
	let $value := normalize-space(string($raw))
	return
		if ($value = '') then
			()
		else if (matches($value, '^(Bearer|Basic)\s+\S+', 'i')) then
			$value
		else
			concat('Bearer ', $value)
};

(: Authorization (Basic/Bearer), X-Docman-Token, X-Docman-Bearer.
   NGINX auth_request drops Authorization; Jetty only understands Basic.
   The custom headers still arrive. Kein Cookie. :)
declare function auth:credential-candidates($authorization as xs:string*) as xs:string* {
	let $from-param :=
		for $a in $authorization
		let $n := auth:as-credential($a)
		where exists($n)
		return $n
	return (
		$from-param,
		auth:as-credential(auth:authorization-header()),
		auth:as-credential(auth:optional-header('X-Docman-Token')),
		auth:as-credential(auth:optional-header('X-Docman-Bearer'))
	)
};

declare function auth:credential-usable($credential as xs:string) as xs:boolean {
	if (auth:is-basic($credential)) then
		auth:sm-authenticated()
	else
		exists(auth:find-token-by-plaintext(auth:bearer-token($credential)))
};

declare function auth:pick-credential($candidates as xs:string*) as xs:string? {
	let $usable :=
		for $c in $candidates
		where auth:credential-usable($c)
		return $c
	return ($usable, $candidates)[1]
};

declare function auth:effective-authorization($authorization as xs:string*) as xs:string? {
	auth:pick-credential(auth:credential-candidates($authorization))
};

(: $extra: Werte aus RESTXQ-Header-Parametern. request:get-header() sieht sie in RESTXQ oft nicht. :)
declare function auth:effective-authorization($authorization as xs:string*, $extra as xs:string*) as xs:string? {
	auth:pick-credential((
		auth:credential-candidates($authorization),
		for $raw in $extra
		return auth:as-credential($raw)
	))
};

declare function auth:bearer-token($authorization as xs:string?) as xs:string? {
	let $a := normalize-space(string($authorization))
	return
		if (matches($a, '^Bearer\s+\S+', 'i')) then
			replace($a, '^Bearer\s+', '', 'i')
		else
			()
};

declare function auth:is-basic($authorization as xs:string?) as xs:boolean {
	matches(normalize-space(string($authorization)), '^Basic\s+\S+', 'i')
};

declare function auth:sm-username() as xs:string {
	normalize-space(string(sm:id()/sm:id/sm:real/sm:username))
};

declare function auth:sm-authenticated() as xs:boolean {
	sm:is-authenticated()
		and lower-case(auth:sm-username()) != 'guest'
};

declare function auth:load-token($hash as xs:string) as element(ApiToken)? {
	let $uri := auth:token-uri($hash)
	return
		if ($hash = '' or not(doc-available($uri))) then
			()
		else
			doc($uri)/ApiToken
};

declare function auth:token-valid($token as element(ApiToken)?) as xs:boolean {
	if (empty($token)) then
		false()
	else
		let $username := normalize-space(string($token/@username))
		let $expires :=
			try { xs:dateTime(string($token/@expires)) } catch * { () }
		return
			$username != ''
			and exists($expires)
			and current-dateTime() lt $expires
			and sm:user-exists($username)
			and (
				try { sm:is-account-enabled($username) } catch * { true() }
			)
};

declare function auth:find-token-by-plaintext($plaintext as xs:string?) as element(ApiToken)? {
	let $raw := normalize-space(string($plaintext))
	return
		if ($raw = '') then
			()
		else
			let $token := auth:load-token(auth:hash-token($raw))
			return if (auth:token-valid($token)) then $token else ()
};

declare function auth:issue-token($username as xs:string) as xs:string {
	let $name := normalize-space($username)
	let $_ := auth:ensure-tokens-collection()
	let $plaintext := concat(util:uuid(), '-', util:uuid())
	let $hash := auth:hash-token($plaintext)
	let $now := current-dateTime()
	let $doc :=
		<ApiToken version="1.0"
			hash="{$hash}"
			username="{$name}"
			created="{$now}"
			expires="{$now + $auth:ttl}"/>
	let $stored := xmldb:store($auth:tokens-col, $hash || '.xml', $doc)
	let $_ :=
		try {
			sm:chmod(xs:anyURI($stored), 'rw-------'),
			sm:chown(xs:anyURI($stored), 'admin'),
			sm:chgrp(xs:anyURI($stored), 'dba'),
			sm:clear-acl(xs:anyURI($stored))
		} catch * { () }
	return $plaintext
};

declare function auth:revoke-token($plaintext as xs:string?) as xs:boolean {
	let $raw := normalize-space(string($plaintext))
	return
		if ($raw = '') then
			false()
		else
			let $hash := auth:hash-token($raw)
			let $uri := auth:token-uri($hash)
			return
				if (doc-available($uri)) then
					let $_ := xmldb:remove($auth:tokens-col, $hash || '.xml')
					return true()
				else
					false()
};

declare function auth:user-groups($username as xs:string) as xs:string* {
	let $name := normalize-space($username)
	return
		if ($name = '' or not(sm:user-exists($name))) then
			()
		else
			try { sm:get-user-groups($name) } catch * { () }
};

declare function auth:resolve-username($authorization as xs:string?) as xs:string {
	let $bearer := auth:bearer-token($authorization)
	return
		if (exists($bearer)) then
			let $token := auth:find-token-by-plaintext($bearer)
			return
				if (exists($token)) then
					normalize-space(string($token/@username))
				else
					'guest'
		else if (auth:sm-authenticated()) then
			auth:sm-username()
		else
			let $sm := auth:sm-username()
			return if ($sm = '') then 'guest' else $sm
};

declare function auth:request-username() as xs:string {
	auth:resolve-username(auth:effective-authorization(()))
};

declare function auth:is-authorized($authorization as xs:string?) as xs:boolean {
	let $bearer := auth:bearer-token($authorization)
	return
		if (exists($bearer)) then
			exists(auth:find-token-by-plaintext($bearer))
		else
			auth:sm-authenticated()
};

declare function auth:unauthorized-response($realm as xs:string) as item()+ {
	(: Kein WWW-Authenticate — sonst triggert der Browser (auch via auth_request) HTTP-Plain. :)
	(
		<rest:response xmlns:rest="http://exquery.org/ns/restxq">
			<http:response xmlns:http="http://expath.org/ns/http-client" status="401" message="Unauthorized"/>
		</rest:response>,
		<Error version="1.0" status="401" realm="{$realm}">Unauthorized</Error>
	)
};

declare function auth:no-content-response() as item()+ {
	<rest:response xmlns:rest="http://exquery.org/ns/restxq">
		<http:response xmlns:http="http://expath.org/ns/http-client" status="204" message="No Content"/>
	</rest:response>
};
