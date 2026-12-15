xquery version "3.1";

(:
	Basis-Setup: Rechte, User/Gruppe, collection.xconf kopieren, RESTXQ registrieren.
	Ohne HBCI, Reindex, DI-Scheduler, Tenant-Walk.

	https://localhost:8443/exist/rest/db/apps/docman/initialize.xqy
	REST: POST /api/xml/initialize/docman
:)

declare namespace exist = "http://exist.sourceforge.net/NS/exist";
declare namespace request="http://exist-db.org/xquery/request";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";
declare namespace expath = "http://expath.org/ns/pkg";
declare namespace file = "http://exist-db.org/xquery/file";

import module namespace repair="http://exist-db.org/xquery/repo/repair"
	at "resource:org/exist/xquery/modules/expathrepo/repair.xql";

declare option exist:timeout "600000";

declare function local:list-collections($Collection as xs:string) as xs:string* {
	(: Diese Bäume nur als Collection merken, nicht betreten.
	   data: Mandanten. token-store: get-child-collections wirft bei rwx------.
	   intelligence: .venv, Rechte nur lesend und pauschal. webapp: React-Build, Rechte pauschal. :)
	try {
		for $child in xmldb:get-child-collections($Collection)
		let $childCollection := concat($Collection, '/', $child)
		return
			try {
				if (not(xmldb:collection-available($childCollection))) then
					"Error: Collection " || $childCollection || " is listed but does not exist."
				else if ($child = ('data', 'token-store', 'intelligence', 'webapp', '_webapp')) then
					$childCollection
				else
					(local:list-collections($childCollection), $childCollection)
			} catch * {
				"Error: " || $err:description || " (" || $childCollection || ")"
			}
	} catch * {
		"Error: " || $err:description || " (" || $Collection || ")"
	}
};

(: WebApp ohne Rechte-Vergleich überschreiben. Ein Modus für den ganzen Baum. :)
declare function local:overwrite-tree(
	$path as xs:string,
	$col-mode as xs:string,
	$file-mode as xs:string,
	$owner as xs:string,
	$group as xs:string
) as element(Overwrite) {
	if (not(xmldb:collection-available($path))) then
		<Overwrite path="{$path}" collections="0" files="0" status="missing"/>
	else
		let $node := local:overwrite-node($path, $col-mode, $file-mode, $owner, $group)
		return
			<Overwrite path="{$path}" collections="{$node/@collections}" files="{$node/@files}" status="set"/>
};

declare function local:overwrite-node(
	$path as xs:string,
	$col-mode as xs:string,
	$file-mode as xs:string,
	$owner as xs:string,
	$group as xs:string
) as element(Node) {
	let $_col := (
		sm:chmod(xs:anyURI($path), $col-mode),
		if ($owner = '') then () else sm:chown(xs:anyURI($path), $owner),
		if ($group = '') then () else sm:chgrp(xs:anyURI($path), $group)
	)
	let $files := xmldb:get-child-resources($path)
	let $_files :=
		for $name in $files
		let $uri := xs:anyURI($path || '/' || $name)
		return (
			sm:chmod($uri, $file-mode),
			if ($owner = '') then () else sm:chown($uri, $owner),
			if ($group = '') then () else sm:chgrp($uri, $group)
		)
	let $children :=
		for $child in xmldb:get-child-collections($path)
		return local:overwrite-node($path || '/' || $child, $col-mode, $file-mode, $owner, $group)
	return
		<Node
			collections="{1 + sum($children/@collections)}"
			files="{count($files) + sum($children/@files)}"/>
};

declare function local:permissions($path as item()) as element()? {
	try {
		let $raw := sm:get-permissions(xs:anyURI(string($path)))
		return ($raw/sm:permission, $raw[self::element()][@mode])[1]
	} catch * {
		()
	}
};

declare function local:clear-acl-if-present($path as item()) as item()? {
	let $perm := local:permissions($path)
	let $raw-entries := string(($perm//*:acl/@entries)[1])
	let $entries := if ($raw-entries castable as xs:integer) then xs:integer($raw-entries) else 0
	return
		if ($entries gt 0 or exists($perm//*:ace)) then
			sm:clear-acl(xs:anyURI(string($path)))
		else
			()
};

declare function local:chmod($path as item(), $mode as xs:string) as item()? {
	let $perm := local:permissions($path)
	return
		if (string($perm/@mode) = $mode) then ()
		else sm:chmod(xs:anyURI(string($path)), $mode)
};

declare function local:chown($path as item(), $owner as xs:string) as item()? {
	let $perm := local:permissions($path)
	return
		if (string($perm/@owner) = $owner) then ()
		else sm:chown(xs:anyURI(string($path)), $owner)
};

declare function local:chgrp($path as item(), $group as xs:string) as item()? {
	let $perm := local:permissions($path)
	return
		if (string($perm/@group) = $group) then ()
		else sm:chgrp(xs:anyURI(string($path)), $group)
};

declare function local:ensure-collection($path as xs:string) as xs:string {
	if ($path = '' or $path = '/') then
		'/db'
	else if (xmldb:collection-available($path)) then
		$path
	else
		let $parent := replace($path, '/[^/]+$', '')
		let $name := replace($path, '^.*/', '')
		let $_ := local:ensure-collection(if ($parent = '') then '/db' else $parent)
		return
			if (xmldb:collection-available($path)) then
				$path
			else
				xmldb:create-collection(if ($parent = '') then '/db' else $parent, $name)
};

(: Index-Config aus initialize/ nach /db/system/config — ohne Reindex. :)
declare function local:deploy-index-config($root as xs:string) as element(IndexConfig) {
	let $src := $root || '/initialize/collection.xconf'
	let $target-col := '/db/system/config/db/apps/docman/data'
	let $target := $target-col || '/collection.xconf'
	return
		if (not(doc-available($src))) then
			<IndexConfig status="missing-source" source="{$src}" target="{$target}"/>
		else
			try {
				let $ensure := local:ensure-collection($target-col)
				let $stored := xmldb:store($target-col, 'collection.xconf', doc($src))
				return
					<IndexConfig status="stored" source="{$src}" target="{$stored}" available="{doc-available($target)}"/>
			} catch * {
				<IndexConfig status="error" source="{$src}" target="{$target}">{$err:description}</IndexConfig>
			}
};

declare function local:set-users($RootCollection as xs:string, $Owner as xs:string, $Group as xs:string) as node() {
	<collections>
	{
		for $Collection in (local:list-collections($RootCollection), xs:anyURI($RootCollection))
		where not(starts-with(string($Collection), 'Error:'))
			and not(starts-with(string($Collection), $RootCollection || '/data'))
			and not(starts-with(string($Collection), $RootCollection || '/token-store'))
			and not(starts-with(string($Collection), $RootCollection || '/intelligence'))
			and not(starts-with(string($Collection), $RootCollection || '/webapp'))
			and not(starts-with(string($Collection), $RootCollection || '/_webapp'))
		return
			<collection>
			{ local:chown($Collection, $Owner) }
			{ local:chgrp($Collection, $Group) }
			{
				for $FileName in xmldb:get-child-resources($Collection)
				let $file := $Collection||'/'||$FileName
				return (
					local:chown($file, $Owner)
					,
					local:chgrp($file, $Group)
				)
			}
			</collection>
	}
	</collections>
};

declare function local:set-rights($RootCollection as xs:string) as element(SetRights) {
	(: Basis-Rechte für App-Tree; /data nur Collection-Modus, kein Tenant-Walk. :)
	let $collections :=
		for $Collection in (local:list-collections($RootCollection), xs:anyURI($RootCollection))
		where (
				not(starts-with(string($Collection), $RootCollection || '/data/'))
				or string($Collection) = $RootCollection || '/data'
			)
			and not(starts-with(string($Collection), $RootCollection || '/intelligence'))
			and not(starts-with(string($Collection), $RootCollection || '/webapp'))
			and not(starts-with(string($Collection), $RootCollection || '/_webapp'))
		return $Collection
	let $results :=
		for $Collection in $collections
		return
			if (starts-with($Collection, 'Error:')) then
				<error>{$Collection}</error>
			else
				let $_collection :=
					if (matches($Collection, $RootCollection||'/modules$')) then
						local:chmod($Collection, 'rwxr-xr-x')
					else if (matches($Collection, $RootCollection||'/modules/functions$')) then
						local:chmod($Collection, 'rwxr-xr-x')
					else if (matches($Collection, $RootCollection||'/initialize$')) then
						local:chmod($Collection, 'rwxr-xr-x')
					else if (starts-with($Collection, $RootCollection||'/token-store')) then
						(
							local:chmod($Collection, 'rwx------'),
							local:chown($Collection, 'admin'),
							local:chgrp($Collection, 'dba')
						)
					else if (starts-with($Collection, $RootCollection||'/data')) then
						local:chmod($Collection, 'rwxrwx---')
					else
						local:chmod($Collection, 'rwxrwx--x')
				let $WebUri := substring-after($Collection, $RootCollection)
				for $FileName in xmldb:get-child-resources($Collection)
				let $FileUri := $Collection||'/'||$FileName
				return
					if (matches($FileName, '__contents__.xml$')) then
						let $_ := xmldb:remove($Collection, $FileName)
						return ()
					else if (matches($FileName, '.DS_Store$')) then
						let $_ := xmldb:remove($Collection, $FileName)
						return ()
					else
						let $_clear := local:clear-acl-if-present($FileUri)
						let $error :=
							if (starts-with($WebUri, '/token-store')) then
								let $_ := (
									local:chmod($FileUri, 'rw-------'),
									local:chown($FileUri, 'admin'),
									local:chgrp($FileUri, 'dba')
								)
								return ()
							else if (matches($WebUri, '^$') and matches($FileName, '^controller.xql$')) then
								let $_ := local:chmod($FileUri, 'rwxr-xr-x')
								return ()
							else if (matches($WebUri, '^$')) then
								if (matches($FileName, '^initialize\.xqy$')) then
									let $_ := local:chmod($FileUri, 'rwsr-xr-x')
									return ()
								else if (matches($FileName, '\.(ico|txt)$')) then
									let $_ := local:chmod($FileUri, 'rwxrwxr-x')
									return ()
								else if (matches($FileName, '\.(xml)$')) then
									let $_ := local:chmod($FileUri, 'rwxrwxr-x')
									return ()
								else
									let $_ := local:chmod($FileUri, 'rwxr-xr-x')
									return ()
							else if (matches($WebUri, '^/initialize') and matches($FileName, '^restxq-[a-z\-]+\.xqy$')) then
								let $_ := local:chmod($FileUri, 'rwxrwx--x')
								return ()
							else if (matches($WebUri, '^/initialize') and matches($FileName, '^module_.*\.(xqm|xqy)$')) then
								let $_ := local:chmod($FileUri, 'rwsr-xr-x')
								return ()
							else if (matches($WebUri, '^/initialize') and matches($FileName, '\.(xconf|xar)$')) then
								let $_ := local:chmod($FileUri, 'rw-r-----')
								return ()
							else if (matches($WebUri, '^/initialize')) then
								let $_ := local:chmod($FileUri, 'rwxr-xr-x')
								return ()
							else if (matches($WebUri, '^/modules') and matches($FileName, '^(restxq-email\.xqy|module_email\.xqm)$')) then
								let $_ := local:chmod($FileUri, 'rwsrwxr-x')
								return ()
							else if (matches($WebUri, '^/modules') and matches($FileName, '^(module_document-intelligence\.xqm|document_intelligence_process\.xqy|document_intelligence_check\.xqy|document_intelligence_reset\.xqy|document_intelligence_restart\.xqy|document_intelligence_queue\.xqy)$')) then
								let $_ := local:chmod($FileUri, 'rwsr-xr-x')
								return ()
							else if (matches($WebUri, '^/modules') and matches($FileName, '^(module_auth|module_tenant|module_user)\.xqm$')) then
								(: Setuid: Bearer läuft als guest. Token-Store, Mandanten und Benutzer-Admin brauchen den Owner. :)
								let $_ := local:chmod($FileUri, 'rwsr-xr-x')
								return ()
							else if (matches($WebUri, '^/modules') and matches($FileName, '^restxq-[a-z\-]+\.xqy$')) then
								(: Setuid: Bearer-API läuft bei eXist als guest; DB-Zugriff + App-Rechte über user:* :)
								let $_ := local:chmod($FileUri, 'rwsr-xr-x')
								return ()
							else if (matches($WebUri, '^/modules') and matches($FileName, '^module_[a-z\-]+\.xqm$')) then
								let $_ := local:chmod($FileUri, 'rwxrwxr-x')
								return ()
							else if (matches($WebUri, '^/modules')) then
								let $_ := local:chmod($FileUri, 'rwxrwx--x')
								return ()
							else if (matches($WebUri, '^/views')) then
								let $_ := local:chmod($FileUri, 'rwxr-xr-x')
								return ()
							else if (matches($WebUri, '^/resources') or matches($WebUri, '^/recources')) then
								let $_ := local:chmod($FileUri, 'rwxr-xr-x')
								return ()
							else if (matches($WebUri, '^/data')) then
								let $_ := local:chmod($FileUri, 'rwxrw----')
								return ()
							else if (matches($WebUri, '^/docu')) then
								let $_ := local:chmod($FileUri, 'rwxr-xr-x')
								return ()
							else
								let $_ := local:chmod($FileUri, 'rwxr-xr-x')
								return <error type="4" weburi="{$WebUri}" file="{$FileName}">File is not part of list!</error>
						return ($error, <file/>)
	let $errors := $results[self::error]
	let $files := count($results[self::file])
	let $collections-count := count($collections[not(starts-with(., 'Error:'))])
	return
		<SetRights collections="{$collections-count}" files="{$files}" errors="{count($errors)}">
			{$errors}
		</SetRights>
};

declare function local:register-restxq($col as xs:string) as element(RestXqModule)* {
	for $FileName in xmldb:get-child-resources($col)
	where starts-with($FileName, 'restxq-')
	return
		<RestXqModule name="{$col||'/'||$FileName}">
		{ exrest:register-module(xs:anyURI($col||'/'||$FileName)) }
		</RestXqModule>
};

let $CurrentRootPath := replace(system:get-module-load-path(), '^(xmldb:exist://)?(embedded-eXist-server)?(.+)(general/functions)$','$3')
let $CurrentRoot := replace($CurrentRootPath,'/$','')

let $newGroup := if (sm:group-exists('docman')) then () else sm:create-group ('docman', 'The usergroup for the DocMan App')
let $hbci-pass := normalize-space(string(environment-variable('DOCMAN_HBCI_PASSWORD')))
let $newuser := if (sm:list-users() = 'bix-accounting' or $hbci-pass = '') then () else sm:create-account('bix-accounting', $hbci-pass, 'docman', ())
let $testGroup := if (sm:list-groups() = 'test') then () else sm:create-group('test')
let $demoGroup := if (sm:group-exists('demo')) then () else sm:create-group('demo', 'Demo tenant group')

let $repair := repair:repair($CurrentRoot)
let $FolderData := xmldb:create-collection($CurrentRoot, 'data')
let $FolderTokenStore :=
	try {
		let $store-col :=
			if (xmldb:collection-available($CurrentRoot || '/token-store')) then
				$CurrentRoot || '/token-store'
			else
				xmldb:create-collection($CurrentRoot, 'token-store')
		let $tokens-col :=
			if (xmldb:collection-available($store-col || '/tokens')) then
				$store-col || '/tokens'
			else
				xmldb:create-collection($store-col, 'tokens')
		(: Drop legacy locations under /data/_auth or /auth-data if present. :)
		let $drop-legacy :=
			(
				if (xmldb:collection-available($CurrentRoot || '/data/_auth')) then
					try { xmldb:remove($CurrentRoot || '/data/_auth') } catch * { () }
				else (),
				if (xmldb:collection-available($CurrentRoot || '/auth-data')) then
					try { xmldb:remove($CurrentRoot || '/auth-data') } catch * { () }
				else ()
			)
		let $_ :=
			(
				local:chmod($store-col, 'rwx------'),
				local:chown($store-col, 'admin'),
				local:chgrp($store-col, 'dba'),
				local:clear-acl-if-present($store-col),
				local:chmod($tokens-col, 'rwx------'),
				local:chown($tokens-col, 'admin'),
				local:chgrp($tokens-col, 'dba'),
				local:clear-acl-if-present($tokens-col)
			)
		return $tokens-col
	} catch * {
		$CurrentRoot || '/token-store/tokens'
	}
let $FolderInit := local:ensure-collection($CurrentRoot || '/initialize')

let $resSetRights := local:set-rights($CurrentRoot)
let $userAccess := local:set-users($CurrentRoot||'/','admin','docman')
let $webapp := (
	local:overwrite-tree($CurrentRoot || '/webapp', 'rwxr-xr-x', 'rwxr-xr-x', 'admin', 'docman'),
	local:overwrite-tree($CurrentRoot || '/_webapp', 'rwxr-xr-x', 'rwxr-xr-x', 'admin', 'docman'),
	(: Collections brauchen x, sonst ist der Baum nicht lesbar. Dateien nur r. :)
	local:overwrite-tree($CurrentRoot || '/intelligence', 'r-xr-xr-x', 'r--r--r--', '', '')
)

let $restXqModules := (
	local:register-restxq($CurrentRoot||'/modules'),
	local:register-restxq($CurrentRoot||'/initialize')
)

let $invalidRestXqModules := exrest:invalid-modules()

let $index-config := local:deploy-index-config($CurrentRoot)

return
<result>
	{$index-config}
	<Environment>
		<CurrentRoot>{$CurrentRoot}</CurrentRoot>
		<ModuleLoadPath>{system:get-module-load-path()}</ModuleLoadPath>
		<RepoRoot>{repo:get-root()}</RepoRoot>
	</Environment>
	{$resSetRights}
	{$webapp}
	<RestXq>
		{$restXqModules}
		{
			if ($invalidRestXqModules != ()) then
				<error>Invalid RestXqModules: {$invalidRestXqModules}</error>
			else
				()
		}
		{$invalidRestXqModules}
		<MissingDependencies>{exrest:missing-dependencies()}</MissingDependencies>
	</RestXq>
</result>
