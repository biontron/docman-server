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

(: /rest/db/apps/docman/modules/module_tenant.xqm :)

xquery version "3.1";

module namespace tenant = "http://bintellix.com/docman/tenant";

declare namespace docman = "http://docman.bintellix.com";

import module namespace user = "http://bintellix.com/docman/user" at "/db/apps/docman/modules/module_user.xqm";
import module namespace auth = "http://bintellix.com/docman/auth" at "/db/apps/docman/modules/module_auth.xqm";
import module namespace files = "http://bintellix.com/docman/files" at "/db/apps/docman/modules/module_files.xqm";

declare function tenant:existsTenant($dm-home-data as xs:string, $tenant-id as xs:string) as xs:boolean {
	let $collection := $dm-home-data
	let $tenants := xmldb:get-child-collections(xs:anyURI($collection))
	return
		if (exists(index-of($tenants, $tenant-id))) then
			true()
		else
			false()
};


declare function tenant:listTenants($dm-home-data as xs:string) as node()? {
	tenant:listTenants($dm-home-data, ())
};

(: Sichtbar für DBA, Gruppenmitglieder und weiterhin für weltweit lesbare Mandanten. :)
declare function tenant:listTenants($dm-home-data as xs:string, $credentials as xs:string*) as node()? {
	let $username := user:username-from($credentials)
	let $dba := user:isDba-user($username)
	let $groups := auth:user-groups($username)
	return
	<Tenants version="1.0">
	{
		for $collection in xmldb:get-child-collections(xs:anyURI($dm-home-data))
		let $uri := xs:anyURI($dm-home-data || '/' || $collection)
		let $mode :=
			try { string(sm:get-permissions($uri)/@mode) }
			catch * { '' }
		where doc-available($dm-home-data || '/' || $collection || '/tenant.dm.xml')
			and (
				$dba
				or $groups = $collection
				or substring($mode, 7, 1) = 'r'
			)
		return tenant:getTenant($dm-home-data, $collection)
	}
	</Tenants>
};


declare function tenant:getTenant($dm-home-data as xs:string, $tenant-id as xs:string) as node()? {
	let $tenant-collection := $dm-home-data||'/'||$tenant-id
	let $tenant-details := doc($tenant-collection||'/tenant.dm.xml')
	let $email := $tenant-details/Tenant/EmailAccount
	return
	<Tenant version="1.0" id="{$tenant-id}">
		{$tenant-details/Tenant/@priority}
		{
			if ($tenant-details/Tenant/Name) then
				<Name>{$tenant-details/Tenant/Name/text()}</Name>
			else
				<Name>{$tenant-id} (leer)</Name>
		}
		{
			if (exists($tenant-details/Tenant/dateFormat)) then
				<dateFormat>{string($tenant-details/Tenant/dateFormat)}</dateFormat>
			else ()
		}
		{
			if (exists($tenant-details/Tenant/currency)) then
				<currency>{string($tenant-details/Tenant/currency)}</currency>
			else ()
		}
		{
			if (exists($tenant-details/Tenant/currencies)) then
				<currencies>{string($tenant-details/Tenant/currencies)}</currencies>
			else ()
		}
		{
			if (exists($email)) then
				<EmailAccount>
					<Hostname>{string($email/Hostname)}</Hostname>
					<Port>{string($email/Port)}</Port>
					<TlsMode>{
						let $mode := lower-case(normalize-space(string($email/TlsMode)))
						return
							if ($mode = ('tls', 'starttls', 'none')) then $mode
							else if (string($email/Protocol) = 'imaps' or string($email/@protocol) = 'imaps') then 'tls'
							else 'tls'
					}</TlsMode>
					<Username>{string($email/Username)}</Username>
					<Password>{
						if (normalize-space(string($email/Password)) = '') then ''
						else '********'
					}</Password>
				</EmailAccount>
			else ()
		}
		<CompanyPaperFiles>
		{
			let $folders :=
				try { files:list-folders($dm-home-data, $tenant-id) }
				catch * { () }
			for $folder in $folders
			return
				<CompanyPaperFile>{$folder}</CompanyPaperFile>
		}
		</CompanyPaperFiles>
		{
			let $access := $tenant-details/Tenant/Access
			return
				if (empty($access)) then ()
				else if (exists($access/Group/Users)) then $access
				else
					<Access>
						<Group id="{if (normalize-space(string($access/Group/@id)) != '') then string($access/Group/@id) else $tenant-id}">
							<Users>{$access/Users/User}</Users>
						</Group>
					</Access>
		}
	</Tenant>
};

(: Neuen Mandanten anlegen (nur DBA): Collection, tenant.dm.xml, Gruppe, Basisordner. :)
declare function tenant:createTenant($dm-home-data as xs:string, $body as node(), $credentials as xs:string*) as element(Tenant) {
	if (not(user:isDba-user(user:username-from($credentials)))) then
		fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Nur Docman-Admin (dba).')
	else
		let $incoming := if ($body/self::Tenant) then $body else $body/Tenant
		let $tenant-id := normalize-space(string($incoming/@id))
		let $name := normalize-space(string($incoming/Name))
		let $priority :=
			if (exists($incoming/@priority) and normalize-space(string($incoming/@priority)) != '') then
				normalize-space(string($incoming/@priority))
			else
				'0'
		return
			if (empty($incoming)) then
				fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Tenant-XML fehlt.')
			else if ($tenant-id = '' or not(matches($tenant-id, '^[A-Za-z0-9_-]+$'))) then
				fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Ungültige Tenant-ID.')
			else if ($name = '') then
				fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Anzeigename fehlt.')
			else if (tenant:existsTenant($dm-home-data, $tenant-id)) then
				fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), concat('Tenant existiert: ', $tenant-id))
			else
				let $col := $dm-home-data || '/' || $tenant-id
				let $group :=
					if (sm:group-exists($tenant-id)) then ()
					else sm:create-group($tenant-id, concat('Docman tenant ', $tenant-id))
				let $created :=
					if (xmldb:collection-available($col)) then ()
					else xmldb:create-collection($dm-home-data, $tenant-id)
				let $access :=
					<Access>
						<Group id="{$tenant-id}">
							<Users>
								<User id="admin"/>
							</Users>
						</Group>
					</Access>
				let $doc :=
					<Tenant id="{$tenant-id}" priority="{$priority}">
						<Name>{$name}</Name>
						{$access}
					</Tenant>
				let $store := xmldb:store($col, 'tenant.dm.xml', $doc)
				let $folders :=
					for $folder in ('trash', 'business-paper')
					return
						if (xmldb:collection-available($col || '/' || $folder)) then ()
						else xmldb:create-collection($col, $folder)
				let $rights := tenant:applyPermissions($dm-home-data, $tenant-id)
				return tenant:getTenant($dm-home-data, $tenant-id)
};

(: Mandanten-Collection löschen (nur DBA). :)
declare function tenant:deleteTenant($dm-home-data as xs:string, $tenant-id as xs:string) as element(deleted) {
	if (not(user:isDba())) then
		fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Nur Docman-Admin (dba).')
	else
		let $id := normalize-space($tenant-id)
		return
			if ($id = '' or not(tenant:existsTenant($dm-home-data, $id))) then
				fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), concat('Tenant fehlt: ', $id))
			else
				let $col := $dm-home-data || '/' || $id
				let $removed := xmldb:remove($col)
				return <deleted id="{$id}"/>
};

(: Schreibt Tenant-Stammdaten inkl. E-Mail-Zugang; Access bleibt aus der bestehenden Datei erhalten. :)
declare function tenant:storeTenant($dm-home-data as xs:string, $tenant-id as xs:string, $body as node()) {
	let $path := $dm-home-data||'/'||$tenant-id
	let $stored := doc($path||'/tenant.dm.xml')/Tenant
	let $incoming := if ($body/self::Tenant) then $body else $body/Tenant
	return
		if (empty($stored)) then
			fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), concat('Tenant ', $tenant-id, ' existiert nicht.'))
		else if (empty($incoming)) then
			fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Tenant-XML fehlt.')
		else
			let $password-in := normalize-space(string($incoming/EmailAccount/Password))
			let $password :=
				if (empty($incoming/EmailAccount)) then
					string($stored/EmailAccount/Password)
				else if ($password-in = '' or matches($password-in, '^\*+$')) then
					string($stored/EmailAccount/Password)
				else
					$password-in
			let $tls :=
				let $mode := lower-case(normalize-space(string($incoming/EmailAccount/TlsMode)))
				return
					if ($mode = ('tls', 'starttls', 'none')) then $mode else 'tls'
			let $port :=
				let $raw := normalize-space(string($incoming/EmailAccount/Port))
				return
					if ($raw castable as xs:integer) then $raw
					else if ($tls = 'tls') then '993'
					else '143'
			let $email-guard :=
				if (empty($incoming/EmailAccount)) then ()
				else user:requirePermission($dm-home-data, $tenant-id, 'email', (), 'CHANGE')
			let $email :=
				if (empty($incoming/EmailAccount)) then
					$stored/EmailAccount
				else
					<EmailAccount>
						<Hostname>{normalize-space(string($incoming/EmailAccount/Hostname))}</Hostname>
						<Port>{$port}</Port>
						<TlsMode>{$tls}</TlsMode>
						<Username>{normalize-space(string($incoming/EmailAccount/Username))}</Username>
						<Password>{$password}</Password>
					</EmailAccount>
			let $priority :=
				if (exists($incoming/@priority) and string($incoming/@priority) != '') then $incoming/@priority
				else $stored/@priority
			let $name :=
				if (normalize-space(string($incoming/Name)) != '') then normalize-space(string($incoming/Name))
				else string($stored/Name)
			let $next :=
				<Tenant id="{$tenant-id}">
					{$priority}
					<Name>{$name}</Name>
					{
						if (exists($incoming/dateFormat)) then <dateFormat>{normalize-space(string($incoming/dateFormat))}</dateFormat>
						else $stored/dateFormat
					}
					{
						if (exists($incoming/currency)) then <currency>{normalize-space(string($incoming/currency))}</currency>
						else $stored/currency
					}
					{
						if (exists($incoming/currencies)) then <currencies>{normalize-space(string($incoming/currencies))}</currencies>
						else $stored/currencies
					}
					{$email}
					{$stored/Access}
				</Tenant>
			let $store := xmldb:store($path, 'tenant.dm.xml', $next)
			return tenant:getTenant($dm-home-data, $tenant-id)
};

declare function tenant:list-collections($collection as xs:string) as xs:string* {
	for $child in xmldb:get-child-collections($collection)
	let $child-collection := concat($collection, '/', $child)
	return
		if (xmldb:collection-available($child-collection)) then
			(tenant:list-collections($child-collection), $child-collection)
		else
			()
};

(: SM-Owner/Group und Access-Normalisierung für einen Mandanten (kein fachliches @rights). :)
declare function tenant:applyPermissions($dm-home-data as xs:string, $tenant-id as xs:string) as element(Permissions) {
	if (not(tenant:existsTenant($dm-home-data, $tenant-id))) then
		fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Tenant not found: ' || $tenant-id)
	else
		let $tenant-col := $dm-home-data || '/' || $tenant-id
		let $access := user:accessNode($dm-home-data, $tenant-id)
		let $group-id := user:groupId($access, $tenant-id)
		let $collections := (xs:anyURI($tenant-col), tenant:list-collections($tenant-col))
		let $set :=
			for $collection in $collections
			return (
				sm:chown($collection, 'admin'),
				sm:chgrp($collection, $group-id),
				sm:chmod($collection, 'rwxrwx---'),
				for $file in xmldb:get-child-resources($collection)
				let $uri := xs:anyURI($collection || '/' || $file)
				return (
					sm:chown($uri, 'admin'),
					sm:chgrp($uri, $group-id),
					sm:chmod($uri, 'rwxrw----')
				)
			)
		let $normalized :=
			if (empty($access)) then ()
			else user:storeAccess($dm-home-data, $tenant-id, $access)
		return
			<Permissions tenant="{$tenant-id}" owner="admin" group="{$group-id}" collections="{count($collections)}">
				{$normalized}
				<smMembers>{string-join(sm:get-group-members($group-id), ', ')}</smMembers>
			</Permissions>
};

declare function tenant:reindex($dm-home-data as xs:string, $tenant-id as xs:string) as element(ReIndex) {
	if (not(tenant:existsTenant($dm-home-data, $tenant-id))) then
		fn:error(QName('http://www.w3.org/2005/xqt-errors', 'FOER0000'), 'Tenant not found: ' || $tenant-id)
	else
		let $col := $dm-home-data || '/' || $tenant-id
		let $done := xmldb:reindex($col)
		return <ReIndex tenant="{$tenant-id}" done="{$done}" collection="{$col}"/>
};

