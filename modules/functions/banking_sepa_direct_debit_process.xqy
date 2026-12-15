xquery version "3.1";

(: SEPA-Lastschrift aus SepaDirectDebitTask. SCA → pending. :)

import module namespace banking="http://bintellix.com/docman/banking" at "/db/apps/docman/modules/module_banking.xqm";

let $home-data := request:get-attribute('home-data')
let $tenant := request:get-attribute('tenant')
let $year := xs:integer(request:get-attribute('year'))
let $binder := request:get-attribute('binder')
let $process-id := request:get-attribute('process-id')

let $doc-uri := $home-data || '/' || $tenant || '/' || $year || '/' || $binder || '/' || $process-id || '.dm.xml'
let $process := doc($doc-uri)/Process
let $task := $process/Tasks/SepaDirectDebitTask[not(@status) or @status = ('', 'draft', 'pending')][1]

return
	if (empty($process)) then
		<result ok="false"><error>Process not found</error></result>
	else if (empty($task)) then
		<result ok="true"><info>No draft/pending SepaDirectDebitTask</info></result>
	else
		let $_ := (
			update value $task/@status with 'pending',
			update value $task/StatusMessage with 'Bankeinzug gestartet…'
		)
		let $kto := normalize-space(string($task/SourceAccount))
		let $country := (normalize-space(string($task/DebtorCountry)), 'DE')[1]
		let $bic := normalize-space(string($task/DebtorBic))
		let $iban := normalize-space(string($task/DebtorIban))
		let $name := normalize-space(string($task/DebtorName))
		let $amount := xs:double(($task/Amount/@value, 0)[1])
		let $unit := (string($task/Amount/@unit), 'EUR')[1]
		let $usage := string($task/UsageText)
		let $mandate := normalize-space(string($task/MandateRef))
		let $creditor := normalize-space(string($task/CreditorId))
		let $mandate-date :=
			if ($task/MandateDate castable as xs:date) then xs:date($task/MandateDate)
			else current-date()
		let $date :=
			if ($task/ExecutionDate castable as xs:date) then xs:date($task/ExecutionDate)
			else current-date()
		let $transfer :=
			try {
				banking:directDebitViaFinTS($home-data, $tenant, $year, $kto, $country, $bic, $iban, $name, $date, $amount, $unit, $usage, $mandate, $mandate-date, $creditor)
			} catch * {
				<result><error>{$err:code}: {$err:description}</error></result>
			}
		let $text := string($transfer)
		let $sca := string($transfer/@sca) = 'true' or contains($text, 'SCA_REQUIRED')
		let $ok := not($sca) and (contains($text, 'ok="true"') or contains($text, "ok='true'"))
		return
			if ($sca) then
				let $_ := (
					update value $task/@status with 'pending',
					update value $task/StatusMessage with 'Wartet auf Freigabe (photoTAN/QR).'
				)
				return <result ok="false" sca="true" bank-account="{$kto}"><transfer>{$transfer}</transfer></result>
			else if (not($ok)) then
				let $_ := (
					update value $task/@status with 'failed',
					update value $task/StatusMessage with $text
				)
				return <result ok="false" sca="false" bank-account="{$kto}"><transfer>{$transfer}</transfer></result>
			else
				let $_ := (
					update value $task/@status with 'sent',
					update value $task/StatusMessage with 'Bankeinzug erfolgreich'
				)
				return <result ok="true" sca="false" bank-account="{$kto}"><transfer>{$transfer}</transfer></result>
