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

module namespace files = "http://bintellix.com/docman/files";

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";

(:
	DB-Pfade parallel zu Jahresordnern:
	  $home/$tenant/business-paper
	  $home/$tenant/trash
	API/UI heißen weiterhin /papers/…
:)

declare function files:tenant-root($home-data as xs:string, $tenant as xs:string) as xs:string {
	$home-data || '/' || $tenant
};

declare function files:collection($home-data as xs:string, $tenant as xs:string, $folder as xs:string) as xs:string {
	files:tenant-root($home-data, $tenant) || '/' || $folder
};

declare function files:ensure-folder($home-data as xs:string, $tenant as xs:string, $folder as xs:string) as xs:string {
	let $tenant-col := files:tenant-root($home-data, $tenant)
	let $col := files:collection($home-data, $tenant, $folder)
	let $_ :=
		if (xmldb:collection-available($col)) then ()
		else if (xmldb:collection-available($tenant-col) and $folder != '') then xmldb:create-collection($tenant-col, $folder)
		else ()
	return $col
};

declare function files:valid-folder($folder as xs:string) as xs:boolean {
	$folder != ''
	and matches($folder, '^[A-Za-z0-9][A-Za-z0-9._-]*$')
	and not(matches($folder, '^[0-9]{4}$'))
};

(: Interne Ablagen: nicht als Papers listen. trash ist sichtbar, aber geschützt. :)
declare function files:internal-folder($folder as xs:string) as xs:boolean {
	$folder = ('papers', 'intelligence')
};

declare function files:protected-folder($folder as xs:string) as xs:boolean {
	$folder = 'trash'
};

(: Abwärtskompatibel: intern oder geschützt. :)
declare function files:system-folder($folder as xs:string) as xs:boolean {
	files:internal-folder($folder) or files:protected-folder($folder)
};

(: Falls fälschlich unter $tenant/papers/… angelegt: zurück nach $tenant/{folder}.
   business-papers → business-paper; trash → $tenant/trash. :)
declare function files:restore-from-nested-papers($home-data as xs:string, $tenant as xs:string) as item()* {
	let $tenant-col := files:tenant-root($home-data, $tenant)
	let $nested := $tenant-col || '/papers'
	return
		if (not(xmldb:collection-available($nested))) then ()
		else
			(
				for $folder in xmldb:get-child-collections($nested)
				let $from := $nested || '/' || $folder
				let $target :=
					if ($folder = ('business-papers', 'business-paper')) then 'business-paper'
					else $folder
				let $to := $tenant-col || '/' || $target
				return
					try {
						if (xmldb:collection-available($to)) then
							(
								for $r in xmldb:get-child-resources($from)
								where empty(index-of(xmldb:get-child-resources($to), $r))
								return xmldb:move($from, $to, $r)
								,
								for $c in xmldb:get-child-collections($from)
								where not(xmldb:collection-available($to || '/' || $c))
								return xmldb:move($from || '/' || $c, $to)
								,
								(: Quellordner leeren/entfernen, wenn leer :)
								if (
									empty(xmldb:get-child-collections($from))
									and empty(xmldb:get-child-resources($from))
								) then xmldb:remove($from)
								else ()
							)
						else if ($folder = $target) then
							xmldb:move($from, $tenant-col)
						else
							(: erst verschieben, dann umbenennen :)
							let $moved := xmldb:move($from, $tenant-col)
							return
								if (xmldb:collection-available($tenant-col || '/' || $folder)
									and not(xmldb:collection-available($to))) then
									try { xmldb:rename($tenant-col || '/' || $folder, $target) }
									catch * {
										try { xmldb:rename($tenant-col, $folder, $target) }
										catch * { () }
									}
								else ()
					} catch * {
						()
					}
				,
				try {
					if (
						xmldb:collection-available($nested)
						and empty(xmldb:get-child-collections($nested))
						and empty(xmldb:get-child-resources($nested))
					) then xmldb:remove($nested)
					else ()
				} catch * {
					()
				}
			)
};

declare function files:list-folders($home-data as xs:string, $tenant as xs:string) as xs:string* {
	let $_ := files:restore-from-nested-papers($home-data, $tenant)
	let $tenant-col := files:tenant-root($home-data, $tenant)
	let $ensure-trash :=
		if (xmldb:collection-available($tenant-col)) then files:ensure-folder($home-data, $tenant, 'trash')
		else ()
	return
		if (not(xmldb:collection-available($tenant-col))) then ()
		else
			for $folder in distinct-values((
				xmldb:get-child-collections($tenant-col),
				'trash'
			))
			where files:valid-folder($folder)
				and not(files:internal-folder($folder))
			order by if ($folder = 'trash') then 1 else 0, $folder
			return $folder
};

declare function files:accounts-year() as xs:integer {
	year-from-date(current-date())
};

declare function files:index($home-data as xs:string, $tenant as xs:string, $folder as xs:string) {
	let $collection := files:collection($home-data, $tenant, $folder)
	let $year := files:accounts-year()
	let $documents :=
		if (xmldb:collection-available($collection)) then xmldb:get-child-resources($collection)
		else ()
	return
	<CompanyPaperFiles version="1.0" tenantId="{$tenant}" folder="{$folder}">
		<Files>
		{
			for $document in $documents
			where not(di:is-sidecar($document))
			let $ready :=
				if (di:is-document($document)) then
					di:ensure-at($collection, $document, '', '', $year)
				else ()
			order by $document
			return
				<File name="{$document}"
					size="{xmldb:size($collection, $document)}"
					created="{xmldb:created($collection, $document)}">
					{ di:summary-at($collection, $document) }
					{ di:load-at($collection, $document)[self::DocmanIntelligence] }
				</File>
		}
		</Files>
	</CompanyPaperFiles>
};

declare function files:rename(
	$home-data as xs:string,
	$tenant as xs:string,
	$folder as xs:string,
	$document as xs:string,
	$name as xs:string
) {
	let $collection := files:collection($home-data, $tenant, $folder)
	let $pattern := '[A-Za-z0-9_\-\.]+\.(pdf|tif|tiff|png|gif|jpg|jpeg|txt|csv|xml)'
	return
		if (not(files:valid-folder($folder)) or $folder = 'trash') then
			<error>Ungültiger Ordner.</error>
		else if (not(matches($name, $pattern))) then
			<error>Filename "{$name}" is not a valid file name.</error>
		else if (di:is-sidecar($document) or di:is-sidecar($name)) then
			<error>Sidecar-Dateien werden nicht umbenannt.</error>
		else if (index-of(xmldb:get-child-resources($collection), $name) > 0) then
			<error>Filename "{$name}" already exists.</error>
		else
			let $rename := xmldb:rename($collection, $document, $name)
			let $companion := di:follow-at($collection, $document, $name)
			return <result from="{$document}" to="{$name}" status="{$rename}"/>
};

declare function files:toTrash(
	$home-data as xs:string,
	$tenant as xs:string,
	$folder as xs:string,
	$document as xs:string
) {
	let $name := normalize-space($document)
	let $from := files:collection($home-data, $tenant, $folder)
	let $trash := files:ensure-folder($home-data, $tenant, 'trash')
	return
		if (not(files:valid-folder($folder)) or $folder = 'trash') then
			error(xs:QName('files:InvalidFolder'), 'Ungültiger Ordner.')
		else if ($name = '' or di:is-sidecar($name)) then
			error(xs:QName('files:InvalidFile'), concat('Ungültige Datei: ', $name))
		else if (not(xmldb:collection-available($from))) then
			error(xs:QName('files:Missing'), 'Ordner fehlt.')
		else if (empty(index-of(xmldb:get-child-resources($from), $name))) then
			error(xs:QName('files:FileMissing'), concat('Datei fehlt: ', $name))
		else
			let $target :=
				if (empty(index-of(xmldb:get-child-resources($trash), $name))) then $name
				else
					let $stem := replace($name, '\.[^.]+$', '')
					let $ext := if (contains($name, '.')) then '.' || replace($name, '^.*\.', '') else ''
					return ($stem || '_' || format-dateTime(current-dateTime(), '[Y0001][M01][D01][H01][m01][s01]') || $ext)
			let $prepare :=
				if ($target = $name) then ()
				else xmldb:rename($from, $name, $target)
			let $sidecar := di:locate($from, $target)
			let $moved := xmldb:move($from, $trash, $target)
			let $side :=
				if ($sidecar = '') then
					di:ensure-at($trash, $target, '', '', files:accounts-year())
				else
					let $new-side := di:stem($target) || '.dm.xml'
					let $moved-side := xmldb:move($from, $trash, $sidecar)
					let $side-rename :=
						if ($sidecar = $new-side) then ()
						else if (doc-available($trash || '/' || $new-side)) then ()
						else xmldb:rename($trash, $sidecar, $new-side)
					let $final-side := if (doc-available($trash || '/' || $new-side)) then $new-side else $sidecar
					let $node := doc($trash || '/' || $final-side)/DocmanIntelligence
					let $src := if (exists($node/@source)) then update value $node/@source with $target else ()
					return $moved-side
			return <result from="{$name}" to="{$target}" folder="{$folder}" trash="trash" status="{$moved}"/>
};

declare function files:delete($home-data as xs:string, $tenant as xs:string, $folder as xs:string, $document) {
	let $collection := files:collection($home-data, $tenant, $folder)
	let $side := di:locate($collection, $document)
	let $_ := if ($side = '') then () else xmldb:remove($collection, $side)
	return xmldb:remove($collection, $document)
};

declare function files:uploadSingleFile($home-web as xs:string, $home-data as xs:string, $tenant as xs:string, $folder as xs:string) {
	<html xmlns="http://www.w3.org/1999/xhtml">
		<head>
			<title>Upload single file</title>
		</head>
		<body>
			<div>
				<form action="{$home-web}/{$tenant}/papers/{$folder}" enctype="multipart/form-data" method="post">
					<fieldset>
						<legend>Datei hochladen:</legend>
						<input type="file" name="file"/>
						<br/>
						<button type="submit" name="upload" value="file">Senden</button>
					</fieldset>
				</form>
			</div>
		</body>
	</html>
};

declare function files:uploadFolder($home-web as xs:string, $home-data as xs:string, $tenant as xs:string, $folder as xs:string) {
	<html xmlns="http://www.w3.org/1999/xhtml">
	    <head>
			<title>Upload document</title>
	    </head>
	    <body>
	        <form action="{$home-web}/{$tenant}/papers/{$folder}/" method="post" enctype="multipart/form-data">
	            <legend>Verzeichnis hochladen:</legend>
	            <input type="file" name="files[]" size="40" maxlength="100000" multiple="multiple" webkitdirectory="" directory="" mozdirectory=""/>
	            <br/>
	            <button type="submit" name="upload" value="folder">Senden</button>
	        </form>
	    </body>
	</html>
};
