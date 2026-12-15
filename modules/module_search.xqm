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

module namespace search = "http://bintellix.com/docman/search";

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";
import module namespace email = "http://bintellix.com/docman/email" at "/db/apps/docman/modules/module_email.xqm";

declare namespace ft = "http://exist-db.org/xquery/lucene";

declare variable $search:default-limit as xs:integer := 200;

(: --- Hilfen ----------------------------------------------------------- :)

declare function search:limit($value as xs:string?) as xs:integer {
	let $text := normalize-space(string($value))
	return
		if ($text castable as xs:integer and xs:integer($text) gt 0) then
			min((xs:integer($text), 1000))
		else
			$search:default-limit
};

declare function search:norm($text as xs:string?) as xs:string {
	di:norm-text(string($text))
};

declare function search:needle($q as xs:string?) as xs:string {
	search:norm($q)
};

declare function search:matches($hay as xs:string?, $needle as xs:string) as xs:boolean {
	$needle != '' and contains(search:norm($hay), $needle)
};

declare function search:snippet($hay as xs:string?, $needle as xs:string) as xs:string {
	let $raw := normalize-space(replace(string($hay), '\s+', ' '))
	let $norm := search:norm($raw)
	let $pos := if ($needle = '' or $norm = '') then 0 else string-length(substring-before($norm, $needle)) + 1
	return
		if ($raw = '') then
			''
		else if ($pos le 1) then
			substring($raw, 1, 180)
		else
			let $start := max((1, $pos - 40))
			let $chunk := substring($raw, $start, 180)
			return (if ($start gt 1) then '…' else '') || $chunk
};

declare function search:scopes($scope as xs:string?) as xs:string* {
	let $raw := lower-case(normalize-space(string($scope)))
	let $parts :=
		if ($raw = '' or $raw = 'all') then
			('binders', 'transfer', 'banking', 'mail')
		else
			tokenize(replace($raw, '\s+', ''), ',')
	return distinct-values($parts[. = ('binders', 'transfer', 'banking', 'mail')])
};

declare function search:intel-haystack($intel as element(DocmanIntelligence)?) as xs:string {
	if (empty($intel)) then
		''
	else
		string-join((
			string($intel/Text),
			string($intel/Notes),
			string($intel/Meta/@from),
			string($intel/Meta/@subject),
			for $field in $intel/Fields/Field
			return (string($field/@id), string($field/@value), string($field))
		), ' ')
};

declare function search:process-haystack($process as element(Process)) as xs:string {
	string-join((
		string($process/@name),
		string($process/@id),
		string($process/@binder),
		string($process/Notes),
		for $task in $process/Tasks/*
		return (
			string($task/Owner),
			string($task/Other),
			string($task/RefID),
			string($task/TransactionID),
			string($task/Description),
			string($task/Notes)
		),
		for $file in $process/Tasks/*/Files/File
		return (
			string($file/@fileName),
			string($file/@fileExtension),
			string($file/@src),
			search:intel-haystack(($file/DocmanIntelligence)[1])
		)
	), ' ')
};

declare function search:accounting-haystack($acc as element(Accounting)) as xs:string {
	string-join((
		string($acc/@id),
		string($acc/Recipient),
		string($acc/DivergentRecepient),
		string($acc/Usage),
		string($acc/IBAN),
		string($acc/BIC),
		string($acc/CustomerRef),
		string($acc/MandantRef),
		string($acc/EndToEndRef),
		string($acc/CreditorID),
		string($acc/Amount),
		string($acc/CurrencyUnit),
		for $detail in $acc/PaymentDetail | $acc/PaymentDetails/PaymentDetail
		return string($detail)
	), ' ')
};

(: Nur Header — Body wird für Suche nie geladen. :)
declare function search:mail-haystack($message as element()) as xs:string {
	string-join((
		string($message/*:subject[1]),
		string($message/*:from[1]),
		for $r in $message/*:recipients/*:recipient | $message/*:to | $message/*:cc
		return string($r),
		string($message/@number)
	), ' ')
};

(: --- Binder / Process ------------------------------------------------- :)

declare function local:binder-names($home as xs:string, $tenant as xs:string, $year as xs:integer, $binder as xs:string?) as xs:string* {
	let $year-col := $home || '/' || $tenant || '/' || $year
	let $wanted := normalize-space(string($binder))
	return
		if ($wanted != '') then
			$wanted
		else
			for $name in xmldb:get-child-collections($year-col)
			where not($name = ('transfer', 'trash'))
			return $name
};

declare function search:binders(
	$home as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string?,
	$binder as xs:string?,
	$limit as xs:integer
) as element(Hit)* {
	let $needle := search:needle($q)
	where $needle != ''
	let $hits :=
		for $name in local:binder-names($home, $tenant, $year, $binder)
		let $col := $home || '/' || $tenant || '/' || $year || '/' || $name
		where xmldb:collection-available($col)
		for $resource in xmldb:get-child-resources($col)
		where ends-with($resource, '.dm.xml')
		let $process := doc($col || '/' || $resource)/Process
		where exists($process)
		let $hay := search:process-haystack($process)
		where search:matches($hay, $needle)
		return
			<Hit kind="process"
				binder="{string(($process/@binder, $name)[1])}"
				id="{string($process/@id)}"
				name="{string($process/@name)}"
				date="{string($process/@date)}"
				snippet="{search:snippet($hay, $needle)}"/>
	return subsequence($hits, 1, $limit)
};

(: --- Transfer --------------------------------------------------------- :)

declare function search:transfer(
	$home as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string?,
	$limit as xs:integer
) as element(Hit)* {
	let $needle := search:needle($q)
	where $needle != ''
	let $col := di:collection($home, $tenant, $year)
	where xmldb:collection-available($col)
	let $hits :=
		for $document in xmldb:get-child-resources($col)
		where not(di:is-sidecar($document))
		let $intel :=
			if (di:is-document($document)) then
				let $loaded := di:load($home, $tenant, $year, $document)
				return $loaded[self::DocmanIntelligence]
			else
				()
		let $hay := string-join(($document, search:intel-haystack($intel)), ' ')
		where search:matches($hay, $needle)
		return
			<Hit kind="transfer"
				name="{$document}"
				status="{string($intel/@status)}"
				snippet="{search:snippet($hay, $needle)}"/>
	return subsequence($hits, 1, $limit)
};

(: --- Banking ---------------------------------------------------------- :)

declare function local:banking-ft-hits(
	$col as xs:string,
	$q as xs:string,
	$kto as xs:string?
) as element(Accounting)* {
	try {
		let $found := collection($col)//Accounting[ft:query(., $q)]
		return
			if (normalize-space(string($kto)) = '') then
				$found
			else
				$found[ancestor::BankAccount/@kto = $kto]
	} catch * {
		()
	}
};

declare function search:banking(
	$home as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string?,
	$kto as xs:string?,
	$limit as xs:integer
) as element(Hit)* {
	let $needle := search:needle($q)
	where $needle != ''
	let $year-col := $home || '/' || $tenant || '/' || $year
	let $account-id := normalize-space(string($kto))
	let $ft := local:banking-ft-hits($year-col, normalize-space(string($q)), $account-id)
	let $candidates :=
		if (exists($ft)) then
			$ft
		else
			let $accounts :=
				if ($account-id != '') then
					collection($year-col)/BankAccount[@kto = $account-id]
				else
					collection($year-col)/BankAccount
			return $accounts/Accountings/Accounting
	let $hits :=
		for $acc in $candidates
		let $bank := $acc/ancestor::BankAccount[1]
		let $hay := search:accounting-haystack($acc)
		where search:matches($hay, $needle)
		order by string($acc/ValueDate) descending, string($acc/@id)
		return
			<Hit kind="banking"
				kto="{string($bank/@kto)}"
				id="{string($acc/@id)}"
				date="{string($acc/ValueDate)}"
				amount="{string($acc/Amount)}"
				snippet="{search:snippet($hay, $needle)}"/>
	return subsequence($hits, 1, $limit)
};

(: --- Mail ------------------------------------------------------------- :)

declare function search:mail(
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string?,
	$folder as xs:string?,
	$limit as xs:integer
) as element(Hit)* {
	let $needle := search:needle($q)
	let $query := normalize-space(string($q))
	where $needle != '' and $query != ''
	let $box := if (normalize-space(string($folder)) = '') then 'INBOX' else normalize-space(string($folder))
	(: IMAP TEXT sucht Content auf dem Mailhost; Docman liefert nur Header-Metadaten. :)
	let $messages :=
		try { email:search-messages($tenant, $box, $year, $query, $limit) }
		catch * { () }
	let $hits :=
		for $message in $messages
		let $hay := search:mail-haystack($message)
		let $snippet :=
			let $from-header := search:snippet($hay, $needle)
			return
				if (normalize-space($from-header) != '' and contains(search:norm($hay), $needle)) then
					$from-header
				else
					string(($message/*:subject[1], 'Treffer im Nachrichteninhalt')[1])
		return
			<Hit kind="mail"
				id="{string($message/@number)}"
				folder="{string(($message/@folder, $box)[1])}"
				date="{string(($message/*:sent[1], $message/*:received[1])[1])}"
				subject="{string($message/*:subject[1])}"
				from="{string($message/*:from[1])}"
				snippet="{$snippet}"/>
	return subsequence($hits, 1, $limit)
};

(: --- Aggregation ------------------------------------------------------ :)

declare function search:year(
	$home as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string?,
	$scope as xs:string?,
	$limit as xs:integer
) as element(Search) {
	search:year($home, $tenant, $year, $q, $scope, $limit, (), (), ())
};

declare function search:year(
	$home as xs:string,
	$tenant as xs:string,
	$year as xs:integer,
	$q as xs:string?,
	$scope as xs:string?,
	$limit as xs:integer,
	$binder as xs:string?,
	$kto as xs:string?,
	$folder as xs:string?
) as element(Search) {
	let $needle := search:needle($q)
	let $scopes :=
		let $asked := search:scopes($scope)
		return if (exists($asked)) then $asked else ('binders', 'transfer', 'banking', 'mail')
	let $per :=
		if (count($scopes) le 1) then $limit
		else max((20, $limit idiv count($scopes)))
	let $hits :=
		if ($needle = '') then
			()
		else
			subsequence((
				if ($scopes = 'binders') then search:binders($home, $tenant, $year, $q, $binder, $per) else (),
				if ($scopes = 'transfer') then search:transfer($home, $tenant, $year, $q, $per) else (),
				if ($scopes = 'banking') then search:banking($home, $tenant, $year, $q, $kto, $per) else (),
				if ($scopes = 'mail') then search:mail($tenant, $year, $q, $folder, $per) else ()
			), 1, $limit)
	return
		<Search version="1.0"
			tenant="{$tenant}"
			year="{$year}"
			q="{normalize-space(string($q))}"
			scope="{string-join($scopes, ',')}"
			limit="{$limit}"
			count="{count($hits)}">
			{
				if ($needle = '') then
					<Hint>Parameter q fehlt oder ist leer.</Hint>
				else
					$hits
			}
		</Search>
};
