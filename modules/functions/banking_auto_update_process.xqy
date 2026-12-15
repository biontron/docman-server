xquery version "3.1";

(:
Periodic FinTS auto update for OnlineBanking accounts of the current year.
Runs hourly via scheduler; only acts around 06:00 local time.
Per account: Parameter updateIntervalHours (default 24, enabled=true).
Lookback: Parameter historyDays (default 14 for auto).
Uses mode=auto; SCA_REQUIRED is recorded without blocking.
:)

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace banking="http://bintellix.com/docman/banking" at "/db/apps/docman/modules/module_banking.xqm";

declare function local:current-year() as xs:integer {
	xs:integer(format-date(current-date(), '[Y0000]'))
};

declare function local:is-morning-window() as xs:boolean {
	let $hour := xs:integer(format-dateTime(current-dateTime(), '[H01]'))
	return $hour = 6
};

declare function local:param($bank as element(BankAccount), $name as xs:string) as element(Parameter)? {
	($bank/BankAccountDetail/OnlineBanking/Parameters/Parameter[@name = $name])[1]
};

declare function local:interval-enabled($bank as element(BankAccount)) as xs:boolean {
	let $p := local:param($bank, 'updateIntervalHours')
	return
		if (empty($p)) then true()
		else if (exists($p/@enabled)) then xs:boolean($p/@enabled)
		else true()
};

declare function local:interval-hours($bank as element(BankAccount)) as xs:integer {
	let $raw := normalize-space(string(local:param($bank, 'updateIntervalHours')))
	return
		if ($raw castable as xs:integer and xs:integer($raw) gt 0)
		then xs:integer($raw)
		else 24
};

declare function local:history-days($bank as element(BankAccount)) as xs:integer {
	let $raw := normalize-space(string(local:param($bank, 'historyDays')))
	return
		if ($raw castable as xs:integer and xs:integer($raw) gt 0)
		then xs:integer($raw)
		else 14
};

declare function local:last-auto-update($kto as xs:string) as xs:dateTime? {
	let $path := $main:home-data || '/hbci_auto_' || $kto || '_status.dm.xml'
	return
		if (doc-available($path)) then
			let $ts := normalize-space(string(doc($path)/AutoUpdate/@timestamp))
			return if ($ts castable as xs:dateTime) then xs:dateTime($ts) else ()
		else ()
};

declare function local:due($bank as element(BankAccount), $kto as xs:string) as xs:boolean {
	if (not(local:interval-enabled($bank))) then false()
	else
		let $hours := local:interval-hours($bank)
		let $last := local:last-auto-update($kto)
		return
			if (empty($last)) then true()
			else (current-dateTime() - $last) ge xs:dayTimeDuration(concat('PT', $hours, 'H'))
};

declare function local:update-tenant($tenant as xs:string, $year as xs:integer) {
	let $banks := collection($main:home-data || '/' || $tenant || '/' || $year)/BankAccount[BankAccountDetail/OnlineBanking]
	return
		for $bank in $banks
		let $kto := string($bank/@kto)
		return
			if (banking:account-kind($bank) = 'PayPal') then
				<Account kto="{$kto}" skipped="true" reason="paypal-separate"/>
			else if (not(banking:online-enabled($bank))) then
				<Account kto="{$kto}" skipped="true" reason="online-banking-disabled"/>
			else if (not(local:due($bank, $kto))) then
				<Account kto="{$kto}" skipped="true" reason="disabled-or-not-due"/>
			else
				let $days := local:history-days($bank)
				let $from := current-date() - xs:dayTimeDuration(concat('P', $days, 'D'))
				let $till := current-date() - xs:dayTimeDuration('P1D')
				let $result :=
					try {
						banking:updateViaFinTS($main:home-data, $tenant, $kto, $year, $from, $till, true(), 'auto')
					} catch * {
						<error code="{$err:code}">{$err:description}</error>
					}
				let $sca := exists($result[@code='SCA_REQUIRED']) or contains(string($result), 'SCA_REQUIRED')
				let $status-file := 'hbci_auto_' || $kto || '_status.dm.xml'
				let $_ := xmldb:store($main:home-data, $status-file,
					<AutoUpdate timestamp="{current-dateTime()}" tenant="{$tenant}" year="{$year}" kto="{$kto}"
						sca-required="{$sca}" historyDays="{$days}" updateIntervalHours="{local:interval-hours($bank)}">
						{$result}
					</AutoUpdate>
				)
				return
					<Account kto="{$kto}" sca-required="{$sca}" historyDays="{$days}">{$result}</Account>
};

let $year := local:current-year()
let $now := current-dateTime()
return
	if (not(local:is-morning-window())) then
		<result src="banking_auto_update_process.xqy" year="{$year}" timestamp="{$now}" skipped="true" reason="outside-06:00-window"/>
	else
		let $tenants := xmldb:get-child-collections($main:home-data)
		return
			<result src="banking_auto_update_process.xqy" year="{$year}" timestamp="{$now}">
			{
				for $tenant in $tenants
				where doc-available($main:home-data || '/' || $tenant || '/' || $year)
					or xmldb:collection-available($main:home-data || '/' || $tenant || '/' || $year)
				return
					<Tenant id="{$tenant}">{local:update-tenant($tenant, $year)}</Tenant>
			}
			</result>
