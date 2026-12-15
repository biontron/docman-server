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

module namespace transfer = "http://bintellix.com/docman/transfer";

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";
import module namespace document = "http://bintellix.com/docman/document" at "/db/apps/docman/modules/module_document.xqm";

(: import module namespace crypto = "http://expath.org/ns/crypto"; 
import module "http://expath.org/ns/crypto";
:)

declare function local:filed-copies($home-data as xs:string, $tenant as xs:string, $year as xs:integer) as element(Filed)* {
	let $year-col := $home-data || '/' || $tenant || '/' || $year
	for $folder in xmldb:get-child-collections($year-col)
	where not($folder = ('trash', 'transfer'))
	let $collection := $year-col || '/' || $folder
	for $name in xmldb:get-child-resources($collection)
	where ends-with($name, '.dm.xml')
	let $process := doc($collection || '/' || $name)/Process
	for $file in $process/Tasks/*/Files/File
	let $hash :=
		if (matches(string($file/@hashcode), '^[0-9a-f]{64}$')) then
			string($file/@hashcode)
		else
			document:hashcode($home-data, string($file/@src))
	where exists($hash)
	return
		<Filed hash="{$hash}" folder="{$folder}" process="{string($process/@name)}" file="{concat(string($file/@fileName), string($file/@fileExtension))}"/>
};

(: Prozent-Escapes auflösen. Ungültige Folgen bleiben stehen und fallen in die Zeichenregel. :)
declare function local:decode-filename($name as xs:string) as xs:string {
	if (not(contains($name, '%'))) then
		$name
	else
		try { util:unescape-uri($name, 'UTF-8') }
		catch * { $name }
};

(: Stamm ohne Escaping als URL-Parameter: Buchstaben, Ziffern, "_" und "-". "+", "%", "$" und Leerzeichen fallen weg. :)
declare function transfer:safe-stem($stem as xs:string?) as xs:string {
	if (string($stem) = '') then
		''
	else
		let $decoded := local:decode-filename(string($stem))
		let $spaced := translate($decoded, ' ', '_')
		let $cleaned := replace($spaced, '[^A-Za-z0-9_-]+', '-')
		let $trimmed := replace($cleaned, '^-+|-+$', '')
		return
			if ($trimmed = '') then 'datei'
			else $trimmed
};

declare function transfer:safe-name($name as xs:string) as xs:string {
	let $decoded := local:decode-filename($name)
	let $ext :=
		if (matches($decoded, '\.[^.]+$')) then
			lower-case(replace($decoded, '^.*(\.[^.]+)$', '$1'))
		else
			''
	let $stem :=
		if ($ext = '') then $decoded
		else substring($decoded, 1, string-length($decoded) - string-length($ext))
	let $clean := transfer:safe-stem($stem)
	return (if ($clean = '') then 'datei' else $clean) || $ext
};

declare function transfer:mime-for($name as xs:string) as xs:string {
	let $lower := lower-case($name)
	return
		if (ends-with($lower, '.pdf')) then 'application/pdf'
		else if (ends-with($lower, '.png')) then 'image/png'
		else if (ends-with($lower, '.gif')) then 'image/gif'
		else if (ends-with($lower, '.jpg') or ends-with($lower, '.jpeg')) then 'image/jpeg'
		else if (ends-with($lower, '.tif') or ends-with($lower, '.tiff')) then 'image/tiff'
		else if (ends-with($lower, '.txt') or ends-with($lower, '.csv')) then 'text/plain'
		else if (ends-with($lower, '.xml')) then 'application/xml'
		else 'application/octet-stream'
};

(: Erlaubte Upload-Endung (case-insensitive). :)
declare function transfer:split-upload-name($filenameOrig as xs:string) as map(*) {
	let $normalized := replace(local:decode-filename($filenameOrig), '\\', '/')
	let $base := replace($normalized, '.*/', '')
	let $groups := subsequence(
		analyze-string($base, '^(.*)(\.(pdf|tif|tiff|png|gif|jpg|jpeg|txt|csv|xml))$', 'i')//fn:group,
		1
	)
	let $stem := transfer:safe-stem(string($groups[1]))
	let $ext := lower-case(string($groups[2][last()]))
	return map {
		'stem': $stem,
		'ext': $ext,
		'ok': $stem != '' and $ext != ''
	}
};

declare function transfer:unique-store-name($collection as xs:string, $stem as xs:string, $ext as xs:string) as xs:string {
	if (
		not(doc-available($collection || '/' || $stem || $ext))
		and not(util:binary-doc-available($collection || '/' || $stem || $ext))
	) then
		$stem || $ext
	else
		let $suffix :=
			(
				for $i in 1 to 10000
				let $candidate := $stem || '-' || $i || $ext
				where not(doc-available($collection || '/' || $candidate))
					and not(util:binary-doc-available($collection || '/' || $candidate))
				return '-' || $i
			)[1]
		return $stem || (if (exists($suffix)) then $suffix else '-1') || $ext
};

declare function local:upload-entry-name($key as xs:string) as xs:string {
	if (matches($key, '^upload#[0-9]+#')) then
		replace($key, '^upload#[0-9]+#', '')
	else
		$key
};

(: Multipart-Map (Dateiname → Binary) in Collection speichern. :)
declare function transfer:store-uploads($collection as xs:string, $uploads as map(*)) as element()* {
	for $key in map:keys($uploads)
	let $filenameOrig := local:upload-entry-name(string($key))
	let $parts := transfer:split-upload-name($filenameOrig)
	return
		if (not($parts?ok)) then
			<error>File with name '{$filenameOrig}' could not be stored.</error>
		else
			try {
				let $data := $uploads($key)
				let $storename := transfer:unique-store-name($collection, $parts?stem, $parts?ext)
				let $mime := transfer:mime-for($storename)
				let $store := xmldb:store($collection, $storename, $data, $mime)
				return
					<file
						filename="{$storename}"
						filenameOrig="{$filenameOrig}"
						contentType="{$mime}"
						stored="{$store}"/>
			} catch * {
				<error>File with name '{$filenameOrig}' could not be stored.</error>
			}
};

(: form-param kann Map, Default-String oder leer sein. :)
declare function transfer:upload-map($param as item()*) as map(*) {
	if (empty($param)) then map {}
	else if (count($param) = 1 and $param instance of map(*)) then $param
	else if (
		count($param) = 1
		and $param instance of xs:string
		and string($param) = ('', 'no files', 'no files[]', 'no file', 'unknown', '()')
	) then map {}
	else
		map:merge(
			for $item in $param
			return
				if ($item instance of map(*)) then $item
				else map {}
		)
};

declare function transfer:merge-upload-maps($params as item()*) as map(*) {
	map:merge(
		for $param in $params
		return transfer:upload-map($param)
	)
};

(: Jede Datei eines Feldes, auch wenn mehrere denselben Namen tragen. :)
declare function transfer:request-upload-pairs($field as xs:string) as map(*)* {
	try {
		let $names := request:get-uploaded-file-name($field)
		let $data := request:get-uploaded-file-data($field)
		for $name at $pos in $names
		let $binary := $data[$pos]
		where exists($binary)
		return map { 'name': string($name), 'data': $binary }
	} catch * {
		()
	}
};

declare function local:upload-pairs-map($pairs as map(*)*) as map(*) {
	map:merge(
		for $pair at $pos in $pairs
		return map:entry(concat('upload#', string($pos), '#', string($pair?name)), $pair?data)
	)
};

declare function transfer:collect-uploads($form-params as item()*) as map(*) {
	let $from-array := transfer:request-upload-pairs('files[]')
	let $from-files := transfer:request-upload-pairs('files')
	let $from-file := transfer:request-upload-pairs('file')
	let $pairs :=
		if (count($from-array) ge count($from-files) and count($from-array) ge count($from-file)) then $from-array
		else if (count($from-files) ge count($from-file)) then $from-files
		else $from-file
	let $from-form := transfer:merge-upload-maps($form-params)
	return
		if (count($pairs) gt map:size($from-form)) then local:upload-pairs-map($pairs)
		else if (map:size($from-form) gt 0) then $from-form
		else local:upload-pairs-map($pairs)
};

(: Sidecar nur noch als .dm.xml, passend zu @source. :)
declare function local:dm-sidecar($collection as xs:string, $file as xs:string) as xs:string {
	let $names := (di:stem($file) || '.dm.xml', $file || '.dm.xml')
	let $found := (
		for $candidate in $names
		where doc-available($collection || '/' || $candidate)
		where string(doc($collection || '/' || $candidate)/*/@source) = $file
		return $candidate
	)[1]
	return string($found)
};

declare function local:adopt-one(
	$home-data as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$collection as xs:string,
	$name as xs:string
) as item()* {
	let $safe := transfer:safe-name($name)
	let $target := if ($safe = $name) then $name else local:unique-name($collection, $safe)
	let $moved :=
		if ($target = $name) then ()
		else
			let $side := local:dm-sidecar($collection, $name)
			return (
				xmldb:rename($collection, $name, $target),
				if ($side = '') then () else di:follow($home-data, $tenant, $year, $name, $target)
			)
	let $ensured :=
		if (di:is-document($target) and local:dm-sidecar($collection, $target) = '') then
			di:ensure($home-data, $tenant, $year, $target, '', '')
		else
			()
	return ($moved, $ensured)
};

declare function transfer:adopt-incoming($home-data as xs:string, $tenant as xs:string, $year as xs:integer) as item()* {
	let $collection := $home-data || '/' || $tenant || '/' || $year || '/transfer'
	return
		if (not(xmldb:collection-available($collection))) then ()
		else
			let $names := xmldb:get-child-resources($collection)
			for $name in $names
			where not(di:is-sidecar($name))
			return
				try { local:adopt-one($home-data, $tenant, $year, $collection, $name) }
				catch * { () }
};

declare function transfer:index ($home-data as xs:string, $tenant as xs:string, $year as xs:integer) {
	(: Seitenaufruf holt den Job zurück, wenn der Planer nach einem Neustart leer ist. :)
	let $wake := di:wake($home-data)
	let $adopted := transfer:adopt-incoming($home-data, $tenant, $year)
	let $collection-transfer := $home-data||'/'||$tenant||'/'||$year||'/transfer'
	(: count erzwingt die Bereinigung, bevor die Liste gelesen wird. :)
	let $documents :=
		if (count($adopted) ge 0) then xmldb:get-child-resources($collection-transfer)
		else ()
	let $filed := local:filed-copies($home-data, $tenant, $year)
	let $items :=
		for $document in $documents
		where not(di:is-sidecar($document))
		let $ready := if (di:is-document($document)) then di:ensure($home-data, $tenant, $year, $document, '', '') else ()
		let $hash := document:hashcode($home-data, $collection-transfer || '/' || $document)
		order by $document
		return
			<Item name="{$document}" hash="{$hash}"
				size="{xmldb:size($collection-transfer, $document)}"
				created="{xmldb:created($collection-transfer, $document)}">
				{ di:summary($home-data, $tenant, $year, $document) }
				{ di:load($home-data, $tenant, $year, $document)[self::DocmanIntelligence] }
			</Item>
	return
	<Transfer version="1.0" tenantId="{$tenant}" yearId="{$year}" intelligence-job="{$wake}">
		<Files>
		{
		for $item in $items
		let $hash := string($item/@hash)
		let $in-transfer := count($items[string(@hash) = $hash][string(@hash) != ''])
		let $hits := $filed[@hash = $hash]
		let $duplicate :=
			if (exists($hits)) then 'filed'
			else if ($in-transfer > 1) then 'transfer'
			else ''
		return
			<File name="{$item/@name}"
				size="{$item/@size}"
				created="{$item/@created}"
				hashcode="{$hash}"
				duplicate="{$duplicate}">
				{ $item/* }
				{
					if (exists($hits)) then
						<AlreadyFiled>{$hits}</AlreadyFiled>
					else ()
				}
			</File>
		}
		</Files>
	</Transfer>
};


declare function transfer:delete ($home-data as xs:string, $tenant as xs:string, $year as xs:integer, $document) {
	let $companion := di:remove($home-data, $tenant, $year, $document)
	return xmldb:remove($home-data||'/'||$tenant||'/'||$year||'/transfer', $document)
};

declare function transfer:rename($home-data as xs:string, $tenant as xs:string, $year as xs:integer, $document as xs:string, $name as xs:string) {
	let $transfer-collection := $home-data||'/'||$tenant||'/'||$year||'/transfer'
	let $pattern := '[A-Za-z0-9_\-\.]+\.(pdf|tif|tiff|png|gif|jpg|jpeg|txt|csv|xml)'
	return
		if (not(matches($name, $pattern))) then
			<error>Filename "{$name}" is not a valid file name.</error>
		else if (index-of(xmldb:get-child-resources($transfer-collection), $name) > 0) then
			<error>Filename "{$name}" already exists.</error>
		else
			let $rename := xmldb:rename($transfer-collection, $document, $name)
			let $companion := di:follow($home-data, $tenant, $year, $document, $name)
			return <result from="{$document}" to="{$name}" status="{$rename}"/>
};

declare function transfer:toTrash($home-data as xs:string, $tenant as xs:string, $year as xs:integer, $document as xs:string) {
	let $transfer-collection := $home-data||'/'||$tenant||'/'||$year||'/transfer'
	let $parent := $home-data||'/'||$tenant
	let $trash-collection := $parent||'/trash'
	let $create := if (xmldb:collection-available($trash-collection)) then () else xmldb:create-collection($parent, 'trash')
	let $companion := di:trash($home-data, $tenant, $document, $year)
	let $move := xmldb:move($transfer-collection, $trash-collection, $document)
	return <result from="{$document}" to="trash" status="{$move}"/>
};

declare function local:unique-name($collection as xs:string, $name as xs:string) as xs:string {
	if (empty(index-of(xmldb:get-child-resources($collection), $name))) then
		$name
	else
		let $stem := replace($name, '\.[^.]+$', '')
		let $ext := if (contains($name, '.')) then '.' || replace($name, '^.*\.', '') else ''
		let $free :=
			(
				for $i in 1 to 99
				let $candidate := $stem || '_' || $i || $ext
				where empty(index-of(xmldb:get-child-resources($collection), $candidate))
				return $candidate
			)[1]
		return
			if ($free) then $free
			else error(xs:QName('transfer:NameClash'), concat('Kein freier Name für: ', $name))
};

(: Datei inkl. Intelligence-Sidecar in den Transfer eines anderen Jahres verschieben. :)
declare function transfer:moveToYear(
	$home-data as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$document as xs:string,
	$to-year as xs:integer
) {
	let $name := normalize-space($document)
	let $from-col := $home-data || '/' || $tenant || '/' || $year || '/transfer'
	let $to-year-col := $home-data || '/' || $tenant || '/' || $to-year
	let $to-col := $to-year-col || '/transfer'
	return
		if ($name = '' or di:is-sidecar($name)) then
			error(xs:QName('transfer:InvalidFile'), concat('Ungültige Datei: ', $name))
		else if ($year = $to-year) then
			error(xs:QName('transfer:SameYear'), 'Zieljahr ist identisch mit dem aktuellen Jahr.')
		else if (not(xmldb:collection-available($from-col))) then
			error(xs:QName('transfer:Missing'), 'Transfer-Ordner fehlt.')
		else if (empty(index-of(xmldb:get-child-resources($from-col), $name))) then
			error(xs:QName('transfer:FileMissing'), concat('Datei fehlt: ', $name))
		else if (not(xmldb:collection-available($to-year-col))) then
			error(xs:QName('transfer:YearMissing'), concat('Zieljahr fehlt: ', $to-year))
		else
			let $ensure :=
				if (xmldb:collection-available($to-col)) then ()
				else xmldb:create-collection($to-year-col, 'transfer')
			let $target := local:unique-name($to-col, $name)
			let $sidecar := di:locate($from-col, $name)
			let $prepare :=
				if ($target = $name) then ()
				else if (exists(index-of(xmldb:get-child-resources($from-col), $target))) then
					error(xs:QName('transfer:NameClash'), concat('Temporärer Zielname belegt: ', $target))
				else
					xmldb:rename($from-col, $name, $target)
			let $moved := xmldb:move($from-col, $to-col, $target)
			let $sidecar-move :=
				if ($sidecar = '') then
					di:ensure($home-data, $tenant, $to-year, $target, '', '')
				else
					let $new-side := di:stem($target) || '.dm.xml'
					let $moved-side := xmldb:move($from-col, $to-col, $sidecar)
					let $side-rename :=
						if ($sidecar = $new-side) then ()
						else if (doc-available($to-col || '/' || $new-side)) then ()
						else xmldb:rename($to-col, $sidecar, $new-side)
					let $final-side := if (doc-available($to-col || '/' || $new-side)) then $new-side else $sidecar
					let $node := doc($to-col || '/' || $final-side)/DocmanIntelligence
					let $src := if (exists($node/@source)) then update value $node/@source with $target else ()
					return $moved-side
			return
				<result from="{$name}" to="{$target}" fromYear="{$year}" toYear="{$to-year}" status="{$moved}"/>
};

declare function transfer:trashIndex($home-data as xs:string, $tenant as xs:string) {
	let $trash-collection := $home-data||'/'||$tenant||'/trash'
	return
		<Trash version="1.0" tenantId="{$tenant}">
			<Files>
			{
				if (xmldb:collection-available($trash-collection)) then
					for $document in xmldb:get-child-resources($trash-collection)
					where not(di:is-sidecar($document))
					order by $document
					return
						<File name="{$document}"
							size="{xmldb:size($trash-collection, $document)}"
							created="{xmldb:created($trash-collection, $document)}"/>
				else ()
			}
			</Files>
		</Trash>
};

