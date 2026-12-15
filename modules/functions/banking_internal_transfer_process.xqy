xquery version "3.1";

(: Interner Kontoübertrag aus BankBalancingTask. SCA → pending. :)

import module namespace banking="http://bintellix.com/docman/banking" at "/db/apps/docman/modules/module_banking.xqm";

let $home-data := request:get-attribute('home-data')
let $tenant := request:get-attribute('tenant')
let $year := xs:integer(request:get-attribute('year'))
let $binder := request:get-attribute('binder')
let $process-id := request:get-attribute('process-id')

let $doc-uri := $home-data || '/' || $tenant || '/' || $year || '/' || $binder || '/' || $process-id || '.dm.xml'
let $process := doc($doc-uri)/Process
let $task := $process/Tasks/BankBalancingTask[1]

return
	if (empty($process)) then
		<result ok="false"><error>Process not found</error></result>
	else if (empty($task)) then
		<result ok="true"><info>No BankBalancingTask</info></result>
	else if (normalize-space(string($task/@status)) = 'sent') then
		<result ok="true"><info>Already sent</info></result>
	else
		let $_ :=
			if (exists($task/@status)) then update value $task/@status with 'pending'
			else update insert attribute status {'pending'} into $task
		let $source := normalize-space(string($task/Owner))
		let $dest := normalize-space(string($task/Other))
		let $amount := xs:double(($task/Amount/@value, 0)[1])
		let $unit := (string($task/Amount/@unit), 'EUR')[1]
		let $usage := string(($task/Description, 'Kontoausgleich')[1])
		let $date :=
			if ($task/TriggerDate castable as xs:date) then xs:date($task/TriggerDate)
			else if ($task/@date castable as xs:date) then xs:date($task/@date)
			else current-date()
		let $transfer :=
			try {
				banking:internalTransferViaFinTS($home-data, $tenant, $year, $source, $dest, $date, $amount, $unit, $usage)
			} catch * {
				<result><error>{$err:code}: {$err:description}</error></result>
			}
		let $text := string($transfer)
		let $sca := string($transfer/@sca) = 'true' or contains($text, 'SCA_REQUIRED')
		let $ok := not($sca) and (contains($text, 'ok="true"') or contains($text, "ok='true'"))
		return
			if ($sca) then
				let $_ := update value $task/@status with 'pending'
				return <result ok="false" sca="true" bank-account="{$source}"><transfer>{$transfer}</transfer></result>
			else if (not($ok)) then
				let $_ := update value $task/@status with 'failed'
				return <result ok="false" sca="false" bank-account="{$source}"><transfer>{$transfer}</transfer></result>
			else
				let $_ := update value $task/@status with 'sent'
				return <result ok="true" sca="false" bank-account="{$source}"><transfer>{$transfer}</transfer></result>
