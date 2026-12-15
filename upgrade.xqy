xquery version "3.1";

(:
This script might be tested at:

/rest/db/apps/docman/upgrade.xqy

/exist-backend/rest/db/apps/docman/upgrade.xqy
:)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace docman = "http://docman.bintellix.com";

declare option output:indent "yes";

let $data-collection := "/db/apps/docman/data/ehuber/2024"

return
<result>
{
	(: add Usage/@row to Usage if not given :)
	for $Accounting in collection($data-collection)/BankAccount/Accountings/Accounting
	where $Accounting/Usages/Usage[not(@row)]
	return
		<Accounting id="{$Accounting/@id}">
			{$Accounting/Usages}
			{$Accounting/Usages/@*}
			{for $Usage at $pos in $Accounting/Usages/Usage[not(@row)]
			 return
				update insert attribute row {$pos} into $Usage 
			}
		</Accounting>
}
{
	(:  add PaymentDetail/@row to PaymentDetail if not given :)
	for $Accounting in collection($data-collection)/BankAccount/Accountings/Accounting
	where $Accounting/PaymentDetails/PaymentDetail[not(@row)]
	return
		<Accounting id="{$Accounting/@id}">
			{$Accounting/PaymentDetails}
			{for $PaymentDetail at $pos in $Accounting/PaymentDetails/PaymentDetail[not(@row)]
			 return
				update insert attribute row {$pos} into $PaymentDetail 
			}
		</Accounting>
}
{
	(: remove @type from Reference fields :)
	for $Accounting in collection($data-collection)/BankAccount/Accountings/Accounting
	where $Accounting/(EndToEndRef|CustomerRef|MandantRef|CreditorID|Primanota)[@type]
	return
		<Accounting id="{$Accounting/@id}">
			{update delete $Accounting/EndToEndRef/@type}
			{update delete $Accounting/CustomerRef/@type}
			{update delete $Accounting/MandantRef/@type}
			{update delete $Accounting/CreditorID/@type}
			{update delete $Accounting/Primanota/@type}
		</Accounting>
}
{
	for $Accounting in collection($data-collection)/BankAccount/Accountings/Accounting
	where $Accounting/Usages or $Accounting/PaymentDetails
	return
		<Accounting id="{$Accounting/@id}">
			{
				let $Usage := 
					<Usage>
					{
						for $Usage at $pos in $Accounting/Usages/Usage
						order by $Usage/@row
						return
							$Usage/text()
					}
					</Usage>
				return
					update replace $Accounting/Usages with $Usage
			}
			{
				let $PaymentDetail := <PaymentDetail>
					{
						for $PaymentDetail in $Accounting/PaymentDetails/PaymentDetail
						order by $PaymentDetail/@row
						return
							$PaymentDetail/text()
					}
					</PaymentDetail>
				return 
					update replace $Accounting/PaymentDetails with $PaymentDetail
			}
		</Accounting>
}	

</result>
(:

<result>
{
	let $bank-accounts := doc($data-collection || "/bank-account_Kasse.dm.xml")
	for $item in $bank-accounts/BankAccount/Accountings/Accounting[not(@budgetCategory)]
	return
		<a id="{string($item/@id)}">
			<aa>{update insert attribute budgetCategory {} into $item}</aa>
		</a>
}
{
	let $bank-accounts := doc($data-collection || "/bank-account_Mastercard.dm.xml")
	for $item in $bank-accounts/BankAccount/Accountings/Accounting[not(@budgetCategory)]
	return
		<a id="{string($item/@id)}">
			<aa>{update insert attribute budgetCategory {} into $item}</aa>
		</a>
}
{
	let $bank-accounts := doc($data-collection || "/bank-account_Keditkarte.dm.xml")
	for $item in $bank-accounts/BankAccount/Accountings/Accounting[not(@budgetCategory)]
	return
		<a id="{string($item/@id)}">
			<aa>{update insert attribute budgetCategory {} into $item}</aa>
		</a>
}
{
	let $bank-accounts := doc($data-collection || "/bank-account_Paypal.dm.xml")
	for $item in $bank-accounts/BankAccount/Accountings/Accounting[not(@budgetCategory)]
	return
		<a id="{string($item/@id)}">
			<aa>{update insert attribute budgetCategory {} into $item}</aa>
		</a>
}
</result>
:)


(: count(collection($data-collection)//Accountings/Accounting[position() le $pos]/ValueDate[text()=$item/ValueDate/text()]) :)
(: update value $item with $item/@id/data() :)
(: update delete $document/xyz :)
(: update insert attribute budgetCategory {} into $accounting :)
(: update insert budgetCategory {$accounting/@id/data()} preceding $accounting :)
(: update value $item with replace($item, '/binders/2019/', '/2019/binders/') :)
(: update insert <PeriodicPayments/> following $account/ProcessTemplates :)
(: update insert <PeriodicPayments/> preceding $account/ProcessTemplates :)
