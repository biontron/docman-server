xquery version "3.1";

(:
This script might be tested at:

/rest/db/apps/docman/initialize.xqy
:)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace docman = "http://docman.bintellix.com";

declare option output:indent "yes";

declare function local:list-collections($Collection as xs:string) as xs:string* {

    for $child in xmldb:get-child-collections($Collection)
    let $childCollection := concat($Collection, '/', $child)
    return
	if (xmldb:collection-available($childCollection)) then
        	(local:list-collections($childCollection), $childCollection)
	else
		"Error: Collection " || $childCollection || " is listed but does not exist."
};


declare function local:upgradeInvoice($document) {

		<Process id="{$document/@id}" name="{$document/@name}" type="{$document/@type}" date="{$document/@date}" binder="{format-date($document/@date,'[M00]')}">
			{$document/@created}
			{$document/@changed}
			{$document/@user}
			{$document/Section}
			<TotalAmount>{$document/TotalAmount/@value}</TotalAmount>
			<Tasks>
			{
				for $task in $document/Tasks/Task[@type=('invoice_in','invoice_in_storno')]			
				return
					if (contains($document/@name,'PeriodicPayment')) then
						for $accounting in $task/Accountings/Accounting
						return
							<PeriodicPayment type="{$task/../../@type}" id="ACC{util:uuid()}" date="{$document/@date}" created="{$document/@created}" isMaster="true">
								{$document/@changed}
								{$document/@user}
								{if ($task/@type="invoice_in_storno") then attribute {"isStorno"} {'true'} else attribute {"isStorno"} {'false'} }
								<Notes>{$task/Notes/text()}</Notes>
								{$task/Files}
								<Bookings>
									<Booking date="{$accounting/@date}" quality="{$accounting/@quality}" amountValue="{$accounting/Amount/@value}" amountUnit="{$accounting/Amount/@unit}"
										credit="{$accounting/From/@kto}" debit="{$accounting/To/@kto}" taxKey="{$accounting/Tax/@key}" taxAmount="0" refID="{$accounting/RefID}" description="{$accounting/Description}"/>
								</Bookings>
								<Amount/>
								<Owner>{$document/Owner/@kto/data()}</Owner>
								{$document/RefID}
								{$document/TransactionID}
								{$document/Description}
							</PeriodicPayment>
					else
					(
					<InvoiceTask type="{$document/@type}" id="ACC{util:uuid()}" date="{$document/@date}" created="{$document/@created}" isMaster="true">
						{$document/@changed}
						{$document/@user}
						{if ($task/@type="invoice_in_storno") then attribute {"isStorno"} {'true'} else attribute {"isStorno"} {'false'} }
						<Notes>{$task/Notes/text()}</Notes>
						{$task/Files}
						<Bookings/>
						<Amount/>
						<Owner>{$document/Owner/@kto/data()}</Owner>
						{$document/RefID}
						{$document/TransactionID}
						{$document/Description}
					</InvoiceTask>
					,
					for $accounting in $task/Accountings/Accounting
						return
						<CommodityTask type="{$accounting/../../@type}" id="{$accounting/@id}" date="{$accounting/@date}" created="{$accounting/@created}" isMaster="false">
							{$document/@changed}
							{$document/@user}
							{if ($accounting/@type="invoice_in_storno") then attribute {"isStorno"} {'true'} else attribute {"isStorno"} {'false'} }
							<Notes>{$task/Notes/text()}</Notes>
							<Files/>
							<Bookings>
								<Booking date="{$accounting/@date}" quality="{$accounting/@quality}" amountValue="{$accounting/Amount/@value}" amountUnit="{$accounting/Amount/@unit}"
									credit="{$accounting/From/@kto}" debit="{$accounting/To/@kto}" taxKey="{$accounting/Tax/@key}" taxAmount="0" refID="{$accounting/RefID}" description="{$accounting/Description}"/>
							</Bookings>
							<Amount value="{if ($accounting/@type="invoice_in_storno") then $accounting/Amount/@value else $accounting/Amount/@value * -1.0}" unit="{$accounting/Amount/@unit}"/>
							{$document/Tax}
							<Other>{$accounting/From/@kto/data()}</Other>
							<Description>{$accounting/Description/text()}</Description>
						</CommodityTask>
					)
			}
			{
				for $task in $document/Tasks/Task[not(@type=('invoice_in','invoice_in_storno'))]
				return
					if ($task/@type='payment_bank') then
						for $accounting in $task/Accountings/Accounting
						return
						<PaymentTask type="{$accounting/../../@type}" id="{$accounting/@id}" date="{$accounting/@date}" created="{$accounting/@created}" isMaster="true">
							{$document/@changed}
							{$document/@user}
							{if ($accounting/@type="invoice_in_storno") then attribute {"isStorno"} {'true'} else attribute {"isStorno"} {'false'} }
							<Notes>{$task/Notes/text()}</Notes>
							{$task/Files}
							<Bookings>
								<Booking date="{$accounting/@date}" quality="{$accounting/@quality}" amountValue="{$accounting/Amount/@value}" amountUnit="{$accounting/Amount/@unit}"
									credit="{$accounting/From/@kto}" debit="{$accounting/To/@kto}" taxKey="1" taxAmount="0" refID="{$accounting/RefID}" description="{$accounting/Description}"/>
							</Bookings>
							<Amount value="{if ($accounting/@type="invoice_in_storno") then $accounting/Amount/@value else $accounting/Amount/@value * -1.0}" unit="{$accounting/Amount/@unit}"/>
							<RefID>{$accounting/RefID/text()}</RefID>
							<Description>{$accounting/Description/text()}</Description>
							<Trigger/>
						</PaymentTask>
					else if ($task/@type='transfer-voucher') then
						for $accounting in $task/Accountings/Accounting
						return
						<TransferVoucher type="{$accounting/../../@type}" id="{$accounting/@id}" date="{$accounting/@date}" created="{$accounting/@created}" isMaster="true">
							{$accounting/@changed}
							{$accounting/@user}
							{if ($accounting/@type="invoice_in_storno") then attribute {"isStorno"} {'true'} else attribute {"isStorno"} {'false'} }
							<Notes>{$task/Notes/text()}</Notes>
							{$task/Files}
							<Bookings>
								<Booking date="" quality="{$accounting/@quality}" amountValue="{$accounting/Amount/@value}" amountUnit="{$accounting/Amount/@unit}"
									credit="{$accounting/From/@kto}" debit="{$accounting/To/@kto}" taxKey="1" taxAmount="0" refID="{$accounting/RefID}" description="{$accounting/Description}"/>
							</Bookings>
							<Amount value="{if ($accounting/@type="invoice_in_storno") then $accounting/Amount/@value else $accounting/Amount/@value * -1.0}" unit="{$accounting/Amount/@unit}"/>
							<RefID>{$accounting/RefID/text()}</RefID>
							<Description>{$accounting/Description/text()}</Description>
						</TransferVoucher>
					else
						<error type="{$task/@type}"/>
			}
			</Tasks>
			{$document/Notes}
		</Process>
};

declare function local:upgradeSettlement($document) {

	<Process id="{$document/@id}" name="{$document/@name}" type="{$document/@type}" date="{$document/@date}" binder="{format-date($document/@date,'[M00]')}">
		{$document/@created}
		{$document/@changed}
		{$document/@user}
		{$document/Section}
		<TotalAmount>{$document/TotalAmount/@value}</TotalAmount>		
		<Tasks>
		{
			let $accounting := $document/Tasks/Task[@type='account-settlement']/Accountings/Accounting
			return
			<BankAccountBalancingTask id="{$accounting/@id}" type="bank-balancing"  date="{$accounting/@date}" created="{$accounting/@created}" isMaster="true">
				{$accounting/@changed}
				{$document/@user}
				<Notes>{$document/Notes/text()}</Notes>
				<Files>{$accounting/../Files/File}</Files>
				<Bookings>
					<Booking date="{$accounting/@date}" quality="{$accounting/@quality}" amountValue="{$accounting/Amount/@value}" amountUnit="{$accounting/Amount/@unit}"
								credit="{$accounting/From/@kto}" debit="{$accounting/To/@kto}" taxKey="1" taxAmount="0" refID="{$accounting/RefID}" description="{$accounting/Description}"/>
				</Bookings>
				<Amount>{$document/TotalAmount/@value}</Amount>
				<Owner>{$document/Owner/@kto/data()}</Owner>
				<Other>{$document/Other/@kto/data()}</Other>
				<TriggerDate/>
				<Description>{$document/Description/text()}</Description>
			</BankAccountBalancingTask>
		}
		{
			let $accounting := $document/Tasks/Task[@type='payment_bank']/Accountings/Accounting
			return
				if ($accounting) then
					<PaymentTask id="{$accounting/@id}" type="payment_bank" date="{$accounting/@date}" created="{$accounting/@created}" isMaster="true">
						{$document/@changed}
						{$document/@user}
						{if ($accounting/@type="invoice_in_storno") then attribute {"isStorno"} {'true'} else attribute {"isStorno"} {'false'} }
						<Notes>{$accounting/../../Notes/text()}</Notes>
						<Files>{$accounting/../../Files/File}</Files>
						<Bookings>
							<Booking date="{$accounting/@date}" quality="{$accounting/@quality}" amountValue="{$accounting/Amount/@value}" amountUnit="{$accounting/Amount/@unit}"
								credit="{$accounting/From/@kto}" debit="{$accounting/To/@kto}" taxKey="1" taxAmount="0" refID="{$accounting/RefID}" description="{$accounting/Description}"/>
						</Bookings>
						<Amount value="{if ($accounting/@type="invoice_in_storno") then $accounting/Amount/@value else $accounting/Amount/@value * -1.0}" unit="{$accounting/Amount/@unit}"/>
						<RefID>{$accounting/RefID/text()}</RefID>
						<Description>{$accounting/Description/text()}</Description>
						<Trigger/>
					</PaymentTask>
				else
					()
		}
		</Tasks>
		<Notes>{$document/Notes/text()}</Notes>
	</Process>
};

declare function local:upgradeNote($document) {

	<Process id="{$document/@id}" name="{$document/@name}" type="{$document/@type}" date="{$document/@date}" binder="{format-date($document/@date,'[M00]')}">
		{$document/@created}
		{$document/@changed}
		{$document/@user}
		{$document/Section}
		<TotalAmount value="0.0"/>
		<Tasks>
		{
			let $accounting := $document/Tasks/Task[@type='account-settlement']/Accountings/Accounting
			return
			<SimpleTask id="ACC{util:uuid()}" type="note"  date="{$document/@date}" created="{$document/@created}" isMaster="true">
				{$document/@changed}
				{$document/@user}
				<Notes>{$document/Description/text()}</Notes>
				<Files>{$document/Tasks/Task/Files/File}</Files>
				<Bookings/>
				<Owner>{$document/Owner/@kto/data()}</Owner>
				<RefID>{if ($document/RefID) then $document/RefID/text() else '#'}</RefID>				
				<Description>{$document/Notes/text()}</Description>
			</SimpleTask>
		}
		</Tasks>
		<Notes>{$document/Notes/text()}</Notes>
	</Process>
};

let $data-collection := "/db/apps/docman/data/XXX"
(: let $accounts := doc($data-collection||'/accounts.dm.xml')/Accounts/Account :)
return
<Documents>
{
	for $collection in local:list-collections($data-collection)
	where matches($collection,'/(01|02|03|04|05|06|07|08|09|10|11|12)$')
	return
		for $file in xmldb:get-child-resources($collection) 
		where  matches($file, '.dm.xml$')
		let $document := doc($collection||'/'||$file)/Document
		(: where $document[@type!=('invoice_in','invoice_in_storno')] :)
		return
			<File path="{$collection}" name="{$file}" type="{$document/@type}">
			{
				if ($document/@type = ('invoice_in','invoice_in_storno')) then
					xmldb:store($collection,$file,local:upgradeInvoice($document))
				else if ($document/@type = 'account-settlement') then
					xmldb:store($collection,$file,local:upgradeSettlement($document))
				else if ($document/@type = 'note') then
					xmldb:store($collection,$file,local:upgradeNote($document))
				else
					<error type="{$document/@type}"/>
			}
			</File>
}
</Documents>


(:
		<Document name="$document/@name">
		local:upgradeDocument($document)
		</Document>

 			for $item in $document/Tasks/Task[@type=('invoice_in')]/Accountings/Accounting
			return
				if ($document/Tax/@key='undefined') then 
					<undefined/>
				else if ($document/Tax/@type='GOODS') then
					<AccountingGoods id="{$item/@id}" type="{$item/../../@type}">
						{$item/Tax}
					</AccountingGoods>
				else if ($document/Tax/@type=('SERVICE','VIRTUAL')) then
					<AccountingVirtual id="{$item/@id}" type="{$item/../../@type}">
						{$item/Tax}
					</AccountingVirtual>
				else
					<error/>
:)
(: count(collection($data-collection)//Accountings/Accounting[position() le $pos]/ValueDate[text()=$item/ValueDate/text()]) :)
(: update delete $document/xyz :)
(: update insert attribute oid {$accounting/@id/data()} into $accounting :)
(: update value $item with replace($item, '/binders/2019/', '/2019/binders/') :)
(: update value $item with $item/@id/data() :)
(: update insert <PeriodicPayments/> following $account/ProcessTemplates :)

