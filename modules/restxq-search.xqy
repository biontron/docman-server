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

(: /rest/db/apps/docman/modules/restxq-search.xqy :)
(: Registrierung über /rest/db/apps/docman/initialize.xqy :)
xquery version "3.1";

module namespace dmsearch = "http://exist-db.org/apps/restxq/docman-search";

import module namespace main = "http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace search = "http://bintellix.com/docman/search" at "/db/apps/docman/modules/module_search.xqm";

declare namespace rest = "http://exquery.org/ns/restxq";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";

declare function local:limit($limit as xs:string*) as xs:integer {
	search:limit(($limit[1], '')[1])
};

(:
	GET /api/xml/tenants/{tenant}/years/{year}/search?q=&scope=&limit=&binder=&kto=&folder=
	GET /exist/restxq/docman/xml/tenants/{tenant}/years/{year}/search
	scope: all|binders|transfer|banking|mail (kommagetrennt möglich)
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/search")
	%output:media-type("text/xml")
	%output:method("xml")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("scope", "{$scope}", "all")
	%rest:query-param("limit", "{$limit}", "")
	%rest:query-param("binder", "{$binder}", "")
	%rest:query-param("kto", "{$kto}", "")
	%rest:query-param("folder", "{$folder}", "")
function dmsearch:yearXML(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$scope as xs:string*,
	$limit as xs:string*,
	$binder as xs:string*,
	$kto as xs:string*,
	$folder as xs:string*
) {
	search:year(
		$main:home-data,
		$tenant,
		$year,
		($q[1], '')[1],
		($scope[1], 'all')[1],
		local:limit($limit),
		($binder[1], '')[1],
		($kto[1], '')[1],
		($folder[1], '')[1]
	)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/years/{$year}/search")
	%output:media-type("application/json")
	%output:method("json")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("scope", "{$scope}", "all")
	%rest:query-param("limit", "{$limit}", "")
	%rest:query-param("binder", "{$binder}", "")
	%rest:query-param("kto", "{$kto}", "")
	%rest:query-param("folder", "{$folder}", "")
function dmsearch:yearJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$scope as xs:string*,
	$limit as xs:string*,
	$binder as xs:string*,
	$kto as xs:string*,
	$folder as xs:string*
) {
	dmsearch:yearXML($user, $tenant, $year, $q, $scope, $limit, $binder, $kto, $folder)
};

(:
	GET /api/xml/tenants/{tenant}/years/{year}/search/binders/{binder}?q=&limit=
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/search/binders/{$binder}")
	%output:media-type("text/xml")
	%output:method("xml")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:binderXML(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$binder as xs:string,
	$q as xs:string*,
	$limit as xs:string*
) {
	search:year(
		$main:home-data,
		$tenant,
		$year,
		($q[1], '')[1],
		'binders',
		local:limit($limit),
		$binder,
		(),
		()
	)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/years/{$year}/search/binders/{$binder}")
	%output:media-type("application/json")
	%output:method("json")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:binderJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$binder as xs:string,
	$q as xs:string*,
	$limit as xs:string*
) {
	dmsearch:binderXML($user, $tenant, $year, $binder, $q, $limit)
};

(:
	GET /api/xml/tenants/{tenant}/years/{year}/search/transfer?q=&limit=
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/search/transfer")
	%output:media-type("text/xml")
	%output:method("xml")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:transferXML(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$limit as xs:string*
) {
	search:year(
		$main:home-data,
		$tenant,
		$year,
		($q[1], '')[1],
		'transfer',
		local:limit($limit),
		(),
		(),
		()
	)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/years/{$year}/search/transfer")
	%output:media-type("application/json")
	%output:method("json")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:transferJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$limit as xs:string*
) {
	dmsearch:transferXML($user, $tenant, $year, $q, $limit)
};

(:
	GET /api/xml/tenants/{tenant}/years/{year}/search/banks?q=&limit=
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/search/banks")
	%output:media-type("text/xml")
	%output:method("xml")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:banksXML(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$limit as xs:string*
) {
	search:year(
		$main:home-data,
		$tenant,
		$year,
		($q[1], '')[1],
		'banking',
		local:limit($limit),
		(),
		(),
		()
	)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/years/{$year}/search/banks")
	%output:media-type("application/json")
	%output:method("json")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:banksJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$limit as xs:string*
) {
	dmsearch:banksXML($user, $tenant, $year, $q, $limit)
};

(:
	GET /api/xml/tenants/{tenant}/years/{year}/search/banks/{kto}?q=&limit=
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/search/banks/{$kto}")
	%output:media-type("text/xml")
	%output:method("xml")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:bankXML(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$kto as xs:string,
	$q as xs:string*,
	$limit as xs:string*
) {
	search:year(
		$main:home-data,
		$tenant,
		$year,
		($q[1], '')[1],
		'banking',
		local:limit($limit),
		(),
		$kto,
		()
	)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/years/{$year}/search/banks/{$kto}")
	%output:media-type("application/json")
	%output:method("json")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
function dmsearch:bankJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$kto as xs:string,
	$q as xs:string*,
	$limit as xs:string*
) {
	dmsearch:bankXML($user, $tenant, $year, $kto, $q, $limit)
};

(:
	GET /api/xml/tenants/{tenant}/years/{year}/search/mail?q=&limit=&folder=
:)
declare
	%rest:GET
	%rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/search/mail")
	%output:media-type("text/xml")
	%output:method("xml")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
	%rest:query-param("folder", "{$folder}", "INBOX")
function dmsearch:mailXML(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$limit as xs:string*,
	$folder as xs:string*
) {
	search:year(
		$main:home-data,
		$tenant,
		$year,
		($q[1], '')[1],
		'mail',
		local:limit($limit),
		(),
		(),
		($folder[1], 'INBOX')[1]
	)
};

declare
	%rest:GET
	%rest:path("/docman/json/tenants/{$tenant}/years/{$year}/search/mail")
	%output:media-type("application/json")
	%output:method("json")
	%rest:query-param("user", "{$user}", "Guest")
	%rest:query-param("q", "{$q}", "")
	%rest:query-param("limit", "{$limit}", "")
	%rest:query-param("folder", "{$folder}", "INBOX")
function dmsearch:mailJSON(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string*,
	$limit as xs:string*,
	$folder as xs:string*
) {
	dmsearch:mailXML($user, $tenant, $year, $q, $limit, $folder)
};
