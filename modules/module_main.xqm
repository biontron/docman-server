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

module namespace main = "http://bintellix.com/docman/main";

declare namespace request = "http://exist-db.org/xquery/request";

declare variable $main:deployment-uri := '/db/apps/docman/deployment.xml';

declare function main:configured-path($name as xs:string, $fallback as xs:string) as xs:string {
    let $configured :=
        if (doc-available($main:deployment-uri)) then
            normalize-space(doc($main:deployment-uri)/config/*[local-name() = $name])
        else
            ''
    return
        if ($configured ne '') then $configured else $fallback
};

declare function main:request-origin() as xs:string {
    let $configured := main:configured-path('origin', '')
    return
        if ($configured ne '') then replace($configured, '/+$', '')
        else
            try {
                let $proto := lower-case(normalize-space(request:get-header('X-Forwarded-Proto')))
                let $host := normalize-space(request:get-header('Host'))
                let $scheme := if ($proto = ('http', 'https')) then $proto else 'https'
                return if ($host eq '') then '' else concat($scheme, '://', $host)
            } catch * {
                ''
            }
};

(: Proxy-Pfade, solange deployment.xml fehlt. Das Test-XAR legt die Datei mit den eXist-Pfaden an. :)
declare variable $main:home-web-gui := main:configured-path('gui', '/app');
declare variable $main:home-web-api := main:configured-path('api', '/api/xml');

declare variable $main:home-data := '/db/apps/docman/data';
declare variable $main:home-token-store := '/db/apps/docman/token-store';
declare variable $main:home-views := '/db/apps/docman/views';
