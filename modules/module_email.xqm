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

module namespace email = "http://bintellix.com/docman/email";

import module namespace process="http://exist-db.org/xquery/process";
import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";

declare namespace mail = "http://exist-db.org/xquery/mail";


declare function local:replaceAttributeValue($node as item(), $attributeName as xs:string, $attributeOldValue as xs:string, $attributeNewValue as xs:string) {

	if ($node instance of document-node()) then
		local:replaceAttributeValue($node/*, $attributeName, $attributeOldValue, $attributeNewValue)
	else if ($node instance of element()) then
		element { node-name($node) } {
			for $attribute in $node/@*
			return
				if ($attribute/name()=$attributeName and $attribute/data() = $attributeOldValue) then
					attribute {$attributeName} {$attributeNewValue}
				else
					$attribute
			,
			for $subnode in $node/node()
			return
				local:replaceAttributeValue($subnode, $attributeName, $attributeOldValue, $attributeNewValue)
		}
	else if($node instance of comment()) then 
		comment { ' ' }
	else if($node instance of text()) then 
		$node
	else
		$node
};


(: XML-Namen: kein führendes Digit/Punkt/Bindestrich; leere Reste vermeiden. :)
declare function local:safe-ncname($name as xs:string) as xs:string {
	let $cleaned := replace($name, '[^A-Za-z0-9_\-\.]', '-')
	let $trimmed := replace($cleaned, '^[\-\.]+', '')
	return
		if ($trimmed = '' or matches($trimmed, '^[0-9]')) then
			'a-' || (if ($trimmed = '') then 'attr' else $trimmed)
		else
			$trimmed
};

(: Präfix nur behalten, wenn es im Modul gebunden ist. Sonst wird aus o:p der Name o-p. :)
declare function local:element-name($n as element()) as xs:QName {
	if (namespace-uri($n) = 'http://exist-db.org/xquery/mail') then
		node-name($n)
	else
		let $lexical := string(node-name($n))
		let $raw :=
			if (contains($lexical, ':')) then
				concat(substring-before($lexical, ':'), '-', substring-after($lexical, ':'))
			else
				$lexical
		return
			QName('', local:safe-ncname($raw))
};

declare function local:cleanupNamespace($n as node()) as node() {
	if($n instance of element()) then (
		element { local:element-name($n) }
		{
			for $attribute in $n/@*
			return 
				attribute {
					local:safe-ncname(
						if (namespace-uri($attribute) = '') then
							local-name($attribute)
						else
							string(node-name($attribute))
					)
				} { $attribute/data() }
			,
			for $node in $n/node()
			return
				local:cleanupNamespace($node)
		}
	) else if($n instance of document-node()) then (
		document { local:cleanupNamespace($n/node()) }
	) else if($n instance of comment()) then (
		comment { ' ' }
	) else if($n instance of text()) then (
		$n
    ) else (
		$n
	)
};

(: Liest IMAP-Zugang aus tenant.dm.xml/EmailAccount. :)
declare function local:mailbox($tenant as xs:string) as element()? {
	let $email := doc($main:home-data||'/'||$tenant||'/tenant.dm.xml')/Tenant/EmailAccount
	let $host := normalize-space(string($email/Hostname))
	let $user := normalize-space(string($email/Username))
	let $password := string($email/Password)
	let $tls :=
		let $mode := lower-case(normalize-space(string($email/TlsMode)))
		return
			if ($mode = ('tls', 'starttls', 'none')) then $mode
			else 'tls'
	let $port :=
		let $raw := normalize-space(string($email/Port))
		return
			if ($raw castable as xs:integer) then $raw
			else if ($tls = 'tls') then '993'
			else '143'
	let $protocol := if ($tls = 'tls') then 'imaps' else 'imap'
	return
		if ($host != '' and $user != '' and normalize-space($password) != '') then
			<mailbox host="{$host}" port="{$port}" user="{$user}" password="{$password}" protocol="{$protocol}" tls="{$tls}"/>
		else
			()
};

declare function local:mail-properties($tenant as xs:string) as element(properties)? {
	let $box := local:mailbox($tenant)
	return
		if (empty($box)) then
			()
		else
			let $tls := string($box/@tls)
			let $proto := string($box/@protocol)
			let $port := string($box/@port)
			return
				<properties>
					<property name="mail.debug" value="false"/>
					<property name="mail.store.protocol" value="{$proto}"/>
					{
						if ($tls = 'tls') then (
							<property name="mail.imaps.host" value="{string($box/@host)}"/>,
							<property name="mail.imaps.port" value="{$port}"/>,
							<property name="mail.imaps.user" value="{string($box/@user)}"/>,
							<property name="mail.imaps.password" value="{string($box/@password)}"/>,
							<property name="mail.imaps.ssl.enable" value="true"/>
						)
						else if ($tls = 'starttls') then (
							<property name="mail.imap.host" value="{string($box/@host)}"/>,
							<property name="mail.imap.port" value="{$port}"/>,
							<property name="mail.imap.user" value="{string($box/@user)}"/>,
							<property name="mail.imap.password" value="{string($box/@password)}"/>,
							<property name="mail.imap.ssl.enable" value="false"/>,
							<property name="mail.imap.starttls.enable" value="true"/>,
							<property name="mail.imap.starttls.required" value="true"/>
						)
						else (
							<property name="mail.imap.host" value="{string($box/@host)}"/>,
							<property name="mail.imap.port" value="{$port}"/>,
							<property name="mail.imap.user" value="{string($box/@user)}"/>,
							<property name="mail.imap.password" value="{string($box/@password)}"/>,
							<property name="mail.imap.ssl.enable" value="false"/>,
							<property name="mail.imap.starttls.enable" value="false"/>
						)
					}
				</properties>
};

declare function local:folder-name($folder as xs:string?) as xs:string {
	let $name := if (normalize-space(string($folder)) = '') then 'INBOX' else normalize-space(string($folder))
	return
		if (matches($name, '^[A-Za-z0-9][A-Za-z0-9_./\-]*$') and not(contains($name, '..'))) then
			$name
		else
			error(xs:QName('email:invalid-folder'), concat('Ungültiger Ordnername: ', $name))
};

declare function local:flag-value($value as xs:string?) as xs:boolean? {
	let $text := lower-case(normalize-space(string($value)))
	return
		if ($text = '') then
			()
		else if ($text = ('true', '1', 'yes', 'ja')) then
			true()
		else if ($text = ('false', '0', 'no', 'nein')) then
			false()
		else
			error(xs:QName('email:invalid-flag'), concat('Flagwert muss true oder false sein: ', $value))
};

declare function local:imap-escape($value as xs:string) as xs:string {
	replace(replace($value, '\\', '\\\\'), '"', '\\"')
};

declare function local:imap-quote($value as xs:string) as xs:string {
	concat('"', local:imap-escape($value), '"')
};

declare function local:imap-unquote($value as xs:string) as xs:string {
	let $raw := normalize-space($value)
	return
		if (starts-with($raw, '"') and ends-with($raw, '"') and string-length($raw) ge 2) then
			replace(replace(substring($raw, 2, string-length($raw) - 2), '\\"', '"'), '\\\\', '\\')
		else
			$raw
};

(: SELECT "INBOX" merkt sich den Ordner für die folgenden Befehle. :)
declare function local:selected-mailbox($command as xs:string) as xs:string? {
	if (not(matches($command, '^(SELECT|EXAMINE)\s+\S'))) then
		()
	else
		local:imap-unquote(replace($command, '^(SELECT|EXAMINE)\s+', ''))
};

(: Diese Befehle gelten nur in einer bereits gewählten Mailbox. :)
declare function local:needs-selected-mailbox($command as xs:string) as xs:boolean {
	matches($command, '^(UID\s+)?(STORE|FETCH|COPY|EXPUNGE|SEARCH|MOVE)\s')
};

declare function local:imap-url($box as element(mailbox), $mailbox as xs:string?) as xs:string {
	let $scheme := if (string($box/@protocol) = 'imap') then 'imap' else 'imaps'
	let $port := normalize-space(string($box/@port))
	let $authority :=
		if ($port = '') then string($box/@host)
		else concat(string($box/@host), ':', $port)
	return
		if (normalize-space(string($mailbox)) = '') then
			concat($scheme, '://', $authority, '/')
		else
			concat($scheme, '://', $authority, '/', $mailbox)
};

(:
	curl wertet nur ein --request aus und wählt die Mailbox nur, wenn sie im URL-Pfad steht.
	Jeder Befehl läuft deshalb einzeln. Sonst antwortet der Server mit NO und curl mit Fehler 21.
:)
declare function local:imap-exec($box as element(mailbox), $mailbox as xs:string?, $command as xs:string) as element(imap) {
	let $user-line := concat('user = "', local:imap-escape(string($box/@user)), ':', local:imap-escape(string($box/@password)), '"')
	let $selected := if (local:needs-selected-mailbox($command)) then $mailbox else ()
	let $args := (
		'curl', '--silent', '--show-error', '--max-time', '30', '--config', '-',
		'--url', local:imap-url($box, $selected),
		'--request', $command
	)
	let $run := process:execute($args, <options><stdin><line>{$user-line}</line></stdin></options>)
	let $lines := (
		for $line in $run/stdout/line return string($line),
		for $line in $run/stderr/line return string($line)
	)
	let $safe :=
		for $line in $lines
		where not(contains($line, string($box/@password))) and not(contains($line, string($box/@user)))
		return $line
	let $failure :=
		for $line in $safe
		where matches($line, '(^|[ *])(NO|BAD)( |$)')
		return $line
	return
		if (xs:integer($run/@exitCode) ne 0 or exists($failure)) then
			<imap ok="false"><error>{concat($command, ': ', string(($failure, $safe, 'IMAP-Befehl fehlgeschlagen')[1]))}</error></imap>
		else
			<imap ok="true">{
				for $line in $safe
				return <line>{$line}</line>
			}</imap>
};

declare function local:imap-chain($box as element(mailbox), $mailbox as xs:string?, $commands as xs:string*) as element(imap) {
	if (empty($commands)) then
		<imap ok="true"/>
	else
		let $command := string($commands[1])
		let $opened := local:selected-mailbox($command)
		let $active := ($opened, $mailbox)[1]
		let $run :=
			if (local:needs-selected-mailbox($command) and normalize-space(string($active)) = '') then
				<imap ok="false"><error>IMAP-Befehl benötigt einen ausgewählten Ordner: {$command}</error></imap>
			else
				local:imap-exec($box, $active, $command)
		return
			if ($run/@ok = 'false') then
				$run
			else
				let $rest := local:imap-chain($box, $active, subsequence($commands, 2))
				return
					if ($rest/@ok = 'false') then
						$rest
					else
						<imap ok="true">{
							$run/line,
							$rest/line
						}</imap>
};

declare function local:imap($box as element(mailbox), $commands as xs:string+) as element(imap) {
	local:imap-chain($box, (), $commands)
};

declare function local:flag-command($number as xs:integer, $flag as xs:string, $value as xs:boolean?) as xs:string? {
	if (empty($value)) then
		()
	else
		concat('STORE ', $number, if ($value) then ' +FLAGS (' else ' -FLAGS (', $flag, ')')
};

declare function local:list-name($line as xs:string) as xs:string? {
	if (not(starts-with($line, '* LIST '))) then
		()
	else
		let $raw := replace($line, '^\* LIST \(.*\) \S+ ', '')
		return
			if (starts-with($raw, '"')) then
				replace(substring($raw, 2, string-length($raw) - 2), '\\"', '"')
			else
				normalize-space($raw)
};

declare function email:read-emails($tenant as xs:string) as item() {
	email:read-emails($tenant, 'INBOX')
};

declare function email:read-emails($tenant as xs:string, $folder as xs:string) as item() {
	let $MailProperties := local:mail-properties($tenant)
	return
		if (empty($MailProperties)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else
			let $lMailSessionHandle := mail:get-mail-session($MailProperties)

	let $lMailStoreHandle := mail:get-mail-store($lMailSessionHandle)

	let $folder-name := local:folder-name($folder)
	let $lMailFolderHandle := mail:get-mail-folder($lMailStoreHandle, $folder-name) 

	let $lMessageListHandle := mail:get-message-list($lMailFolderHandle)

	let $MessageList := mail:get-message-list-as-xml($lMessageListHandle, false())
	let $box := local:mailbox($tenant)
	let $numbers :=
		for $message in $MessageList//*:message
		let $number := normalize-space(string($message/@number))
		where $number castable as xs:integer
		return xs:integer($number)
	let $counts :=
		if (exists($box)) then
			local:attachment-counts($box, $folder-name, $numbers)
		else
			()

	return 
	(: 
		mail:search-message-list()
	:)
		<result folder="{$folder-name}">	
			{local:with-attachment-counts($MessageList, $counts)}

			{mail:close-message-list($lMessageListHandle)}
			{mail:close-mail-folder($lMailFolderHandle, false())}
			{mail:close-mail-store($lMailStoreHandle)}
		</result>	
};

(: BODYSTRUCTURE-Zeilen, die curl auf mehrere Zeilen verteilt, wieder zusammensetzen. :)
declare function local:fetch-records($lines as xs:string*) as xs:string* {
	let $acc := fold-left($lines, <acc><current/></acc>, function($acc, $line) {
		if (matches($line, '^\* \d+ FETCH ')) then
			<acc>
				<current>{$line}</current>
				{
					if (normalize-space(string($acc/current)) != '') then
						<item>{string($acc/current)}</item>
					else (),
					$acc/item
				}
			</acc>
		else if (normalize-space(string($acc/current)) != '') then
			<acc>
				<current>{concat(string($acc/current), ' ', $line)}</current>
				{$acc/item}
			</acc>
		else
			$acc
	})
	return (
		$acc/item/string(),
		if (normalize-space(string($acc/current)) != '') then string($acc/current) else ()
	)
};

declare function local:structure-tokens($text as xs:string) as xs:string* {
	for $match in analyze-string($text, '"([^"\\]|\\.)*"|NIL|\d+|[()]')//fn:match
	return string($match)
};

declare function local:closing-paren($tokens as xs:string*, $index as xs:integer, $depth as xs:integer) as xs:integer {
	if ($index gt count($tokens)) then
		count($tokens)
	else if ($tokens[$index] = '(') then
		local:closing-paren($tokens, $index + 1, $depth + 1)
	else if ($tokens[$index] = ')' and $depth le 1) then
		$index
	else if ($tokens[$index] = ')') then
		local:closing-paren($tokens, $index + 1, $depth - 1)
	else
		local:closing-paren($tokens, $index + 1, $depth)
};

declare function local:add-tally($left as element(tally), $right as element(tally)) as element(tally) {
	<tally count="{xs:integer($left/@count) + xs:integer($right/@count)}" error="{if ($left/@error = 'true' or $right/@error = 'true') then 'true' else 'false'}"/>
};

(: Ein Blatt zählt einmal: Disposition ATTACHMENT, application/octet-stream, oder Dateiname außer text/plain und text/html. PDF ohne Disposition ist ein Fehler der ganzen Nachricht. :)
declare function local:leaf-tally($tokens as xs:string*, $open as xs:integer, $close as xs:integer) as element(tally) {
	let $slice := subsequence($tokens, $open, $close - $open + 1)
	let $quoted :=
		for $token in $slice
		where starts-with($token, '"')
		return upper-case($token)
	let $type := replace(string($quoted[1]), '^"|"$', '')
	let $subtype := replace(string($quoted[2]), '^"|"$', '')
	let $attachment := some $at in 1 to (count($slice) - 1) satisfies $slice[$at] = '(' and upper-case($slice[$at + 1]) = '"ATTACHMENT"'
	let $inline := some $at in 1 to (count($slice) - 1) satisfies $slice[$at] = '(' and upper-case($slice[$at + 1]) = '"INLINE"'
	let $filename := some $token in $slice satisfies upper-case($token) = ('"FILENAME"', '"NAME"')
	let $pdf := $type = 'APPLICATION' and $subtype = 'PDF'
	let $text-body := $type = 'TEXT' and $subtype = ('PLAIN', 'HTML')
	let $octet := $type = 'APPLICATION' and $subtype = 'OCTET-STREAM'
	let $error := $pdf and not($attachment or $inline)
	let $count :=
		if ($error) then 0
		else if ($attachment or $octet or ($filename and not($text-body))) then 1
		else 0
	return <tally count="{$count}" error="{if ($error) then 'true' else 'false'}"/>
};

declare function local:walk-siblings($tokens as xs:string*, $index as xs:integer, $end as xs:integer) as element(tally) {
	if ($index gt $end or $index lt 1 or $tokens[$index] != '(') then
		<tally count="0" error="false"/>
	else if ($tokens[$index + 1] = '(') then
		let $close := local:closing-paren($tokens, $index, 0)
		let $inner := local:walk-siblings($tokens, $index + 1, $close - 1)
		let $rest := local:walk-siblings($tokens, $close + 1, $end)
		return local:add-tally($inner, $rest)
	else
		let $close := local:closing-paren($tokens, $index, 0)
		let $one := local:leaf-tally($tokens, $index, $close)
		let $rest := local:walk-siblings($tokens, $close + 1, $end)
		return local:add-tally($one, $rest)
};

declare function local:structure-tally($record as xs:string) as element(tally) {
	let $body := replace($record, '^.*BODYSTRUCTURE\s*', '')
	let $tokens := local:structure-tokens($body)
	return
		if (empty($tokens) or $tokens[1] != '(') then
			<tally count="0" error="false" seen="false"/>
		else
			let $close := local:closing-paren($tokens, 1, 0)
			let $tally :=
				if ($tokens[2] = '(') then
					local:walk-siblings($tokens, 2, $close - 1)
				else
					local:leaf-tally($tokens, 1, $close)
			return <tally count="{$tally/@count}" error="{$tally/@error}" seen="true"/>
};

declare function local:counts-for-chunk($box as element(mailbox), $folder as xs:string, $ids as xs:integer+) as element(count)* {
	let $set := string-join(for $id in $ids return string($id), ',')
	let $quote := local:imap-quote($folder)
	let $fetched := local:imap($box, (concat('SELECT ', $quote), concat('FETCH ', $set, ' (BODYSTRUCTURE)')))
	return
		if ($fetched/@ok = 'false') then
			()
		else
			for $record in local:fetch-records(for $line in $fetched/line return string($line))
			let $number := replace($record, '^\* (\d+)\s+FETCH(\s.*)?$', '$1')
			where matches($number, '^\d+$')
			let $tally := local:structure-tally($record)
			return
				if ($tally/@seen = 'false') then
					<count number="{$number}" value="?"/>
				else if ($tally/@error = 'true') then
					<count number="{$number}" value="error"/>
				else
					<count number="{$number}" value="{string($tally/@count)}"/>
};

(: Nur die Nummern der Liste, in Blöcken. Fehlender Treffer bleibt dem Aufrufer als „?“ überlassen. :)
declare function local:attachment-counts($box as element(mailbox), $folder as xs:string, $ids as xs:integer*) as element(count)* {
	if (empty($ids)) then
		()
	else
		let $chunk := subsequence($ids, 1, 40)
		let $rest := subsequence($ids, 41)
		return (local:counts-for-chunk($box, $folder, $chunk), local:attachment-counts($box, $folder, $rest))
};

declare function local:with-attachment-counts($node as node()?, $counts as element(count)*) as node()? {
	if (empty($node)) then
		()
	else if ($node instance of document-node()) then
		document {
			for $child in $node/node()
			return local:with-attachment-counts($child, $counts)
		}
	else if ($node instance of element() and local-name($node) = 'message') then
		let $number := string($node/@number)
		let $hit := $counts[@number = $number][1]
		let $value := if (exists($hit)) then string($hit/@value) else "?"
		return
			element { node-name($node) } {
				$node/@*[local-name() != "attachments"],
				attribute attachments { $value },
				$node/node()
			}
	else if ($node instance of element()) then
		element { node-name($node) } {
			$node/@*,
			for $child in $node/node()
			return local:with-attachment-counts($child, $counts)
		}
	else
		$node
};

declare function local:sent-by-servers($folder as xs:long, $message as element()?) as xs:string* {
	let $sent := normalize-space(string($message/*:sent[1]))
	let $number := string($message/@number)
	where $message and $sent and $number
	return
		try {
			let $search := <searchTerm type="sent" comparison="eq" format="yyyy-MM-dd" date="{substring($sent, 1, 10)}"/>
			let $handle := mail:search-message-list($folder, $search)
			let $listed := mail:get-message-list-as-xml($handle, true())
			let $hosts :=
				for $header in $listed//*:message[string(@number) = $number]/*:headers/*:header[lower-case(string(@name)) = 'received']
				let $after := tokenize(concat(' ', string($header/@value)), '\sby\s+')[2]
				let $host := replace(tokenize(normalize-space($after), '[^A-Za-z0-9.\-]+')[1], '^\.+|\.+$', '')
				where $host and matches($host, '[A-Za-z]')
				return $host
			let $unique := fold-left($hosts, (), function($found, $host) {
				if ($host = $found) then $found else ($found, $host)
			})
			return (mail:close-message-list($handle), $unique)
		} catch * {
			()
		}
};

declare function local:with-sent-by($node as node(), $servers as xs:string*) as node() {
	if (empty($servers)) then
		$node
	else if ($node instance of document-node()) then
		document {
			for $child in $node/node()
			return local:with-sent-by($child, $servers)
		}
	else if ($node instance of element() and local-name($node) = 'message') then
		element { node-name($node) } {
			$node/@*,
			$node/node(),
			element { QName(namespace-uri($node), 'received-by') } {
				for $server in $servers
				return element { QName(namespace-uri($node), 'server') } { $server }
			}
		}
	else if ($node instance of element()) then
		element { node-name($node) } {
			$node/@*,
			for $child in $node/node()
			return local:with-sent-by($child, $servers)
		}
	else
		$node
};

declare function email:read-message($tenant as xs:string, $id as xs:integer) as item() {
	email:read-message($tenant, $id, 'INBOX')
};

declare function email:read-message($tenant as xs:string, $id as xs:integer, $folder as xs:string) as item() {
	let $MailProperties := local:mail-properties($tenant)
	return
		if (empty($MailProperties)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else
			let $lMailSessionHandle := mail:get-mail-session($MailProperties)

	let $lMailStoreHandle := mail:get-mail-store($lMailSessionHandle)

	let $folder-name := local:folder-name($folder)
	let $lMailFolderHandle := mail:get-mail-folder($lMailStoreHandle, $folder-name) 

	let $lMessageListHandle := mail:get-message-list($lMailFolderHandle)

	let $cleaned := local:replaceAttributeValue(local:cleanupNamespace(mail:get-messages($lMailFolderHandle, ($id))), 'mime-type', 'application/octet-stream', 'application/pdf')
	let $message := if ($cleaned instance of document-node()) then $cleaned//*:message[1] else $cleaned//*:message[1]
	let $servers := local:sent-by-servers($lMailFolderHandle, $message)

	return 
		<result i="{$id}" folder="{$folder-name}">	
			{local:with-sent-by($cleaned, $servers)}

			{mail:close-message-list($lMessageListHandle)}
			{mail:close-mail-folder($lMailFolderHandle, false())}
			{mail:close-mail-store($lMailStoreHandle)}
		</result>	
};


declare function email:read-attachment($tenant as xs:string, $mail-id as xs:integer, $att-number as xs:integer) as item() {
	email:read-attachment($tenant, $mail-id, $att-number, 'INBOX')
};

declare function email:read-attachment($tenant as xs:string, $mail-id as xs:integer, $att-number as xs:integer, $folder as xs:string) as item() {
	let $MailProperties := local:mail-properties($tenant)
	return
		if (empty($MailProperties)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else
			let $lMailSessionHandle := mail:get-mail-session($MailProperties)

	let $lMailStoreHandle := mail:get-mail-store($lMailSessionHandle)

	let $folder-name := local:folder-name($folder)
	let $lMailFolderHandle := mail:get-mail-folder($lMailStoreHandle, $folder-name) 

	let $lMessageListHandle := mail:get-message-list($lMailFolderHandle)

	let $Messages := local:cleanupNamespace(mail:get-messages($lMailFolderHandle, ($mail-id)))

	return 
		<result id="{$mail-id}" att-number="{$att-number}" folder="{$folder-name}">
			{local:replaceAttributeValue($Messages/mail:message/mail:attachment[$att-number], 'mime-type', 'application/octet-stream', 'application/pdf')}

			{mail:close-message-list($lMessageListHandle)}
			{mail:close-mail-folder($lMailFolderHandle, false())}
			{mail:close-mail-store($lMailStoreHandle)}
		</result>	
};

declare function email:list-folders($tenant as xs:string) as element() {
	let $box := local:mailbox($tenant)
	return
		if (empty($box)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else
			let $listed := local:imap($box, ('LIST "" "*"'))
			return
				if ($listed/@ok = 'false') then
					<error>{string($listed/error)}</error>
				else
					<folders>{
						for $name in distinct-values(
							for $line in $listed/line
							return local:list-name(string($line))
						)
						where $name != ''
						order by $name
						return <folder>{$name}</folder>
					}</folders>
};

declare function local:imap-day($year as xs:integer, $month as xs:integer, $day as xs:integer) as xs:string {
	let $months := ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')
	return concat(string($day), '-', $months[$month], '-', string($year))
};

declare function local:imap-search-ids($found as element(imap)) as xs:integer* {
	if ($found/@ok = 'false') then
		()
	else
		let $text := normalize-space(string-join($found/line[contains(., 'SEARCH')], ' '))
		for $token in tokenize(substring-after($text, 'SEARCH'), '\s+')
		where matches($token, '^\d+$')
		return xs:integer($token)
};

(: IMAP TEXT = Header + Body. Jahr über SINCE/BEFORE. :)
declare function local:imap-text-ids($box as element(mailbox), $folder as xs:string, $year as xs:integer, $q as xs:string) as xs:integer* {
	let $folder-name := local:folder-name($folder)
	let $quoted := local:imap-quote(normalize-space($q))
	let $range := concat('SINCE ', local:imap-day($year, 1, 1), ' BEFORE ', local:imap-day($year + 1, 1, 1))
	let $select := concat('SELECT ', local:imap-quote($folder-name))
	let $with-charset := local:imap($box, ($select, concat('SEARCH CHARSET UTF-8 ', $range, ' TEXT ', $quoted)))
	let $ids := local:imap-search-ids($with-charset)
	return
		if (exists($ids) or string($with-charset/@ok) = 'true') then
			$ids
		else
			local:imap-search-ids(local:imap($box, ($select, concat('SEARCH ', $range, ' TEXT ', $quoted))))
};

declare function local:unquote-imap($value as xs:string) as xs:string {
	let $raw := normalize-space($value)
	return
		if ($raw = '' or $raw = 'NIL') then
			''
		else if (starts-with($raw, '"') and ends-with($raw, '"') and string-length($raw) ge 2) then
			replace(replace(substring($raw, 2, string-length($raw) - 2), '\\"', '"'), '\\\\', '\\')
		else
			$raw
};

(: Aus FETCH ENVELOPE: quoted Strings = Date/Subject; Absender aus mailbox-host. :)
declare function local:parse-envelope-line($text as xs:string, $folder-name as xs:string) as element(message)? {
	if (not(matches($text, '^\* \d+ FETCH \(ENVELOPE'))) then
		()
	else
		let $number := xs:integer(replace($text, '^\* (\d+) FETCH \(ENVELOPE.*$', '$1'))
		let $quoted := analyze-string($text, '"([^"\\]|\\.)*"')//fn:match
		let $date := local:unquote-imap(string($quoted[1]))
		let $subject := local:unquote-imap(string($quoted[2]))
		let $mailbox := analyze-string($text, 'NIL\s+"([^"]+)"\s+"([^"]+)"')//fn:match[1]
		let $from :=
			if (exists($mailbox)) then
				concat(string($mailbox/fn:group[@nr = '1']), '@', string($mailbox/fn:group[@nr = '2']))
			else
				let $email := analyze-string($text, '[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}')//fn:match[1]
				return string($email)
		return
			<message number="{$number}" folder="{$folder-name}">
				<sent>{$date}</sent>
				<subject>{$subject}</subject>
				<from>{$from}</from>
			</message>
};

declare function local:fetch-envelopes($box as element(mailbox), $folder as xs:string, $ids as xs:integer+) as element(message)* {
	let $folder-name := local:folder-name($folder)
	let $set := string-join(for $id in $ids return string($id), ',')
	let $fetched := local:imap($box, (
		concat('SELECT ', local:imap-quote($folder-name)),
		concat('FETCH ', $set, ' (ENVELOPE)')
	))
	return
		if ($fetched/@ok = 'false') then
			()
		else
			for $line in $fetched/line
			return local:parse-envelope-line(string($line), $folder-name)
};

(:
	Volltextsuche serverseitig per IMAP TEXT (Content-Suche auf dem Mailhost).
	Docman lädt nur ENVELOPE der Treffer-IDs — keinen Message-Body, keine volle Ordnerliste.
:)
declare function email:search-messages(
	$tenant as xs:string,
	$folder as xs:string?,
	$year as xs:integer,
	$q as xs:string,
	$limit as xs:integer
) as element(message)* {
	let $query := normalize-space($q)
	let $box := local:mailbox($tenant)
	let $folder-name := local:folder-name($folder)
	return
		if ($query = '' or empty($box) or $limit lt 1) then
			()
		else
			try {
				let $ids := subsequence(local:imap-text-ids($box, $folder-name, $year, $query), 1, $limit)
				return
					if (empty($ids)) then
						()
					else
						local:fetch-envelopes($box, $folder-name, $ids)
			} catch * {
				()
			}
};

(: Offene Nachrichten des Jahres: im Posteingang, ohne Kennzeichen erledigt. :)
declare function email:count-unfinished($tenant as xs:string, $year as xs:integer) as xs:integer {
	let $box := local:mailbox($tenant)
	let $search := concat(
		'SEARCH UNKEYWORD erledigt SINCE ', local:imap-day($year, 1, 1),
		' BEFORE ', local:imap-day($year + 1, 1, 1)
	)
	return
		if (empty($box)) then
			0
		else
			try {
				let $found := local:imap($box, ('SELECT "INBOX"', $search))
				return count(local:imap-search-ids($found))
			} catch * {
				0
			}
};

declare function email:set-flags($tenant as xs:string, $folder as xs:string, $number as xs:integer, $seen as xs:string?, $flagged as xs:string?, $erledigt as xs:string?) as element() {
	let $box := local:mailbox($tenant)
	let $folder-name := local:folder-name($folder)
	let $seen-value := local:flag-value($seen)
	let $flagged-value := local:flag-value($flagged)
	let $erledigt-value := local:flag-value($erledigt)
	return
		if (empty($box)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else if ($number lt 1) then
			<error>Die Nachrichtennummer muss größer als 0 sein.</error>
		else if (empty(($seen-value, $flagged-value, $erledigt-value))) then
			<error>Mindestens eines der Flags seen, flagged oder erledigt muss gesetzt werden.</error>
		else
			let $selected := local:imap($box, (concat('SELECT ', local:imap-quote($folder-name))))
			let $permanent := string-join($selected/line, ' ')
			return
				if ($selected/@ok = 'false') then
					<error>{string($selected/error)}</error>
				else if (exists($erledigt-value) and not(contains($permanent, '\*'))) then
					<error>Das Postfach erlaubt keine eigenen IMAP-Kennzeichen. Erledigt kann nicht gespeichert werden.</error>
				else
					let $done := local:imap($box, (
						concat('SELECT ', local:imap-quote($folder-name)),
						local:flag-command($number, '\Seen', $seen-value),
						local:flag-command($number, '\Flagged', $flagged-value),
						local:flag-command($number, 'erledigt', $erledigt-value),
						concat('FETCH ', $number, ' (FLAGS)')
					))
					let $flags := string($done/line[matches(string(.), '^\* \d+ FETCH \(FLAGS')][last()])
					return
						if ($done/@ok = 'false') then
							<error>{string($done/error)}</error>
						else
							<result folder="{$folder-name}" number="{$number}" reload="true">
								<flag name="seen" value="{matches($flags, '\\Seen(\s|\)|$)')}"/>
								<flag name="flagged" value="{matches($flags, '\\Flagged(\s|\)|$)')}"/>
								<flag name="erledigt" value="{matches($flags, '(^|[ (\(])erledigt(\s|\)|$)')}"/>
							</result>
};

declare function email:move-message($tenant as xs:string, $folder as xs:string, $number as xs:integer, $to as xs:string) as element() {
	let $box := local:mailbox($tenant)
	let $source-name := local:folder-name($folder)
	let $target-name := local:folder-name($to)
	return
		if (empty($box)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else if ($number lt 1) then
			<error>Die Nachrichtennummer muss größer als 0 sein.</error>
		else if ($target-name = $source-name) then
			<error>Quell- und Zielordner sind identisch.</error>
		else
			let $capability := local:imap($box, ('CAPABILITY'))
			let $target-quote := local:imap-quote($target-name)
			let $source-quote := local:imap-quote($source-name)
			return
				if ($capability/@ok = 'false') then
					<error>{string($capability/error)}</error>
				else if (not(contains(string-join($capability/line, ' '), 'UIDPLUS'))) then
					<error>Das Postfach unterstützt kein UIDPLUS. Die Nachricht kann nicht einzeln aus dem Quellordner gelöscht werden.</error>
				else
					let $source-present := local:imap($box, (concat('LIST "" ', $source-quote)))
					let $source-exists := some $line in $source-present/line satisfies starts-with(normalize-space(string($line)), '* LIST')
					return
						if ($source-present/@ok = 'false' or not($source-exists)) then
							<error>Ordner "{$source-name}" existiert nicht.</error>
						else
							let $present := local:imap($box, (concat('LIST "" ', $target-quote)))
							let $created := not(some $line in $present/line satisfies starts-with(normalize-space(string($line)), '* LIST'))
							let $make :=
								if ($present/@ok = 'false') then
									$present
								else if (not($created)) then
									<imap ok="true"/>
								else
									local:imap($box, (concat('CREATE ', $target-quote)))
							return
								if ($make/@ok = 'false') then
									<error>Zielordner "{$target-name}" konnte nicht angelegt werden. {string($make/error)}</error>
								else
									let $copied := local:imap($box, (
										concat('SELECT ', $source-quote),
										concat('COPY ', $number, ' ', $target-quote),
										concat('FETCH ', $number, ' (UID)')
									))
									let $uid := replace(string($copied/line[contains(., 'FETCH') and contains(., 'UID')][1]), '^.*\(UID\s+(\d+).*$', '$1')
									return
										if ($copied/@ok = 'false') then
											<error>{string($copied/error)}</error>
										else if (not(matches($uid, '^\d+$'))) then
											<error>Die Nachricht wurde kopiert, die UID fehlt aber. Sie wurde im Quellordner nicht gelöscht.</error>
										else
											let $removed := local:imap($box, (
												concat('SELECT ', $source-quote),
												concat('UID STORE ', $uid, ' +FLAGS (\Deleted)'),
												concat('UID EXPUNGE ', $uid)
											))
											return
												if ($removed/@ok = 'false') then
													<error>Die Nachricht liegt im Zielordner, konnte im Quellordner aber nicht gelöscht werden. {string($removed/error)}</error>
												else
													<result folder="{$source-name}" number="{$number}" to="{$target-name}" status="moved" created="{$created}" reload="true">
														Die Nachrichtennummer gilt nur im Ordner "{$source-name}" und kann sich im Zielordner ändern.
													</result>
};

declare function email:delete-message($tenant as xs:string, $folder as xs:string, $number as xs:integer) as element() {
	let $box := local:mailbox($tenant)
	let $folder-name := local:folder-name($folder)
	let $quote := local:imap-quote($folder-name)
	return
		if (empty($box)) then
			<error>Kein Postfach für Mandant {$tenant} konfiguriert.</error>
		else if ($number lt 1) then
			<error>Die Nachrichtennummer muss größer als 0 sein.</error>
		else
			let $capability := local:imap($box, ('CAPABILITY'))
			return
				if ($capability/@ok = 'false') then
					<error>{string($capability/error)}</error>
				else if (not(contains(string-join($capability/line, ' '), 'UIDPLUS'))) then
					<error>Das Postfach unterstützt kein UIDPLUS. Die Nachricht kann nicht einzeln gelöscht werden.</error>
				else
					let $selected := local:imap($box, (
						concat('SELECT ', $quote),
						concat('FETCH ', $number, ' (UID)')
					))
					let $uid := replace(string($selected/line[contains(., 'FETCH') and contains(., 'UID')][1]), '^.*\(UID\s+(\d+).*$', '$1')
					return
						if ($selected/@ok = 'false') then
							<error>{string($selected/error)}</error>
						else if (not(matches($uid, '^\d+$'))) then
							<error>Die Nachricht {$number} wurde im Ordner "{$folder-name}" nicht gefunden.</error>
						else
							let $removed := local:imap($box, (
								concat('SELECT ', $quote),
								concat('UID STORE ', $uid, ' +FLAGS (\Deleted)'),
								concat('UID EXPUNGE ', $uid)
							))
							return
								if ($removed/@ok = 'false') then
									<error>{string($removed/error)}</error>
								else
									<result folder="{$folder-name}" number="{$number}" status="deleted" reload="true"/>
};


