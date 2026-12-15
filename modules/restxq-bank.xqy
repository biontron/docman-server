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

(: /rest/db/apps/docman/modules/restxq-bank.xqy :)
(: Registrierung über /rest/db/apps/docman/initialize.xqy :)
xquery version "3.1";

module namespace dmbank="http://exist-db.org/apps/restxq/docman-bank";

import module namespace main="http://bintellix.com/docman/main" at "/db/apps/docman/modules/module_main.xqm";
import module namespace banking="http://bintellix.com/docman/banking" at "/db/apps/docman/modules/module_banking.xqm";
import module namespace user="http://bintellix.com/docman/user" at "/db/apps/docman/modules/module_user.xqm";
import module namespace match="http://bintellix.com/docman/match" at "/db/apps/docman/modules/module_match.xqm";

declare namespace rest="http://exquery.org/ns/restxq";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace http="http://expath.org/ns/http-client";
declare namespace rerr= "http://exquery.org/ns/restxq/error";

declare function local:bankAccountAsJson($node as node(), $pos as xs:integer) {
    map {
        "id": $node/@id/data(),
        "origin": $node/@origin/data(),
        "saldoTimestamp": substring($node/@saldoTimestamp/data(),1,19),
        "saldoAmount": xs:decimal($node/@saldoAmount/data()),
        "isStorno": xs:boolean($node/@isStorno/data()),
        "isSepa": xs:boolean($node/@isSepa/data()),
        "isCamt": xs:boolean($node/@isCamt/data()),
        "budgetCategory": $node/@budgetCategory/data(),
        "SalesType": map {
            "key": $node/SalesType/@key/data(),
            "#text": $node/SalesType/text()
        },
        "BookingDate": substring($node/BookingDate/data(),1,10),
        "ValueDate": substring($node/ValueDate/data(),1,10),
        "Recipient": $node/Recipient/text(),
        "DivergentRecepient": (
            if ($node/DivergentRecepient) then
                map {
                    "type": $node/DivergentRecepient/@type/data(),
                    "#text": $node/DivergentRecepient/text()
                }
            else 
                ()
        ),
        "PaymentDetail": $node/PaymentDetail/text(),
        "Usage": $node/Usage/text(),
        "Additional": $node/Additional/text(),
        "booked": string($node/@booked),
        "bookedAmount": string($node/@booked-amount),
        "IBAN":  $node/IBAN/text(),
        "BIC":  $node/BIC/text(),
        "MandantRef": $node/MandantRef/text(),
        "CustomerRef": $node/CustomerRef/text(),
        "EndToEndRef": $node/EndToEndRef/text(),
        "CreditorID": $node/CreditorID/text(),
        "Primanota": $node/Primanota/text(),
        "Amount": map {
            "type": $node/Amount/@type/data(),
            "value": xs:decimal($node/Amount/text())
        },
        "OriginalAmount": $node/OriginalAmount/text(),
        "CurrencyUnit": $node/CurrencyUnit/text(),
        "ExternalCosts": $node/ExternalCosts/text()
    }

(:
    map {
        "id": $node/id/data(),
        "definition": (
            map {
                "baseType": $node/definition/baseType/string(),
                "subType": $node/definition/subType/string(),
                "category": $node/definition/category/string(),
                "name": $node/definition/name/string(),
                "label": $node/definition/label/string(),
                "description": $node/definition/description/string()
            }
        ),
        "ownerIdRef": (
            if (exists($node/ownerIdRef/text())) then
                $node/ownerIdRef/string()
            else 
                ()
        ),
        "connectors": (
            if (exists($node/connectors/connector)) then
                array {
                    for $link in $node/connectors/connector
                        return
                            map {
                                "id": $link/id/string(),
                                "operationModus": $link/operationModus/string(),
                                "name": $link/name/string(),
                                "label": $link/label/string(),
                                "protocol": $link/protocol/string(),
                                "status": $link/activity/string()
                            }
                }
            else
                array {}
        ),
                "attachments": (
            array {}
        ),
        "properties": map {
            "responsibles": (
                if (exists($node/properties/responsibles/node())) then 
                    array {
                        for $item in $node/properties/responsibles/responsible
                        return
                            map {
                                "givenName": $item/givenName/string(),
                                "familyName": $item/familyName/string(),
                                "email": $item/email/string(),
                                "phone": $item/phone/string()
                            }
                    }
                else 
                    array {}
            ),
            "notations": (
                if (exists($node/properties/notations/notation)) then
                    array {
                        for $link in $node/properties/notations/notation
                            return
                                map {
                                    "note": $link/note/string(),
                                    "user": $link/user/string(),
                                    "timestamp": $link/timestamp/string()
                                }
                    }
                else
                    array {}
            ),
            "style": (
                map {
                    "bgColor": $node/properties/style/bgColor/string(),
                    "graph": map {
                        "layout": $node/properties/style/graph/layout/string()
                    }
                }
            )
        }
    }
:)
};

declare function local:bankBalancesAsJson($node as node(), $pos as xs:integer) {
    map {
        "date": substring($node/@date/data(),1,10),
        "day": xs:integer($node/@day/data()),
        "amount": xs:double($node/@amount/data()),
        "saldo": xs:double($node/@saldo/data()),
        "Transactions": (
            if (exists($node/Transaction)) then
                array {
                    for $item in $node/Transaction
                    return
                        map {
                            "id": $item/@id/data(),
                            "amount": xs:double($item/@amount/data()),
                            "paymentDetail": $item/@paymentDetail/data(),
                            "Bookings": $item/Bookings/text()
                        }
                }
            else 
                []
        )
    }
};

(:
GET http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks
GET /api/(xml|json)/tenants/test/years/2000/banks
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")

function dmbank:listBankAccountsXML($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	banking:listBankAccounts($main:home-data, $tenant, $year)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")	

function dmbank:listBankAccountsJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	banking:listBankAccounts($main:home-data, $tenant, $year)
};

(:
POST /api/xml/tenants/{t}/years/{y}/banks
Body: <BankAccount kto="..."><BankAccountDetail>...</BankAccountDetail></BankAccount>
:)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %output:media-type("text/xml")
    %output:method("xml")
function dmbank:createBankAccountXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	try {
		(: request:get-header() ist in RESTXQ leer; Token steht in den Header-Parametern. :)
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		let $_ := user:requirePermission($main:home-data, $tenant, 'year_settings', (), 'ADD', $credentials)
		return banking:createBankAccount($main:home-data, $tenant, $year, $body)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Bank create failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
DELETE /api/xml/tenants/{t}/years/{y}/banks/{kto}
:)
declare
    %rest:DELETE
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %output:media-type("text/xml")
    %output:method("xml")
function dmbank:deleteBankAccountXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*) {
	try {
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		let $_ := user:requirePermission($main:home-data, $tenant, 'bankdetails', $bank-account, 'DELETE', $credentials)
		return banking:deleteBankAccount($main:home-data, $tenant, $year, $bank-account)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Bank delete failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};


declare function local:bankAccountings($tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	let $bankAccount := banking:getBankAccount($main:home-data, $tenant, $bank-account, $year)
	return
		if ($bankAccount/Accountings) then
			$bankAccount/Accountings
		else
			<Accountings/>
};

(:
GET http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks/12345678
GET /api/(xml|json)/tenants/test/years/2000/12345678
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")

function dmbank:listBankDetailXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	local:bankAccountings($tenant, $year, $bank-account)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")

function dmbank:listBankDetailJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	local:bankAccountings($tenant, $year, $bank-account)
};


(:
GET http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks/12345678/detail
GET /api/(xml|json)/tenants/test/years/2000/12345678/detail
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/detail")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")

function dmbank:listBankAccountDetailXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	banking:getBankAccountDetail ($main:home-data, $tenant, $bank-account, $year)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/detail")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")

function dmbank:listBankAccountDetailJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	banking:getBankAccountDetail ($main:home-data, $tenant, $bank-account, $year)
};


(: 
PUT	http://localhost:8080/exist/restxq/docman/test/2000/banks/12345678/detail
PUT /api/(xml|json)/tenants/test/years/2000/12345678/detail
:)
declare
    %rest:PUT("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/detail")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")     

function dmbank:putBankAccountDetail($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
    try {
		(: request:get-header() ist in RESTXQ leer; Token steht in den Header-Parametern. :)
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		let $_ := user:requirePermission($main:home-data, $tenant, 'bankdetails', $bank-account, 'CHANGE', $credentials)
		return banking:storeBankAccount($main:home-data, $tenant, $year, $bank-account, $body)
	}
	catch * {
		<rest:response>
			<http:response status="400" message="Invalid syntax for data">
				<http:header name="Content-Language" value="en"/>
				<http:header name="Content-Type" value="text/html; charset=utf-8"/>
			</http:response>
		</rest:response>
		,
		<error>{$err:code, $err:value, $err:description, " module: ", $err:module, "(", $err:line-number, ",", $err:column-number, ")"}</error>
	}
}; 


(:
GET http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks/12345678/accountings
GET /api/(xml|json)/tenants/test/years/2000/12345678/accountings
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("text/xml")
    %output:method("xml")

function dmbank:listAccountingsXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	banking:listAccountings($main:home-data, $tenant, $bank-account, $year)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")

function dmbank:listAccountingsJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	dmbank:listAccountingsXML($user, $tenant, $year, $bank-account)
};


(:
GET /api/xml/tenants/{tenant}/years/{year}/banks/{kto}/accountings/{PAY-id}.pdf
GET /exist/restxq/docman/xml/tenants/{tenant}/years/{year}/banks/{kto}/accountings/{PAY-id}.pdf
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}.pdf")
    %rest:query-param("user", "{$user}", "Guest")

function dmbank:getAccountingPdf(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$bank-account as xs:string,
	$accounting-id as xs:string
) {
	try {
		let $found := banking:getAccountingById($main:home-data, $tenant, $bank-account, $year, $accounting-id)
		return
			if (exists($found/self::error) or exists($found/error)) then
				(
					<rest:response>
						<http:response status="404" message="Accounting not found">
							<http:header name="Content-Language" value="en"/>
							<http:header name="Content-Type" value="text/xml; charset=utf-8"/>
						</http:response>
					</rest:response>
					,
					$found
				)
			else
				let $pdf := banking:getAccountingByIdAsPDF(
					$main:home-data,
					$main:home-web-gui,
					$tenant,
					$bank-account,
					$year,
					$accounting-id
				)
				return
					if ($pdf instance of xs:base64Binary) then
						(
							<rest:response>
								<output:serialization-parameters>
									<output:method value="binary"/>
									<output:media-type value="application/pdf"/>
								</output:serialization-parameters>
								<http:response status="200">
									<http:header name="Content-Type" value="application/pdf"/>
									<http:header name="Content-Disposition" value="inline; filename=&quot;{$accounting-id}.pdf&quot;"/>
								</http:response>
							</rest:response>
							,
							$pdf
						)
					else
						(
							<rest:response>
								<http:response status="400" message="PDF generation failed">
									<http:header name="Content-Language" value="en"/>
									<http:header name="Content-Type" value="text/xml; charset=utf-8"/>
								</http:response>
							</rest:response>
							,
							if ($pdf instance of element()) then $pdf
							else <error>PDF generation returned unexpected type</error>
						)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="PDF generation failed">
					<http:header name="Content-Language" value="en"/>
					<http:header name="Content-Type" value="text/xml; charset=utf-8"/>
				</http:response>
			</rest:response>
			,
			<error>{$err:code, $err:value, $err:description, " module: ", $err:module, "(", $err:line-number, ",", $err:column-number, ")"}</error>
		)
	}
};


(: 
PUT	http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks/12345678/accountings
PUT /api/(xml|json)/tenants/test/years/200012345678/accountings
:)
declare
    %rest:PUT("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings")

    %rest:query-param("user", "{$user}", "Guest")

function dmbank:putAccountings($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $body) {
    try {
		let $_ := user:requirePermission($main:home-data, $tenant, 'bankmovements', $bank-account, 'CHANGE')
		(: Schmale Kategorie-Zuordnung: <BudgetCategory id="CAT" accounting="PAY…"/> :)
		let $category :=
			if ($body/self::BudgetCategory) then $body
			else if ($body/BudgetCategory) then $body/BudgetCategory
			else ()
		return
			if (exists($category) and normalize-space(string($category/@accounting)) != '') then
				banking:setAccountingBudgetCategory(
					$main:home-data,
					$tenant,
					$year,
					$bank-account,
					normalize-space(string($category/@accounting)),
					string($category/@id)
				)
			else
				banking:storeBankAccount($main:home-data, $tenant, $year, $bank-account, $body)
	}
	catch * {
		<rest:response>
			<http:response status="400" message="Invalid syntax for data">
				<http:header name="Content-Language" value="en"/>
				<http:header name="Content-Type" value="text/html; charset=utf-8"/>
			</http:response>
		</rest:response>
		,
		<error>{$err:code, $err:value, $err:description, " module: ", $err:module, "(", $err:line-number, ",", $err:column-number, ")"}</error>
	}
};

(:
PUT /api/xml/tenants/{t}/years/{y}/banks/{kto}/budget-category
Body: <BudgetCategory id="CAT" accounting="PAY…"/>  (leere id = Attribut leeren)
:)
declare
    %rest:PUT("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/budget-category")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %output:media-type("text/xml")
    %output:method("xml")

function dmbank:putAccountingBudgetCategory(
	$user as xs:string*,
	$tenant as xs:string,
	$year as xs:integer,
	$bank-account as xs:string,
	$body
) {
	try {
		let $category :=
			if ($body/self::BudgetCategory) then $body
			else if ($body/BudgetCategory) then $body/BudgetCategory
			else ()
		let $accounting-id :=
			if (exists($category)) then normalize-space(string($category/@accounting))
			else ""
		let $category-id :=
			if (exists($category)) then string($category/@id)
			else normalize-space(string($body))
		return
			if ($accounting-id = '') then
				error(xs:QName('docman:AccountingMissing'), 'BudgetCategory/@accounting is required.')
			else
				banking:setAccountingBudgetCategory($main:home-data, $tenant, $year, $bank-account, $accounting-id, $category-id)
	}
	catch * {
		<rest:response>
			<http:response status="400" message="Invalid budget category update">
				<http:header name="Content-Language" value="en"/>
				<http:header name="Content-Type" value="text/xml; charset=utf-8"/>
			</http:response>
		</rest:response>
		,
		<error>{$err:code, $err:value, $err:description, " module: ", $err:module, "(", $err:line-number, ",", $err:column-number, ")"}</error>
	}
};

(: 
GET	http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks/12345678/balancelist
GET /api/(xml|json)/tenants/test/years/0/banks/234/balancelist  - for a summary of all bank accounts
GET /api/(xml|json)/tenants/test/years/200012345678/banks/234/balancelist
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/balancelist")
    %rest:query-param("user", "{$user}", "Guest")

function dmbank:getAccountBalanceListXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
    banking:getAccountBalanceList($main:home-data, $tenant, $year, $bank-account)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/balancelist")
    %rest:query-param("user", "{$user}", "Guest")
    %output:media-type("application/json")
    %output:method("json")

function dmbank:getAccountBalanceListJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	dmbank:getAccountBalanceListXML($user, $tenant, $year, $bank-account)
};


(:
Update Bank transactions via HBCI/FinTS online-banking

GET	http://localhost:8080/exist/restxq/docman/tenants/test/years/2000/banks/12345678/onlineupdate ?from=2000-01-01&till=2000-12-31&import=yes
GET /api/(xml|json)/tenants/test/years/0/banks/234/onlineupdate  - for a summary of all bank accounts
GET /api/(xml|json)/tenants/test/years/200012345678/banks/234/onlineupdate
:)

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/onlineupdate")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("from", "{$from-input}", "")
    %rest:query-param("till", "{$till-input}", "")
    %rest:query-param("import", "{$import}", "no")
    %rest:query-param("phase", "{$phase}", "all")
    %output:method("json")

function dmbank:updateViaFinTSJson($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $from-input, $till-input, $import, $phase)
{
    let $min-date := xs:date(concat($year, '-01-01'))
    let $max-date := xs:date(concat($year, '-12-31'))

    let $bank-doc := (collection($main:home-data || '/' || $tenant || '/' || $year)/BankAccount[@kto = $bank-account])[1]
    let $history-raw := normalize-space(string($bank-doc/BankAccountDetail/OnlineBanking/Parameters/Parameter[@name = 'historyDays']))
    (: Interactive HTTP-Update: max. 90 Tage — größere Fenster (180/790) laufen in Proxy-Timeouts. :)
    let $history-wanted :=
        if ($history-raw castable as xs:integer and xs:integer($history-raw) gt 0)
        then xs:integer($history-raw)
        else 90
    let $paypal := banking:account-kind($bank-doc) = 'PayPal'
    let $history-days := if ($paypal or $history-wanted le 90) then $history-wanted else 90
    let $history-capped := not($paypal) and $history-wanted gt 90

    let $till-raw := if ($till-input = "") then format-date(current-dateTime()-xs:dayTimeDuration('P1D'), '[Y0000]-[M00]-[D00]') else $till-input
    let $till := min(($max-date, xs:date($till-raw)))
    (: from: bei leerem Input vom Till rückwärts (nicht von „heute“), Jahr-Grenzen beachten. :)
    let $from-raw :=
        if ($from-input = "") then
            format-date($till - xs:dayTimeDuration(concat('P', $history-days, 'D')), '[Y0000]-[M00]-[D00]')
        else
            $from-input
    let $from := max(($min-date, xs:date($from-raw)))

    return
        if (string($year) != substring(string($from), 1, 4) or string($year) != substring(string($till), 1, 4)) then
            <result src="updateviafints">
                <error>The provided dates must be within the current year "{$year}". Given dates are from={$from} and till={$till}</error>
            </result>
        else if ($from gt $till) then
            <result src="updateviafints">
                <error>Ungueltiger Zeitraum: from={$from} liegt nach till={$till}.</error>
            </result>
        else
            try {
                let $phase-eff := if ($phase = ('start', 'status', 'all')) then $phase else 'all'
                let $bank-statement :=
                    if ($paypal) then banking:updateViaPayPal($main:home-data, $tenant, $bank-account, $year, $from, $till, $import='yes')
                    else banking:updateViaFinTS($main:home-data, $tenant, $bank-account, $year, $from, $till, $import='yes', 'interactive', $phase-eff)
                return
                    <result src="{if ($paypal) then 'updateviapaypal' else 'updateviafints'}">
                        <Parameter>
                            <From>{$from}</From>
                            <Till>{$till}</Till>
                            <HistoryDays>{$history-days}</HistoryDays>
                            {
                                if ($history-capped) then
                                    <HistoryDaysCapped from="{$history-wanted}" to="{$history-days}" reason="interactive-max-90"/>
                                else ()
                            }
                            <BankAccount>{$bank-account}</BankAccount>
                        </Parameter>
                        {if ($paypal) then <PayPal>{$bank-statement}</PayPal> else <FinTS>{$bank-statement}</FinTS>}
                    </result>
            } catch * {
                <result src="updateviafints">
                    <error code="{$err:code}">{$err:description}</error>
                </result>
            }
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/onlineupdate")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("from", "{$from-input}", "")
    %rest:query-param("till", "{$till-input}", "")
    %rest:query-param("import", "{$import}", "no")
    %rest:query-param("phase", "{$phase}", "all")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:updateViaFinTSXml($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $from-input, $till-input, $import, $phase) {
	dmbank:updateViaFinTSJson($user, $tenant, $year, $bank-account, $from-input, $till-input, $import, $phase)
};

(:
Jamaica/Jameica Hibiscus (Willuhn) XML-Export als Kontobewegungen.
POST /docman/xml/tenants/{tenant}/years/{year}/banks/{kto}/hibiscus?from=&till=&import=yes|no&hibiscus-account=
Vorhandene Bewegungen werden nicht überschrieben.
:)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/hibiscus")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("from", "{$from-input}", "")
    %rest:query-param("till", "{$till-input}", "")
    %rest:query-param("import", "{$import}", "no")
    %rest:query-param("hibiscus-account", "{$hibiscus-account}", "")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:consumes("application/octet-stream")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:importHibiscusXml($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $from-input, $till-input, $import, $hibiscus-account, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	try {
		(: request:get-header() ist in RESTXQ leer; Token steht in den Header-Parametern. :)
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		let $_ := user:requirePermission($main:home-data, $tenant, 'bankmovements', $bank-account, 'CHANGE', $credentials)
		let $min-date := xs:date(concat($year, '-01-01'))
		let $max-date := xs:date(concat($year, '-12-31'))
		let $from := if ($from-input castable as xs:date) then max(($min-date, xs:date($from-input))) else $min-date
		let $till := if ($till-input castable as xs:date) then min(($max-date, xs:date($till-input))) else $max-date
		return
			if ($from gt $till) then
				<HibiscusImport>
					<error code="PERIOD">Der Zeitraum muss im Jahr {$year} liegen.</error>
				</HibiscusImport>
			else
				banking:importHibiscus(
					$main:home-data,
					$tenant,
					$body,
					$from,
					$till,
					$hibiscus-account,
					$bank-account,
					$import = 'yes'
				)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="Hibiscus import failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
PayPal-Aktivitäts-CSV. Herkunft der Zeilen bleibt PayPal.
POST /docman/xml/tenants/{tenant}/years/{year}/banks/{kto}/paypalcsv?from=&till=&import=yes|no
:)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/paypalcsv")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("from", "{$from-input}", "")
    %rest:query-param("till", "{$till-input}", "")
    %rest:query-param("import", "{$import}", "no")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %rest:consumes("text/csv")
    %rest:consumes("text/plain")
    %rest:consumes("application/octet-stream")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:importPayPalCsvXml($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $from-input, $till-input, $import, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	try {
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		let $_ := user:requirePermission($main:home-data, $tenant, 'bankmovements', $bank-account, 'CHANGE', $credentials)
		let $min-date := xs:date(concat($year, '-01-01'))
		let $max-date := xs:date(concat($year, '-12-31'))
		let $from := if ($from-input castable as xs:date) then max(($min-date, xs:date($from-input))) else $min-date
		let $till := if ($till-input castable as xs:date) then min(($max-date, xs:date($till-input))) else $max-date
		return
			if ($from gt $till) then
				<PayPalCsvImport>
					<error code="PERIOD">Der Zeitraum muss im Jahr {$year} liegen.</error>
				</PayPalCsvImport>
			else
				banking:importPayPalCsv(
					$main:home-data,
					$tenant,
					$body,
					$from,
					$till,
					$bank-account,
					$import = 'yes'
				)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="PayPal CSV import failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(:
MT940/STA-Datei. Dieselbe Lückenregel wie Hibiscus.
POST /docman/xml/tenants/{tenant}/years/{year}/banks/{kto}/mt940?from=&till=&import=yes|no
:)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/mt940")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("from", "{$from-input}", "")
    %rest:query-param("till", "{$till-input}", "")
    %rest:query-param("import", "{$import}", "no")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %rest:consumes("text/plain")
    %rest:consumes("application/octet-stream")
    %rest:consumes("text/xml")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:importMt940Xml($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $from-input, $till-input, $import, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	try {
		let $credentials := ($authorization, $docman-token, $docman-bearer)
		let $_ := user:requirePermission($main:home-data, $tenant, 'bankmovements', $bank-account, 'CHANGE', $credentials)
		let $min-date := xs:date(concat($year, '-01-01'))
		let $max-date := xs:date(concat($year, '-12-31'))
		let $from := if ($from-input castable as xs:date) then max(($min-date, xs:date($from-input))) else $min-date
		let $till := if ($till-input castable as xs:date) then min(($max-date, xs:date($till-input))) else $max-date
		return
			if ($from gt $till) then
				<Mt940Import>
					<error code="PERIOD">Der Zeitraum muss im Jahr {$year} liegen.</error>
				</Mt940Import>
			else
				banking:importMt940(
					$main:home-data,
					$tenant,
					$body,
					$from,
					$till,
					$bank-account,
					$import = 'yes'
				)
	}
	catch * {
		(
			<rest:response>
				<http:response status="400" message="MT940 import failed"/>
			</rest:response>
			,
			<error>{$err:code, $err:description}</error>
		)
	}
};

(: FinTS connection probe / setup wizard :)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/fintsprobe")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:consumes("application/octet-stream")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:fintsProbeXml($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $body) {
	(: PIN/AuthType unverändert aus Request (CDATA/Text); kein Entity-Unescape nötig. :)
	let $parsed :=
		try {
			if ($body instance of document-node()) then $body
			else if ($body instance of element()) then $body
			else parse-xml(string($body))
		} catch * { () }
	let $pin :=
		if (exists($parsed)) then normalize-space(string(($parsed//PIN)[1]))
		else ""
	let $auth-type :=
		if (exists($parsed)) then normalize-space(string(($parsed//AuthType)[1]))
		else ""
	return banking:fints-probe($main:home-data, $tenant, $bank-account, $year, $pin, $auth-type)
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/fintsprobe")
    %rest:query-param("user", "{$user}", "Guest")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:fintsProbeXmlGet($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string) {
	banking:fints-probe($main:home-data, $tenant, $bank-account, $year, ())
};

(: PayPal-Verbindung: Token und ein kurzer Zeitraum, ohne HBCI. :)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/paypalprobe")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %output:method("xml")
    %output:media-type("text/xml")
function dmbank:paypalProbeXml($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $body) {
	let $parsed :=
		try {
			if ($body instance of document-node()) then $body
			else if ($body instance of element()) then $body
			else parse-xml(string($body))
		} catch * { () }
	let $client := if (exists($parsed)) then normalize-space(string(($parsed//ClientID)[1])) else ""
	let $secret := if (exists($parsed)) then normalize-space(string(($parsed//Secret)[1])) else ""
	let $environment := if (exists($parsed)) then normalize-space(string(($parsed//Environment)[1])) else ""
	return banking:paypal-probe($main:home-data, $tenant, $bank-account, $year, $client, $secret, $environment)
};

declare
    %rest:PUT("{$body}")
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/detail")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:header-param("Authorization", "{$authorization}", "")
    %rest:header-param("X-Docman-Token", "{$docman-token}", "")
    %rest:header-param("X-Docman-Bearer", "{$docman-bearer}", "")
    %rest:consumes("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:putBankAccountDetailJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $authorization as xs:string*, $docman-token as xs:string*, $docman-bearer as xs:string*, $body) {
	dmbank:putBankAccountDetail($user, $tenant, $year, $bank-account, $authorization, $docman-token, $docman-bearer, $body)
};

declare
    %rest:PUT("{$body}")
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:putAccountingsJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $body) {
	dmbank:putAccountings($user, $tenant, $year, $bank-account, $body)
};

declare function local:match-days($value, $default as xs:integer) as xs:integer {
	let $text := normalize-space(string($value))
	return if ($text castable as xs:integer) then abs(xs:integer($text)) else $default
};

declare function local:match-money($value, $default as xs:decimal) as xs:decimal {
	let $text := translate(normalize-space(string($value)), ',', '.')
	return if ($text castable as xs:decimal) then abs(xs:decimal($text)) else $default
};

(: Ausgangspunkt ist die Kontobewegung. :)
declare function local:movement-suggestions($tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance) {
	match:suggestions($main:home-data, $tenant, $year, $bank-account, $accounting-id, (), local:match-days($days-before, 14), local:match-days($days-after, 21), local:match-money($tolerance, 0.01))
};

declare function local:movement-apply($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance) {
	match:apply($main:home-data, $tenant, $year, $bank-account, $accounting-id, local:match-days($days-before, 14), local:match-days($days-after, 21), local:match-money($tolerance, 0.01), string(($user, 'Guest')[1]))
};

(:
GET/POST /api/(xml|json)/tenants/{t}/years/{y}/banks/{kto}/accountings/{PAY}/suggestions
Ausgangspunkt ist die Kontobewegung. POST schreibt nur Gruppen mit auto=true.
Der Vorgangspfad payment-suggestions gehört nach restxq-document.xqy.
:)
declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/suggestions")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("days-before", "{$days-before}", "")
    %rest:query-param("days-after", "{$days-after}", "")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:produces("application/xml")
    %rest:produces("text/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:suggestionsXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance) {
	local:movement-suggestions($tenant, $year, $bank-account, $accounting-id, $days-before, $days-after, $tolerance)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/suggestions")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("days-before", "{$days-before}", "")
    %rest:query-param("days-after", "{$days-after}", "")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:suggestionsJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance) {
	local:movement-suggestions($tenant, $year, $bank-account, $accounting-id, $days-before, $days-after, $tolerance)
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/suggestions")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("days-before", "{$days-before}", "")
    %rest:query-param("days-after", "{$days-after}", "")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:applySuggestionsXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance, $body) {
	local:movement-apply($user, $tenant, $year, $bank-account, $accounting-id, $days-before, $days-after, $tolerance)
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/suggestions")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("days-before", "{$days-before}", "")
    %rest:query-param("days-after", "{$days-after}", "")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:consumes("application/json")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:applySuggestionsJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance, $body) {
	local:movement-apply($user, $tenant, $year, $bank-account, $accounting-id, $days-before, $days-after, $tolerance)
};

declare function local:match-body($body) as element() {
	if ($body instance of element()) then $body else $body/*[1]
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/match-check")
    %rest:query-param("days-before", "{$days-before}", "")
    %rest:query-param("days-after", "{$days-after}", "")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchCheckXML($tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance, $body) {
	match:check($main:home-data, $tenant, $year, $accounting-id, local:match-days($days-before, 14), local:match-days($days-after, 21), local:match-money($tolerance, 0.01), local:match-body($body))
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/match-check")
    %rest:query-param("days-before", "{$days-before}", "")
    %rest:query-param("days-after", "{$days-after}", "")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:consumes("application/json")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:matchCheckJSON($tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $days-before, $days-after, $tolerance, $body) {
	match:check($main:home-data, $tenant, $year, $accounting-id, local:match-days($days-before, 14), local:match-days($days-after, 21), local:match-money($tolerance, 0.01), local:match-body($body))
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/match-commit")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchCommitXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $tolerance, $body) {
	match:commit($main:home-data, $tenant, $year, $accounting-id, local:match-money($tolerance, 0.01), string(($user, 'Guest')[1]), local:match-body($body))
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/match-commit")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:query-param("tolerance", "{$tolerance}", "")
    %rest:consumes("application/json")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:matchCommitJSON($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $tolerance, $body) {
	match:commit($main:home-data, $tenant, $year, $accounting-id, local:match-money($tolerance, 0.01), string(($user, 'Guest')[1]), local:match-body($body))
};

(: Rumpf: <Reject process="PRO…" undo="false"/> :)
declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/match-reject")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchRejectXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $body) {
	match:reject($main:home-data, $tenant, $year, $accounting-id, local:match-body($body), string(($user, 'Guest')[1]))
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/banks/{$bank-account}/accountings/{$accounting-id}/match-invite")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchInviteXML($user as xs:string*, $tenant as xs:string, $year as xs:integer, $bank-account as xs:string, $accounting-id as xs:string, $body) {
	match:invite($main:home-data, $tenant, $year, string(($user, 'Guest')[1]), local:match-body($body))
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/accounts/{$kto}/payment-pattern")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:patternPreviewXML($tenant as xs:string, $year as xs:integer, $kto as xs:string) {
	match:pattern-preview($main:home-data, $tenant, $year, $kto)
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/accounts/{$kto}/payment-pattern")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:patternSaveXML($tenant as xs:string, $year as xs:integer, $kto as xs:string, $body) {
	match:save-pattern($main:home-data, $tenant, $year, $kto, local:match-body($body))
};

declare function local:settings-node($body) as element() {
	if ($body instance of element(Opt)) then $body
	else if ($body instance of element() and exists($body/Opt)) then $body/Opt
	else if ($body instance of element()) then $body
	else if ($body instance of map(*)) then
		<Opt perfect-before="{string(map:get($body, 'perfect-before'))}" perfect-after="{string(map:get($body, 'perfect-after'))}" potential-before="{string(map:get($body, 'potential-before'))}" potential-after="{string(map:get($body, 'potential-after'))}" rounding="{string(map:get($body, 'rounding'))}" tolerance="{string(map:get($body, 'tolerance'))}" dunning="{string(map:get($body, 'dunning'))}" skonto="{string(map:get($body, 'skonto'))}" neighbor="{string(map:get($body, 'neighbor'))}"/>
	else <Opt/>
};

declare function local:bank-list($banks) as xs:string* {
	for $bank in tokenize(string-join($banks, ','), ',')
	let $id := normalize-space($bank)
	where $id != ''
	return $id
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/matching-settings")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchingSettingsXML($tenant as xs:string, $year as xs:integer) {
	match:settings($main:home-data, $tenant, $year)
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/matching-settings")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:matchingSettingsJSON($tenant as xs:string, $year as xs:integer) {
	match:settings($main:home-data, $tenant, $year)
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/matching-settings")
    %rest:consumes("application/xml")
    %rest:consumes("text/xml")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:saveMatchingSettingsXML($tenant as xs:string, $year as xs:integer, $body) {
	match:save-settings($main:home-data, $tenant, $year, local:settings-node($body))
};

declare
    %rest:POST("{$body}")
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/matching-settings")
    %rest:consumes("application/json")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:saveMatchingSettingsJSON($tenant as xs:string, $year as xs:integer, $body) {
	match:save-settings($main:home-data, $tenant, $year, local:settings-node($body))
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/interval-findings")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:intervalFindingsXML($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	match:interval-findings($main:home-data, $tenant, $year)
};

declare
    %rest:POST
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/matchings/apply")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchingsApplyXML($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	match:apply-all($main:home-data, $tenant, $year, string(($user, 'Guest')[1]))
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/matchings/quality")
    %rest:query-param("user", "{$user}", "Guest")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchingsQualityXML($user as xs:string*, $tenant as xs:string, $year as xs:integer) {
	match:quality($main:home-data, $tenant, $year)
};

declare
    %rest:GET
    %rest:path("/docman/xml/tenants/{$tenant}/years/{$year}/matchings")
    %rest:query-param("side", "{$side}", "payment")
    %rest:query-param("banks", "{$banks}", "")
    %rest:produces("application/xml")
    %output:method("xml")
    %output:media-type("application/xml")
function dmbank:matchingsXML($tenant as xs:string, $year as xs:integer, $side as xs:string*, $banks as xs:string*) {
	match:stack($main:home-data, $tenant, $year, string(($side, 'payment')[1]), local:bank-list($banks))
};

declare
    %rest:GET
    %rest:path("/docman/json/tenants/{$tenant}/years/{$year}/matchings")
    %rest:query-param("side", "{$side}", "payment")
    %rest:query-param("banks", "{$banks}", "")
    %rest:produces("application/json")
    %output:method("json")
    %output:media-type("application/json")
function dmbank:matchingsJSON($tenant as xs:string, $year as xs:integer, $side as xs:string*, $banks as xs:string*) {
	match:stack($main:home-data, $tenant, $year, string(($side, 'payment')[1]), local:bank-list($banks))
};

