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

(: /rest/db/apps/docman/modules/restxq-message.xqy :)
(: Registrierung über /rest/db/apps/docman/initialize.xqy :)
xquery version "3.1";

module namespace dmmessage="http://exist-db.org/apps/restxq/docman-message";

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace tenant="http://bintellix.com/docman/tenant" at "/db/apps/docman/modules/module_tenant.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";
declare namespace rerr= "http://exquery.org/ns/restxq/error";

(: eXist liefert text/plain-PUT als xs:base64Binary. string() davon ist die Base64-Form, nicht der Klartext. :)
declare function local:hbci-body-text($body) as xs:string {
	if (empty($body)) then
		''
	else if ($body instance of xs:base64Binary) then
		local:maybe-decode-hbci-text(
			try { util:binary-to-string($body, 'UTF-8') }
			catch * { string($body) }
		)
	else if ($body instance of document-node() or $body instance of element()) then
		local:maybe-decode-hbci-text(serialize($body))
	else
		local:maybe-decode-hbci-text(string($body))
};

declare function local:maybe-decode-hbci-text($text as xs:string?) as xs:string {
	let $raw := string($text)
	let $compact := replace(normalize-space($raw), '\s', '')
	let $encoded :=
		not(contains($raw, '<'))
		and not(matches($raw, '\s'))
		and string-length($compact) ge 8
		and (string-length($compact) mod 4 = 0)
		and matches($compact, '^[A-Za-z0-9+/]+={0,2}$')
	return
		if (not($encoded)) then
			$raw
		else
			let $decoded :=
				try { util:base64-decode($compact) }
				catch * { '' }
			let $controls :=
				some $cp in string-to-codepoints($decoded)
				satisfies ($cp lt 9 or $cp = (11, 12) or ($cp ge 14 and $cp le 31))
			let $readable :=
				$decoded != ''
				and not($controls)
				and (
					contains($decoded, '<')
					or contains($decoded, ' ')
					or matches($decoded, '^[A-Z][A-Z0-9_]{2,}')
				)
			return
				if ($readable) then $decoded else $raw
};

declare function local:hbci-timestamp($message as element(Message)) as xs:dateTime? {
	let $raw := normalize-space(string($message/@timestamp))
	return
		if ($raw castable as xs:dateTime) then xs:dateTime($raw)
		else ()
};

(: Grosse photoTAN-SVGs und Steuerzeichen lassen die JSON-Serialisierung mit HTTP 500 abbrechen. :)
declare function local:hbci-json-text($text as xs:string) as xs:string {
	(: Das äussere svg endet erst bei ]]></svg>. Ein frühes </svg> steht in der CDATA-Grafik. :)
	let $without-svg :=
		if (contains($text, '<svg')) then
			replace(
				replace($text, '<svg[^>]*>\s*<!\[CDATA\[[\s\S]*?\]\]>\s*</svg>', ''),
				'<svg[^>]*>[\s\S]*?</svg>',
				''
			)
		else $text
	(: fn:replace kennt kein \x. Steuerzeichen ausser Tab, LF und CR entfernen. :)
	let $clean := codepoints-to-string(
		for $cp in string-to-codepoints($without-svg)
		where $cp = (9, 10, 13) or $cp ge 32
		return $cp
	)
	return
		if (string-length($clean) le 400000) then $clean
		else substring($clean, 1, 400000)
};

declare function local:hbci-message-type($text as xs:string) as xs:string {
	if (contains($text, 'type="flicker"') or contains($text, "type='flicker'")) then 'flicker'
	else if (contains($text, 'type="qr"') or contains($text, "type='qr'")) then 'qr'
	else if (contains($text, 'type="photo"') or contains($text, "type='photo'")) then 'photo'
	else if (contains($text, 'type="decoupled"') or contains($text, "type='decoupled'")) then 'decoupled'
	else if (contains($text, '<Challenge')) then 'challenge'
	else 'text'
};


(: 
RECEIVE Messages (at the HBCI/FinTS Module) from Docman
	GET http://localhost:8080/exist/restxq/docman/tenants/test/messages/1234567/receive
	GET /api/tenants/test/messages/12345678/receive
Check if there is an Message element, if so delete it and send the value, if not wait 1 second.
:)
declare
    %rest:GET
    %rest:path("/docman/text/tenants/{$tenant}/messages/{$message-id}/receive")
    %output:media-type("text/xml")
    %rest:query-param("user", "{$user}", "Guest")
	%output:method("text")
	%output:media-type("text/plain") 
function dmmessage:getMessage($user as xs:string*, $tenant as xs:string, $message-id as xs:string) {

	let $filename := concat('hbci_',$message-id,'_send.dm.xml')
	let $data := doc(concat($main:home-data,'/',$filename))

	(: Bis 90s auf TAN oder die Bestätigung der Bank-App warten. :)
	let $timeout := for $i in (1 to 90)
		let $data := doc(concat($main:home-data,'/',$filename))
		return
			if (exists($data/Message) and normalize-space(string($data/Message)) != '') then
				()
			else
				util:wait(1000)
	let $data := normalize-space("" || doc(concat($main:home-data,'/',$filename))/Message/string())
	return 
		if ($data != '') then
			let $reset := xmldb:store($main:home-data, $filename, <null_resource/>)
			return
				$data
		else
			""
};


(: 
Send Message to Docman (like a PIN for the HBCI/FinTS module)
POST http://localhost:8080/exist/restxq/docman/text/tenants/test/messages/1234567/receive
POST /api/text/tenants/bix/messages/12345678/receive
:)declare
    %rest:POST
    %rest:path("/docman/text/tenants/{$tenant}/messages/{$message-id}/receive")
    %rest:query-param("input", "{$input}", "")
	%rest:query-param("user", "{$user}", "Guest")
	%output:method("json")
	%output:media-type("application/json") 
function dmmessage:sendMessageToDocman($user as xs:string*, $tenant as xs:string, $message-id as xs:string, $input) {
	let $filename := concat('hbci_',$message-id,'_send.dm.xml')
	let $data := <Message>{$input}</Message>
	let $write := xmldb:store($main:home-data, $filename, $data)
	return
		"Send message '"|| string($input) ||"' to HBCI/FinTS module."
};


(: 
Send Messages (from the HBCI/FinTS Module) to Docman
	PUT	http://localhost:8080/exist/restxq/docman/tenants/test/messages/1234567/send
	PUT	/api/tenants/test/messages/1234567/send
:)
declare
    %rest:PUT("{$body}")
    %rest:path("/docman/text/tenants/{$tenant}/messages/{$message-id}/send")
    %rest:consumes("text/plain")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:consumes("application/octet-stream")
	%rest:form-param("input","{$body}", "")
    %rest:query-param("user", "{$user}", "Guest")
	%output:method("text")
	%output:media-type("text/plain") 
function dmmessage:putMessage($user as xs:string*, $tenant as xs:string, $message-id as xs:string, $body) {

	let $doc := doc(concat($main:home-data,'/','hbci_',$message-id,'_receive.dm.xml'))
	let $text := local:hbci-body-text($body)
	return
		if (normalize-space($text) = '') then
			"Empty message ignored"
		else
			let $type := local:hbci-message-type($text)
			(: Immer als Textknoten speichern, damit Challenge-XML in string($message) erhalten bleibt. :)
			let $node := element Message {
				attribute timestamp { current-dateTime() },
				attribute type { $type },
				text { $text }
			}
			let $add := update insert $node into $doc/Messages
			(: Eine TAN aus einem früheren Dialog darf die neue Challenge nicht beantworten. :)
			let $send-name := concat('hbci_', $message-id, '_send.dm.xml')
			let $clear := xmldb:store($main:home-data, $send-name, <null_resource/>)
			return
				if (string($clear) = '') then "Message accepted" else "Message accepted"
};


(: 
Read Messages at the docman (send by the HBCI/FinTS Module)
GET http://localhost:8080/exist/restxq/docman/tenants/test/messages/1234567/get-messages-from-hbci.json
GET /api/json/tenants/test/messages/12345678/get-messages-from-hbci.json
:)
declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/messages/{$message-id}/get-messages-from-hbci.json")
    %output:media-type("text/json")
    %rest:query-param("user", "{$user}", "Guest")
	%output:method("json")
	%output:media-type("application/json") 
function dmmessage:getMessageFromHbciJson($user as xs:string*, $tenant as xs:string, $message-id as xs:string) {
	(: Leere Sequenz serialisiert eXist bei method=json als HTTP 500. Immer ein Array liefern. :)
	try {
		let $data := doc(concat($main:home-data,'/hbci_',$message-id,'_receive.dm.xml'))
		(: current-dateTime() ist xs:dateTimeStamp; der Vergleich mit xs:dateTime wirft XPTY0004. :)
		let $since := xs:dateTime(string(current-dateTime() - xs:dayTimeDuration("P1D")))
		let $recent :=
			for $message in $data/Messages/Message
			let $ts := local:hbci-timestamp($message)
			where exists($ts) and $ts > $since
			return $message
		return
			array {
				for $message at $id in $recent
				let $text := local:hbci-json-text(local:maybe-decode-hbci-text(string($message)))
				return map {
					"nr": $id,
					"timestamp": substring(string($message/@timestamp), 1, 19),
					"type": local:hbci-message-type($text),
					"text": $text
				}
			}
	} catch * {
		array {
			map {
				"nr": 0,
				"timestamp": "",
				"type": "text",
				"text": concat("HBCI-Meldungen nicht lesbar: ", string($err:code), " ", string($err:description))
			}
		}
	}
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/messages/{$message-id}/get-messages-from-hbci")
    %output:method("xml")
    %output:media-type("text/xml")
    %rest:query-param("user", "{$user}", "Guest")
function dmmessage:getMessageFromHbciXml($user as xs:string*, $tenant as xs:string, $message-id as xs:string) {
	let $data := doc(concat($main:home-data,'/hbci_',$message-id,'_receive.dm.xml'))
	return
		<Messages>{
			for $message at $id in $data/Messages/Message
			let $ts := local:hbci-timestamp($message)
			let $text := local:hbci-json-text(local:maybe-decode-hbci-text(string($message)))
			where exists($ts) and $ts > xs:dateTime(string(current-dateTime() - xs:dayTimeDuration("P1D")))
			return
				<Message nr="{$id}" timestamp="{substring(string($message/@timestamp),1,19)}" type="{local:hbci-message-type($text)}">{$text}</Message>
		}</Messages>
};


(: 
Send Message from Docman (to the HBCI/FinTS module)
POST http://localhost:8080/exist/restxq/docman/tenants/test/messages/1234567/send-message-to-hbci.json
POST /api/xml/tenants/bix/messages/12345678/send-message-to-hbci.json
:)
(: REPLACED BY /receive (for sending PIN from Web and for receiving that at HBCI module)
declare
    %rest:POST
    %rest:path("/docman/xml/tenants/{$tenant}/messages/{$message-id}/send-message-to-hbci.json")
    %rest:query-param("input", "{$input}", "")
	%rest:query-param("user", "{$user}", "Guest")
	%output:method("xml")
	%output:media-type("application/xml") 
function dmmessage:sendMessageToHbciXml($user as xs:string*, $tenant as xs:string, $message-id as xs:string, $input) {
	let $filename := concat('hbci_',$message-id,'_send.dm.xml')
	let $data := <Message>{$input}</Message>
	let $write := xmldb:store($main:home-data, $filename, $data)
	return
		<result>
			{"Send message '"|| string($input) ||"' to HBCI/FinTS module."}
		</result>
};
:)
