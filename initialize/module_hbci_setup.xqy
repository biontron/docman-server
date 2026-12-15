xquery version "3.1";

(:
	FinTS/HBCI module setup — install newest hbci4java-*.xar from initialize/.
	REST: /api/(xml|json)/setup/hbci/module
:)

module namespace hbci-setup = "http://bintellix.com/docman/hbci-setup";

declare namespace file = "http://exist-db.org/xquery/file";
declare namespace expath = "http://expath.org/ns/pkg";

declare variable $hbci-setup:pkg as xs:string := "http://exist-db.org/library/hbci4java";
declare variable $hbci-setup:col as xs:string := "/db/apps/docman/initialize";

(: SemVer-ish sort key from hbci4java-1.2.3.xar. Nicht numerische Namen werfen nicht. :)
declare function hbci-setup:version-key($name as xs:string) as xs:string {
	let $raw := replace($name, "^hbci4java-(.+)\.xar$", "$1")
	let $parts := tokenize($raw, "[^0-9]+")[normalize-space(.) castable as xs:integer]
	return string-join(
		for $p in $parts
		return format-number(xs:integer($p), "00000"),
		"."
	)
};

declare function hbci-setup:latest-xar() as xs:string? {
	try {
		if (not(xmldb:collection-available($hbci-setup:col))) then
			()
		else
			(
				for $name in xmldb:get-child-resources($hbci-setup:col)
				where matches($name, "^hbci4java-.+\.xar$")
				order by hbci-setup:version-key($name) descending
				return $name
			)[1]
	} catch * {
		()
	}
};

declare function hbci-setup:package-name($pkg as element()) as xs:string {
	normalize-space(string((
		$pkg/@name,
		$pkg/@url,
		$pkg/*[local-name() = "name"],
		$pkg/*[local-name() = "target"]
	)[1]))
};

(: Kopie im Speicher. repo:list()-Knoten darf RESTXQ nicht roh serialisieren. :)
declare function hbci-setup:installed() as element()* {
	try {
		let $listed := repo:list()
		let $nodes := if ($listed instance of element(packages) or exists($listed/element())) then $listed/element() else $listed[self::element()]
		for $pkg in $nodes
		let $name := hbci-setup:package-name($pkg)
		where $name = $hbci-setup:pkg
		return
			<package
				name="{$name}"
				version="{normalize-space(string(($pkg/@version, $pkg/*[local-name() = 'version'])[1]))}"/>
	} catch * {
		()
	}
};

declare function hbci-setup:status() as element(HbciModule) {
	try {
		let $xar := hbci-setup:latest-xar()
		let $inst := hbci-setup:installed()
		let $ok := exists($inst)
		return
			<HbciModule
				package="{$hbci-setup:pkg}"
				installed="{$ok}"
				latest-xar="{($xar, '')[1]}"
				xar-path="{if ($xar) then $hbci-setup:col || '/' || $xar else ''}">
				{$inst}
			</HbciModule>
	} catch * {
		<HbciModule package="{$hbci-setup:pkg}" installed="false" latest-xar="" xar-path="" error="{substring($err:description, 1, 300)}"/>
	}
};

declare function hbci-setup:reset-passports() as element()* {
	(
		for $file in file:directory-list("/tmp/", "passport*.dat")//file:file
		return
			<file name="{$file/@name}" area="tmp">{file:delete("/tmp/" || $file/@name)}</file>
		,
		let $home := system:get-exist-home() || "/docman-passports"
		return
			if (file:exists($home)) then
				for $file in file:directory-list($home, "passport*.dat")//file:file
				return
					<file name="{$file/@name}" area="docman-passports">{file:delete($home || "/" || $file/@name)}</file>
			else
				()
	)
};

declare function hbci-setup:uninstall() as element(result) {
	let $inst := hbci-setup:installed()
	let $steps :=
		if ($inst[@name = $hbci-setup:pkg]) then
			<uninstall>
				<undeploy>{try { repo:undeploy($hbci-setup:pkg) } catch * { $err:description }}</undeploy>
				<remove>{try { repo:remove($hbci-setup:pkg) } catch * { $err:description }}</remove>
			</uninstall>
		else
			<not-installed>{$hbci-setup:pkg}</not-installed>
	return
		<result>{hbci-setup:status()}{$steps}</result>
};

declare function hbci-setup:install($reset-passports as xs:boolean) as element(result) {
	let $xar := hbci-setup:latest-xar()
	let $passports :=
		if ($reset-passports) then
			<passport reset="true">{hbci-setup:reset-passports()}</passport>
		else
			<passport reset="false"><skipped reason="Passports are kept. Use resetPassports=true to delete."/></passport>
	return
		if (empty($xar)) then
			<result>
				{$passports}
				<error>Keine hbci4java-*.xar unter {$hbci-setup:col}</error>
				{hbci-setup:status()}
			</result>
		else
			let $inst := hbci-setup:installed()
			let $remove :=
				if ($inst[@name = $hbci-setup:pkg]) then
					<uninstall>
						<undeploy>{try { repo:undeploy($hbci-setup:pkg) } catch * { $err:description }}</undeploy>
						<remove>{try { repo:remove($hbci-setup:pkg) } catch * { $err:description }}</remove>
					</uninstall>
				else
					<not-installed>{$hbci-setup:pkg}</not-installed>
			let $path := $hbci-setup:col || "/" || $xar
			let $install :=
				try {
					<install xar="{$xar}">{repo:install-and-deploy-from-db($path)}</install>
				} catch * {
					<install xar="{$xar}" error="{$err:description}"/>
				}
			return
				<result>
					{$passports}
					<hbci4java>{$remove}{$install}</hbci4java>
					{hbci-setup:status()}
				</result>
};
