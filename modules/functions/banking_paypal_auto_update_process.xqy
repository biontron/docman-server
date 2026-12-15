xquery version "3.1";

(:
	Eigener PayPal-Abruf. Läuft nicht im FinTS-Job und schreibt keine hbci_auto_*-Datei.
	Intervall und Lookback kommen vom Konto (updateIntervalHours, historyDays).
:)

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace banking="http://bintellix.com/docman/banking" at "/db/apps/docman/modules/module_banking.xqm";

declare function local:current-year() as xs:integer {
	xs:integer(format-date(current-date(), '[Y0000]'))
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
	let $path := $main:home-data || '/paypal_auto_' || $kto || '_status.dm.xml'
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
	let $banks := collection($main:home-data || '/' || $tenant || '/' || $year)/BankAccount[banking:account-kind(.) = 'PayPal']
	return
		for $bank in $banks
		let $kto := string($bank/@kto)
		return
			if (not(banking:online-enabled($bank))) then
				<Account kto="{$kto}" skipped="true" reason="paypal-disabled"/>
			else if (not(local:due($bank, $kto))) then
				<Account kto="{$kto}" skipped="true" reason="not-due"/>
			else
				let $days := local:history-days($bank)
				let $from := max((xs:date(concat($year, '-01-01')), current-date() - xs:dayTimeDuration(concat('P', $days, 'D'))))
				let $till := min((xs:date(concat($year, '-12-31')), current-date() - xs:dayTimeDuration('P1D')))
				let $result :=
					if ($from gt $till) then <skipped reason="empty-range"/>
					else
						try { banking:updateViaPayPal($main:home-data, $tenant, $kto, $year, $from, $till, true()) }
						catch * { <error code="{$err:code}">{$err:description}</error> }
				let $status-file := 'paypal_auto_' || $kto || '_status.dm.xml'
				let $_ := xmldb:store($main:home-data, $status-file,
					<AutoUpdate timestamp="{current-dateTime()}" tenant="{$tenant}" year="{$year}" kto="{$kto}" provider="PayPal"
						historyDays="{$days}" updateIntervalHours="{local:interval-hours($bank)}">
						{$result}
					</AutoUpdate>
				)
				return <Account kto="{$kto}" historyDays="{$days}">{$result}</Account>
};

let $year := local:current-year()
let $now := current-dateTime()
let $tenants := xmldb:get-child-collections($main:home-data)
return
	<result src="banking_paypal_auto_update_process.xqy" year="{$year}" timestamp="{$now}">
	{
		for $tenant in $tenants
		where xmldb:collection-available($main:home-data || '/' || $tenant || '/' || $year)
		return <Tenant id="{$tenant}">{local:update-tenant($tenant, $year)}</Tenant>
	}
	</result>
