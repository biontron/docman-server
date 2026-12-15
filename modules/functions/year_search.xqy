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

xquery version '3.1';

import module namespace search = "http://bintellix.com/docman/search" at "/db/apps/docman/modules/module_search.xqm";

let $home-data := request:get-attribute('home-data')
let $tenant := request:get-attribute('tenant')
let $year := xs:integer(request:get-attribute('year'))
let $q := request:get-parameter('q', '')
let $scope := request:get-parameter('scope', 'all')
let $limit := request:get-parameter('limit', '')

return
	<result>
		{
			search:year(
				$home-data,
				$tenant,
				$year,
				$q,
				$scope,
				search:limit($limit),
				request:get-parameter('binder', ''),
				request:get-parameter('kto', ''),
				request:get-parameter('folder', '')
			)
		}
	</result>
