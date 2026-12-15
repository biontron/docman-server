xquery version "3.1";

(:
	PayPal Transaction Search. Kein HBCI, kein Passport, kein TAN-Dialog.
	banking:updateViaPayPal schreibt das Ergebnis; dieses Modul holt und mappt nur.
:)

module namespace paypal = "http://bintellix.com/docman/paypal";

import module namespace http = "http://expath.org/ns/http-client";

declare function paypal:api-base($environment as xs:string) as xs:string {
	if ($environment = 'sandbox') then 'https://api-m.sandbox.paypal.com'
	else 'https://api-m.paypal.com'
};

declare function paypal:map-get($map as item()?, $key as xs:string) as item()? {
	if ($map instance of map(*) and map:contains($map, $key)) then map:get($map, $key)
	else ()
};

declare function paypal:text($value as item()?) as xs:string {
	normalize-space(string($value))
};

declare function paypal:http($method as xs:string, $href as xs:string, $headers as element()*, $body as xs:string?) as item()+ {
	try {
		http:send-request(
			<http:request method="{$method}" href="{$href}" override-media-type="text/plain">
				<http:header name="Accept-Encoding" value="identity"/>
				{$headers}
				{
					if (exists($body)) then
						<http:body media-type="application/x-www-form-urlencoded">{$body}</http:body>
					else ()
				}
			</http:request>
		)
	} catch * {
		<error code="PAYPAL_HTTP">{$err:description}</error>
	}
};

declare function paypal:status-of($response as item()*) as xs:integer {
	let $code :=
		(
			for $part in $response
			where $part instance of element() and local-name($part) = 'response'
			return string($part/@status)
		)[1]
	return if ($code castable as xs:integer) then xs:integer($code) else 0
};

declare function paypal:part-text($part as item()) as xs:string {
	if ($part instance of element() and local-name($part) = 'response') then ''
	else if ($part instance of xs:base64Binary) then
		try { util:binary-to-string($part) } catch * { '' }
	else if ($part instance of node()) then string($part)
	else
		try { string($part) } catch * { '' }
};

declare function paypal:body-text($response as item()*) as xs:string {
	string-join(
		for $part in $response
		return paypal:part-text($part),
		''
	)
};

declare function paypal:basic-auth($client-id as xs:string, $secret as xs:string) as xs:string {
	replace(util:base64-encode(concat($client-id, ':', $secret)), '\s', '')
};

declare function paypal:token-call($client-id as xs:string, $secret as xs:string, $environment as xs:string) as item()+ {
	paypal:http(
		'post',
		concat(paypal:api-base($environment), '/v1/oauth2/token'),
		(
			<http:header name="Authorization" value="{concat('Basic ', paypal:basic-auth($client-id, $secret))}"/>,
			<http:header name="Accept" value="application/json"/>,
			<http:header name="Content-Type" value="application/x-www-form-urlencoded"/>
		),
		'grant_type=client_credentials'
	)
};

declare function paypal:forget($client-id as xs:string, $secret as xs:string, $environment as xs:string, $access as xs:string) as item()* {
	if ($access = '') then ()
	else paypal:http(
		'post',
		concat(paypal:api-base($environment), '/v1/oauth2/token/terminate'),
		(
			<http:header name="Authorization" value="{concat('Basic ', paypal:basic-auth($client-id, $secret))}"/>,
			<http:header name="Accept" value="application/json"/>,
			<http:header name="Content-Type" value="application/x-www-form-urlencoded"/>
		),
		concat('token=', encode-for-uri($access))
	)
};

declare function paypal:token-from($response as item()*) as item() {
	let $status := paypal:status-of($response)
	let $text := paypal:body-text($response)
	let $json := if ($text != '') then try { parse-json($text) } catch * { () } else ()
	let $access := paypal:text(paypal:map-get($json, 'access_token'))
	let $scope := paypal:text(paypal:map-get($json, 'scope'))
	let $detail := paypal:text((paypal:map-get($json, 'error_description'), paypal:map-get($json, 'error'))[1])
	return
		if ($response instance of element(error)) then $response
		else if ($status = (200, 201) and $access != '' and contains($scope, 'reporting/search/read')) then $access
		else if ($status = (200, 201) and $access != '') then
			<error code="PAYPAL_SCOPE" access="{$access}">PayPal hat die Anmeldung akzeptiert. Das Token enthält Transaction Search nicht.</error>
		else if ($status = (200, 201)) then <error code="PAYPAL_TOKEN">PayPal-Antwort enthält kein access_token.</error>
		else <error code="PAYPAL_TOKEN">PayPal-Anmeldung fehlgeschlagen (HTTP {$status}){if ($detail != '') then concat(': ', $detail) else ()}.</error>
};

declare function paypal:token($client-id as xs:string, $secret as xs:string, $environment as xs:string) as item() {
	let $first := paypal:token-from(paypal:token-call($client-id, $secret, $environment))
	return
		if ($first instance of element(error) and string($first/@code) = 'PAYPAL_SCOPE') then
			let $_ := paypal:forget($client-id, $secret, $environment, string($first/@access))
			let $second := paypal:token-from(paypal:token-call($client-id, $secret, $environment))
			return
				if ($second instance of element(error) and string($second/@code) = 'PAYPAL_SCOPE') then
					<error code="PAYPAL_SCOPE">PayPal hat die Anmeldung akzeptiert. Das Token enthält Transaction Search nicht. In der App unter Apps &amp; Credentials den Haken setzen und speichern.</error>
				else $second
		else $first
};

declare function paypal:stamp($raw as xs:string) as xs:string {
	let $trimmed := normalize-space($raw)
	let $normalized := replace(replace($trimmed, '\+0000$', 'Z'), '\.\d+', '')
	return
		if ($normalized castable as xs:dateTime) then
			format-dateTime(adjust-dateTime-to-timezone(xs:dateTime($normalized), xs:dayTimeDuration('PT0H')), '[Y0000]-[M00]-[D00]T[H01]:[m01]:[s01]')
		else if (substring($trimmed, 1, 10) castable as xs:date) then
			concat(substring($trimmed, 1, 10), 'T00:00:00')
		else '2000-01-01T00:00:00'
};

declare function paypal:day($raw as xs:string) as xs:string {
	substring(paypal:stamp($raw), 1, 10)
};

declare function paypal:decimal($value as item()?) as xs:decimal {
	let $text := translate(paypal:text($value), ',', '.')
	return if ($text castable as xs:decimal) then xs:decimal($text) else xs:decimal(0)
};

declare function paypal:payer-name($info as item()?) as xs:string {
	let $payer := paypal:map-get($info, 'payer_info')
	let $name := paypal:map-get($payer, 'payer_name')
	let $full := paypal:text(paypal:map-get($name, 'alternate_full_name'))
	let $given := paypal:text(paypal:map-get($name, 'given_name'))
	let $surname := paypal:text(paypal:map-get($name, 'surname'))
	let $joined := normalize-space(concat($given, ' ', $surname))
	let $email := paypal:text(paypal:map-get($payer, 'email_address'))
	return ($full[.], $joined[.], $email[.], 'PayPal')[1]
};

declare function paypal:accounting($detail as item()?, $currency as xs:string) as element(Accounting)? {
	let $info := paypal:map-get($detail, 'transaction_info')
	let $status := paypal:text(paypal:map-get($info, 'transaction_status'))
	let $txid := paypal:text(paypal:map-get($info, 'transaction_id'))
	let $code := paypal:text(paypal:map-get($info, 'transaction_event_code'))
	let $amount-map := paypal:map-get($info, 'transaction_amount')
	let $fee-map := paypal:map-get($info, 'fee_amount')
	let $amount-currency := upper-case(paypal:text(paypal:map-get($amount-map, 'currency_code')))
	let $gross := paypal:decimal(paypal:map-get($amount-map, 'value'))
	let $fee := paypal:decimal(paypal:map-get($fee-map, 'value'))
	let $net := $gross + $fee
	let $when := paypal:text((
		paypal:map-get($info, 'transaction_initiation_date'),
		paypal:map-get($info, 'transaction_updated_date')
	)[1])
	let $day := paypal:day($when)
	let $subject := paypal:text(paypal:map-get($info, 'transaction_subject'))
	let $note := paypal:text(paypal:map-get($info, 'transaction_note'))
	let $invoice := paypal:text(paypal:map-get($info, 'invoice_id'))
	let $custom := paypal:text(paypal:map-get($info, 'custom_field'))
	let $email := paypal:text(paypal:map-get(paypal:map-get($detail, 'payer_info'), 'email_address'))
	let $fee-text :=
		if ($fee = 0) then ''
		else concat('Gebühr ', format-number($fee, '0.00'), ' ', $currency)
	let $purpose := normalize-space(string-join(($subject, $note, $fee-text)[. != ''], ' '))
	let $ref := ($invoice[.], $custom[.], 'NONREF')[1]
	where $status = 'S' and $txid != '' and ($amount-currency = '' or $amount-currency = upper-case($currency))
	return
		<Accounting origin="PayPal" saldoAmount="0.00" saldoTimestamp="{paypal:stamp($when)}" isStorno="false" isSepa="false" isCamt="false" id="{concat('PAY', lower-case(string(util:hash(concat($txid, '|', $code), 'md5'))))}">
			<SalesType key="{$code}">{$code}</SalesType>
			<BookingDate>{$day}</BookingDate>
			<ValueDate>{$day}</ValueDate>
			<Recipient>{paypal:payer-name($detail)}</Recipient>
			<PaymentDetail>{$purpose}</PaymentDetail>
			<CustomerRef>{$ref}</CustomerRef>
			<EndToEndRef>{$txid}</EndToEndRef>
			<Additional>{$email}</Additional>
			<Amount type="{if ($net lt 0) then 'DEBIT' else 'CREDIT'}">{format-number($net, '0.00')}</Amount>
			<CurrencyUnit>{$currency}</CurrencyUnit>
		</Accounting>
};

declare function paypal:page($token as xs:string, $environment as xs:string, $from as xs:date, $till as xs:date, $page as xs:integer) as item() {
	(: payer_info hängt an einer zusätzlichen Freigabe. fields=all lehnt PayPal sonst mit 403 ab. :)
	let $with-payer := paypal:fetch-page($token, $environment, $from, $till, $page, 'transaction_info,payer_info')
	return
		if ($with-payer instance of element(error) and string($with-payer/@code) = 'PAYPAL_FORBIDDEN') then
			paypal:fetch-page($token, $environment, $from, $till, $page, 'transaction_info')
		else $with-payer
};

declare function paypal:fetch-page($token as xs:string, $environment as xs:string, $from as xs:date, $till as xs:date, $page as xs:integer, $fields as xs:string) as item() {
	let $start := concat(format-date($from, '[Y0000]-[M00]-[D00]'), 'T00:00:00Z')
	let $end := concat(format-date($till, '[Y0000]-[M00]-[D00]'), 'T23:59:59Z')
	let $href := concat(
		paypal:api-base($environment),
		'/v1/reporting/transactions?fields=',
		encode-for-uri($fields),
		'&amp;page_size=500&amp;page=',
		string($page),
		'&amp;start_date=',
		encode-for-uri($start),
		'&amp;end_date=',
		encode-for-uri($end)
	)
	let $response := paypal:http(
		'get',
		$href,
		(
			<http:header name="Authorization" value="{concat('Bearer ', $token)}"/>,
			<http:header name="Accept" value="application/json"/>
		),
		()
	)
	let $status := paypal:status-of($response)
	let $text := paypal:body-text($response)
	let $json := if ($text != '') then try { parse-json($text) } catch * { () } else ()
	let $detail := paypal:text((
		paypal:map-get($json, 'message'),
		paypal:map-get($json, 'error_description'),
		paypal:map-get($json, 'name'),
		paypal:map-get($json, 'error')
	)[1])
	return
		if ($response instance of element(error)) then $response
		else if ($status = 200) then
			if (exists($json)) then $json else <error code="PAYPAL_PARSE">PayPal-Antwort ist kein JSON.</error>
		else if ($status = 403) then
			<error code="{if ($fields = 'transaction_info') then 'PAYPAL_HTTP' else 'PAYPAL_FORBIDDEN'}">PayPal hat die Anmeldung akzeptiert, den Umsatzabruf aber abgelehnt (HTTP 403){if ($detail != '') then concat(': ', $detail) else ()}.</error>
		else <error code="PAYPAL_HTTP">PayPal-Umsatzabruf fehlgeschlagen (HTTP {$status}){if ($detail != '') then concat(': ', $detail) else ()}.</error>
};

declare function paypal:pages($token as xs:string, $environment as xs:string, $from as xs:date, $till as xs:date, $page as xs:integer, $currency as xs:string) as element()* {
	if ($page gt 40) then ()
	else
		let $json := paypal:page($token, $environment, $from, $till, $page)
		return
			if ($json instance of element(error)) then $json
			else
				let $details := paypal:map-get($json, 'transaction_details')
				let $rows :=
					if ($details instance of array(*)) then
						for $detail in $details?*
						return paypal:accounting($detail, $currency)
					else ()
				let $total := paypal:text(paypal:map-get($json, 'total_pages'))
				let $pages := if ($total castable as xs:integer) then xs:integer($total) else 1
				return (
					$rows,
					if ($page lt $pages) then paypal:pages($token, $environment, $from, $till, $page + 1, $currency) else ()
				)
};

declare function paypal:windows($from as xs:date, $till as xs:date) as element(window)* {
	if ($from gt $till) then ()
	else
		let $end := min(($till, $from + xs:dayTimeDuration('P30D')))
		return (
			<window from="{$from}" till="{$end}"/>,
			if ($end lt $till) then paypal:windows($end + xs:dayTimeDuration('P1D'), $till) else ()
		)
};

(: Liefert Accountings oder ein error-Element. Secret und Token bleiben im Aufruf. :)
declare function paypal:statement(
	$client-id as xs:string,
	$secret as xs:string,
	$environment as xs:string,
	$from as xs:date,
	$till as xs:date,
	$currency as xs:string
) as element() {
	let $env := if ($environment = 'sandbox') then 'sandbox' else 'live'
	let $unit := if (normalize-space($currency) = '') then 'EUR' else upper-case(normalize-space($currency))
	let $token := paypal:token($client-id, $secret, $env)
	return
		if ($token instance of element(error)) then $token
		else
			let $fetched :=
				for $window in paypal:windows($from, $till)
				return paypal:pages($token, $env, xs:date($window/@from), xs:date($window/@till), 1, $unit)
			let $error := ($fetched[self::error])[1]
			return
				if (exists($error)) then $error
				else
					<Accountings saldoInitAmount="0.00">
						{
							for $row in $fetched[self::Accounting]
							group by $id := string($row/@id)
							return $row[1]
						}
					</Accountings>
};

(: Aktivitäts-CSV aus paypal.com. Herkunft bleibt PayPal. :)
declare function paypal:csv-body($body as item()*) as xs:string {
	let $raw :=
		if (empty($body)) then ''
		else if ($body[1] instance of xs:base64Binary) then
			try { util:binary-to-string($body[1]) } catch * { '' }
		else if ($body[1] instance of node()) then string($body[1])
		else string($body[1])
	let $text := if (starts-with($raw, codepoints-to-string(65279))) then substring($raw, 2) else $raw
	return $text
};

declare function paypal:csv-unquote($field as xs:string) as xs:string {
	let $value := if (starts-with($field, '"') and ends-with($field, '"') and string-length($field) ge 2) then substring($field, 2, string-length($field) - 2) else $field
	return replace($value, '""', '"')
};

declare function paypal:csv-mask($text as xs:string) as xs:string {
	string-join(
		for $part in analyze-string($text, '"(?:[^"]|"")*"', 's')/*
		return
			if (local-name($part) = 'match') then replace(replace(string($part), '&#10;', '&#x1E;'), '&#13;', '')
			else replace(string($part), '&#13;', '')
		,
		''
	)
};

declare function paypal:csv-fields($record as xs:string, $delim as xs:string) as xs:string* {
	let $parts := analyze-string($record, '"(?:[^"]|"")*"')/*
	let $quoted := $parts[local-name(.) = 'match']
	let $rebuilt := string-join(
		for $part in $parts
		return
			if (local-name($part) = 'match') then
				concat('&#x1F;', string(count($part/preceding-sibling::*[local-name(.) = 'match']) + 1), '&#x1F;')
			else string($part),
		''
	)
	for $field in tokenize($rebuilt, $delim)
	let $marker := replace($field, '&#x1E;', '')
	return
		if (matches($marker, '^&#x1F;\d+&#x1F;$')) then
			paypal:csv-unquote(replace(string($quoted[xs:integer(replace($marker, '&#x1F;', ''))]), '&#x1E;', '&#10;'))
		else replace($field, '&#x1E;', '&#10;')
};

declare function paypal:csv-key($header as xs:string) as xs:string {
	let $name := lower-case(replace(normalize-space($header), '[^0-9A-Za-zÄÖÜäöüß]+', ''))
	return
		if ($name = ('date', 'datum')) then 'date'
		else if ($name = ('time', 'uhrzeit')) then 'time'
		else if ($name = 'name') then 'name'
		else if ($name = ('type', 'typ', 'beschreibung', 'description')) then 'type'
		else if ($name = 'status') then 'status'
		else if ($name = ('currency', 'währung', 'waehrung')) then 'currency'
		else if ($name = ('gross', 'brutto')) then 'gross'
		else if ($name = ('fee', 'gebühr', 'gebuehr', 'entgelt')) then 'fee'
		else if ($name = ('net', 'netto')) then 'net'
		else if ($name = ('transactionid', 'transaktionscode', 'transaktionsid')) then 'txid'
		else if ($name = ('transactioneventcode', 'transaktionsereigniscode')) then 'tcode'
		else if ($name = ('fromemailaddress', 'absenderemailadresse')) then 'from'
		else if ($name = ('toemailaddress', 'empfängeremailadresse', 'empfaengeremailadresse')) then 'to'
		else if ($name = ('invoicenumber', 'rechnungsnummer', 'itemtitle', 'artikelbezeichnung')) then 'invoice'
		else if ($name = ('note', 'hinweis', 'subject', 'betreff')) then 'note'
		else ''
};

declare function paypal:csv-index($headers as xs:string*) as map(*) {
	fold-left(
		for $header at $i in $headers
		let $key := paypal:csv-key($header)
		where $key != ''
		return <h key="{$key}" i="{$i}"/>,
		map {},
		function ($index as map(*), $header as element(h)) as map(*) {
			if (map:contains($index, string($header/@key))) then $index
			else map:put($index, string($header/@key), xs:integer($header/@i))
		}
	)
};

declare function paypal:csv-cell($fields as xs:string*, $index as map(*), $key as xs:string) as xs:string {
	let $at := if (map:contains($index, $key)) then xs:integer(map:get($index, $key)) else 0
	return if ($at ge 1 and $at le count($fields)) then normalize-space($fields[$at]) else ''
};

declare function paypal:csv-ymd($year as xs:integer, $month as xs:integer, $day as xs:integer) as xs:date? {
	let $iso := concat(format-number($year, '0000'), '-', format-number($month, '00'), '-', format-number($day, '00'))
	return if ($iso castable as xs:date) then xs:date($iso) else ()
};

declare function paypal:csv-date($raw as xs:string, $german as xs:boolean) as xs:date? {
	let $value := tokenize(normalize-space($raw), '[ T]')[1]
	return
		if ($value castable as xs:date) then xs:date($value)
		else if (matches($value, '^\d{4}[./-]\d{1,2}[./-]\d{1,2}$')) then
			let $parts := tokenize($value, '[./-]')
			return paypal:csv-ymd(xs:integer($parts[1]), xs:integer($parts[2]), xs:integer($parts[3]))
		else if (matches($value, '^\d{1,2}[./]\d{1,2}[./]\d{4}$')) then
			let $parts := tokenize($value, '[./]')
			return paypal:csv-ymd(xs:integer($parts[3]), xs:integer($parts[2]), xs:integer($parts[1]))
		else if (matches($value, '^\d{1,2}/\d{1,2}/\d{4}$')) then
			let $parts := tokenize($value, '/')
			let $first := xs:integer($parts[1])
			let $second := xs:integer($parts[2])
			let $day-first := $first gt 12 or ($german and $second le 12)
			return
				if ($day-first) then paypal:csv-ymd(xs:integer($parts[3]), $second, $first)
				else paypal:csv-ymd(xs:integer($parts[3]), $first, $second)
		else ()
};

declare function paypal:csv-time($raw as xs:string) as xs:string {
	let $value := normalize-space($raw)
	return
		if (matches($value, '^\d{2}:\d{2}:\d{2}$')) then $value
		else if (matches($value, '^\d{2}:\d{2}$')) then concat($value, ':00')
		else '00:00:00'
};

declare function paypal:csv-decimal($raw as xs:string) as xs:decimal {
	let $trimmed := normalize-space($raw)
	let $negative := starts-with($trimmed, '-') or starts-with($trimmed, '(')
	let $digits := replace($trimmed, '[^0-9,.\-]', '')
	let $normalized :=
		if (contains($digits, ',') and contains($digits, '.')) then
			if (string-length(substring-after($digits, '.')) le 2 and not(contains(substring-after($digits, '.'), ','))) then
				translate($digits, ',', '')
			else translate(translate($digits, '.', ''), ',', '.')
		else if (contains($digits, ',')) then translate($digits, ',', '.')
		else $digits
	let $number := if ($normalized castable as xs:decimal) then xs:decimal($normalized) else xs:decimal(0)
	return if ($negative and $number gt 0) then -$number else $number
};

declare function paypal:csv-open($status as xs:string) as xs:boolean {
	let $name := lower-case(replace($status, '[^0-9A-Za-zÄÖÜäöüß]+', ''))
	return $name = ('pending', 'ausstehend', 'denied', 'abgelehnt', 'verweigert', 'cancelled', 'canceled', 'abgebrochen', 'uncleared', 'held', 'einbehalten', 'processing', 'unclaimed')
};

declare function paypal:csv-money($raw as xs:string) as xs:string {
	let $value := upper-case(normalize-space($raw))
	return
		if ($value = ('EURO', '€')) then 'EUR'
		else if ($value = ('US$', 'US-DOLLAR')) then 'USD'
		else $value
};

declare function paypal:csv-row($fields as xs:string*, $index as map(*), $currency as xs:string, $german as xs:boolean) as element()? {
	let $txid := paypal:csv-cell($fields, $index, 'txid')
	let $type := paypal:csv-cell($fields, $index, 'type')
	let $tcode := paypal:csv-cell($fields, $index, 'tcode')
	let $status := paypal:csv-cell($fields, $index, 'status')
	let $day := paypal:csv-date(paypal:csv-cell($fields, $index, 'date'), $german)
	let $money := paypal:csv-money(paypal:csv-cell($fields, $index, 'currency'))
	let $gross := paypal:csv-decimal(paypal:csv-cell($fields, $index, 'gross'))
	let $fee := paypal:csv-decimal(paypal:csv-cell($fields, $index, 'fee'))
	let $net-raw := paypal:csv-cell($fields, $index, 'net')
	let $net := if ($net-raw = '') then $gross + $fee else paypal:csv-decimal($net-raw)
	let $unit := if (normalize-space($currency) = '') then 'EUR' else upper-case(normalize-space($currency))
	let $when := if (exists($day)) then concat(format-date($day, '[Y0000]-[M00]-[D00]'), 'T', paypal:csv-time(paypal:csv-cell($fields, $index, 'time'))) else ''
	let $name := paypal:csv-cell($fields, $index, 'name')
	let $email := (paypal:csv-cell($fields, $index, 'from')[.], paypal:csv-cell($fields, $index, 'to')[.])[1]
	let $invoice := paypal:csv-cell($fields, $index, 'invoice')
	let $note := paypal:csv-cell($fields, $index, 'note')
	let $fee-text := if ($fee = 0) then '' else concat('Gebühr ', format-number($fee, '0.00'), ' ', $unit)
	let $purpose := normalize-space(string-join(($type, $note, $fee-text)[. != ''], ' '))
	let $code := if ($tcode != '') then $tcode else $type
	return
		if ($txid = '') then <skip reason="id"/>
		else if (empty($day)) then <skip reason="date"/>
		else if ($status != '' and paypal:csv-open($status)) then <skip reason="status"/>
		else if ($money != '' and $money != $unit) then <skip reason="currency"/>
		else
		<Accounting origin="PayPal" saldoAmount="0.00" saldoTimestamp="{paypal:stamp($when)}" isStorno="false" isSepa="false" isCamt="false" id="{concat('PAY', lower-case(string(util:hash(concat($txid, '|', $type, '|', format-date($day, '[Y0000]-[M00]-[D00]')), 'md5'))))}">
			<SalesType key="{$code}">{$code}</SalesType>
			<BookingDate>{format-date($day, '[Y0000]-[M00]-[D00]')}</BookingDate>
			<ValueDate>{format-date($day, '[Y0000]-[M00]-[D00]')}</ValueDate>
			<Recipient>{if ($name != '') then $name else 'PayPal'}</Recipient>
			<PaymentDetail>{$purpose}</PaymentDetail>
			<CustomerRef>{if ($invoice != '') then $invoice else 'NONREF'}</CustomerRef>
			<EndToEndRef>{$txid}</EndToEndRef>
			<Additional>{$email}</Additional>
			<Amount type="{if ($net lt 0) then 'DEBIT' else 'CREDIT'}">{format-number($net, '0.00')}</Amount>
			<CurrencyUnit>{$unit}</CurrencyUnit>
		</Accounting>
};

declare function paypal:csv-hit($lines as xs:string*) as element(hit)? {
	(
		for $line at $n in subsequence($lines, 1, 40)
		for $delim in (';', ',', codepoints-to-string(9))
		let $headers := paypal:csv-fields($line, $delim)
		let $index := paypal:csv-index($headers)
		where map:contains($index, 'date') and map:contains($index, 'txid')
		return
			<hit n="{$n}" delim="{$delim}" german="{if (matches(lower-case($line), 'datum|währung|brutto|gebühr|transaktionscode')) then 'true' else 'false'}"/>
	)[1]
};

declare function paypal:import-csv($csv as xs:string, $currency as xs:string) as element() {
	let $masked := paypal:csv-mask($csv)
	let $lines := tokenize($masked, '&#10;')[normalize-space(.) != '' and not(matches(normalize-space(.), '^sep=.$', 'i'))]
	let $hit := paypal:csv-hit($lines)
	let $delim := string($hit/@delim)
	let $german := string($hit/@german) = 'true'
	let $index := if (exists($hit)) then paypal:csv-index(paypal:csv-fields(string($lines[xs:integer($hit/@n)]), $delim)) else map {}
	let $rows :=
		if (empty($hit)) then ()
		else
			for $line in subsequence($lines, xs:integer($hit/@n) + 1)
			return paypal:csv-row(paypal:csv-fields($line, $delim), $index, $currency, $german)
	let $booked := $rows[self::Accounting]
	let $empty-text :=
		if (count($rows[self::skip][@reason = 'date']) gt 0) then 'Das Datum in der Datei konnte nicht gelesen werden.'
		else if (count($rows[self::skip][@reason = 'currency']) gt 0) then 'Die Währung in der Datei passt nicht zur Kontowährung.'
		else if (count($rows[self::skip][@reason = 'status']) gt 0) then 'Keine abgeschlossene Buchung. Ausstehend und abgelehnt werden nicht übernommen.'
		else 'Die Datei enthält keine Umsatzzeilen.'
	return
		if (empty($hit)) then
			<error code="FORMAT">Die Datei ist kein PayPal-Aktivitäts-CSV. Erwartet werden Datum und Transaktionscode.</error>
		else if (empty($booked)) then
			<error code="EMPTY">{$empty-text}</error>
		else
			<Accountings saldoInitAmount="0.00">
				{
					for $row in $booked
					group by $id := string($row/@id)
					return $row[1]
				}
			</Accountings>
};
