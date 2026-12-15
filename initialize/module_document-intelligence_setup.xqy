xquery version "3.1";

(:
	Document Intelligence Setup — Export, Marker, Scheduler, setuid.
	REST: /api/(xml|json)/setup/document-intelligence
:)

module namespace di-setup = "http://bintellix.com/docman/document-intelligence-setup";

declare namespace file = "http://exist-db.org/xquery/file";

import module namespace scheduler = "http://exist-db.org/xquery/scheduler";
import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";
import module namespace process = "http://exist-db.org/xquery/process";

declare function di-setup:root() as xs:string {
	"/db/apps/docman"
};

declare function di-setup:export-file($uri as xs:string, $path as xs:string) as element() {
	try {
		if (util:binary-doc-available($uri)) then
			let $write := file:serialize-binary(util:binary-doc($uri), $path)
			return <file path="{$path}"/>
		else
			let $write := file:serialize(doc($uri), $path, ())
			return <file path="{$path}"/>
	} catch * {
		<error path="{$path}">{$err:description}</error>
	}
};

declare function di-setup:export-sources($root as xs:string, $dest as xs:string) as element()* {
	let $names := (
		"install-linux.sh",
		"pyproject.toml",
		"requirements.txt",
		"docman_intelligence/__init__.py",
		"docman_intelligence/__main__.py",
		"docman_intelligence/assign.py",
		"docman_intelligence/cli.py",
		"docman_intelligence/pdf.py",
		"docman_intelligence/train.py",
		"docman_intelligence/vocab.py",
		"docman_intelligence/vocab.xml",
		"docman_intelligence/xmlout.py",
		"docman_intelligence/zugferd.py"
	)
	let $mkdir := (
		file:mkdirs($dest),
		file:mkdirs($dest || "/docman_intelligence")
	)
	for $name in $names
	let $uri := $root || "/intelligence/" || $name
	return
		if (util:binary-doc-available($uri) or doc-available($uri)) then
			di-setup:export-file($uri, $dest || "/" || $name)
		else
			<error path="{$dest || '/' || $name}">Quelle fehlt in der Datenbank: {$uri}</error>
};

declare function di-setup:command($root as xs:string) as xs:string {
	let $config := $root || "/data/document-intelligence.xml"
	return
		if (doc-available($config) and string(doc($config)/DocumentIntelligence/@command) != "") then
			string(doc($config)/DocumentIntelligence/@command)
		else
			"/opt/docman-intelligence/.venv/bin/docman-intelligence"
};

declare function di-setup:command-present($command as xs:string) as xs:boolean {
	try { file:exists($command) } catch * { false() }
};

declare function di-setup:permission($uri as xs:string) as element() {
	try {
		let $p := sm:get-permissions(xs:anyURI($uri))/sm:permission
		return <Permission path="{$uri}" owner="{$p/@owner}" mode="{$p/@mode}"/>
	} catch * {
		<Permission path="{$uri}" error="{$err:description}"/>
	}
};

declare function di-setup:job-scheduled() as xs:boolean {
	try {
		exists(scheduler:get-scheduled-jobs()//*:job[contains(lower-case(string-join((string(.), //@*), " ")), "docman-intelligence")])
	} catch * {
		false()
	}
};

declare function di-setup:apply-setuid($root as xs:string) as element()* {
	let $job-uri := $root || "/modules/functions/document_intelligence_process.xqy"
	let $check-uri := $root || "/modules/functions/document_intelligence_check.xqy"
	let $reset-uri := $root || "/modules/functions/document_intelligence_reset.xqy"
	let $queue-uri := $root || "/modules/functions/document_intelligence_queue.xqy"
	let $restart-uri := $root || "/modules/functions/document_intelligence_restart.xqy"
	let $mod-uri := $root || "/modules/module_document-intelligence.xqm"
	let $functions-col := $root || "/modules/functions"
	let $setup-uri := $root || "/initialize/module_document-intelligence_setup.xqy"
	return
		try {
			let $_ := (
				sm:chmod(xs:anyURI($functions-col), "rwxr-xr-x"),
				for $uri in (
					xs:anyURI($mod-uri),
					xs:anyURI($job-uri),
					xs:anyURI($check-uri),
					xs:anyURI($reset-uri),
					xs:anyURI($queue-uri),
					xs:anyURI($restart-uri),
					xs:anyURI($setup-uri)
				)
				return (
					sm:chown($uri, "admin"),
					sm:chmod($uri, "rwsr-xr-x")
				)
			)
			return ()
		} catch * {
			<error>setuid nicht gesetzt: {$err:description}</error>
		}
};

declare function di-setup:schedule-start($root as xs:string) as xs:boolean {
	let $job-uri := $root || "/modules/functions/document_intelligence_process.xqy"
	return
		try {
			let $drop := scheduler:delete-scheduled-job("docman-intelligence")
			return scheduler:schedule-xquery-periodic-job(
				$job-uri,
				60000,
				"docman-intelligence",
				<parameters/>,
				2000,
				-1,
				false()
			)
		} catch * {
			false()
		}
};

declare function di-setup:schedule-stop() as xs:boolean {
	try {
		scheduler:delete-scheduled-job("docman-intelligence")
	} catch * {
		true()
	}
};

declare function di-setup:status($root as xs:string) as element(DocumentIntelligenceSetup) {
	let $home := $root || "/data"
	let $config := $home || "/document-intelligence.xml"
	let $command := di-setup:command($root)
	let $present := di-setup:command-present($command)
	let $installed :=
		doc-available($config)
		and string(doc($config)/DocumentIntelligence/@installed) = "true"
	let $scheduled := di-setup:job-scheduled()
	let $probe :=
		try {
			let $run := process:execute(($command, "--version"), <options/>)
			return
				<Probe
					who="{di:who()}"
					queued="{count(di:queue($home))}"
					exit="{string($run/@exitCode)}"
					out="{substring(normalize-space(string-join(($run/stdout/line, $run/stderr/line), ' ')), 1, 200)}"/>
		} catch * {
			<Probe who="{di:who()}" queued="{count(di:queue($home))}" error="{substring($err:description, 1, 300)}"/>
		}
	let $version := normalize-space(string(($probe/@out, "")[1]))
	return
		<DocumentIntelligenceSetup
			installed="{$installed}"
			scheduled="{$scheduled}"
			command="{$command}"
			command-present="{$present}"
			version="{$version}">
			{$probe}
			{di-setup:permission($root || "/modules/functions/document_intelligence_process.xqy")}
			{di-setup:permission($root || "/modules/module_document-intelligence.xqm")}
		</DocumentIntelligenceSetup>
};

declare function di-setup:install($root as xs:string) as element(result) {
	let $home := $root || "/data"
	let $export := "/tmp/docman-intelligence"
	let $files := di-setup:export-sources($root, $export)
	let $script := exists($files[self::file][@path = $export || "/install-linux.sh"])
	let $command := di-setup:command($root)
	let $present := di-setup:command-present($command)
	let $rights := di-setup:apply-setuid($root)
	let $job :=
		if (not($script)) then false()
		else di-setup:schedule-start($root)
	let $marker :=
		try {
			if (not($job)) then
				<marker ok="false"/>
			else
				let $path := xmldb:store(
					$home,
					"document-intelligence.xml",
					<DocumentIntelligence command="{$command}" installed="true" installed-at="{current-dateTime()}"/>
				)
				return <marker ok="true" path="{$path}"/>
		} catch * {
			<marker ok="false">{$err:description}</marker>
		}
	let $probe := di-setup:status($root)/Probe
	let $right-errors := $rights[self::error]
	let $root-cmd := "sudo sh " || $export || "/install-linux.sh"
	let $version := normalize-space(string(($probe/@out, "")[1]))
	let $version-ok := contains($version, "0.1.7") or contains($version, "0.1.8")
	let $hint :=
		if (not($script)) then
			"Die Quellen fehlen unter /db/apps/docman/intelligence."
		else if (exists($right-errors)) then
			string($right-errors[1]) || " Anschließend als root: " || $root-cmd
		else if (not($job)) then
			"Der Hintergrundjob konnte nicht eingetragen werden. Quellen liegen unter " || $export || ". Als root: " || $root-cmd
		else if (exists($probe/@error)) then
			"Job eingetragen, aber process:execute schlug fehl: " || string($probe/@error) || " Als root trotzdem: " || $root-cmd
		else if (not($version-ok)) then
			'Programm-Version ist "' || $version || '" (nötig 0.1.7+). Als root ausführen: ' || $root-cmd
		else
			"Job läuft. Bei Code-Änderungen erneut: " || $root-cmd
	return
		<result>
			<Export path="{$export}" files="{count($files[self::file])}"/>
			<Command path="{$command}" present="{$present}" version="{$version}" version-ok="{$version-ok}"/>
			<Job scheduled="{$job}"/>
			<Installed>{exists($marker[@ok = "true"])}</Installed>
			{
				if ($script) then
					<RootInstall required="{not($version-ok) or exists($probe/@error) or not($present)}">
						{$root-cmd}
					</RootInstall>
				else ()
			}
			{$probe}
			{$marker}
			<Hint>{$hint}</Hint>
			{$files[self::error]}
			{$right-errors}
		</result>
};

declare function di-setup:uninstall($root as xs:string) as element(result) {
	let $home := $root || "/data"
	let $stop := di-setup:schedule-stop()
	let $removed :=
		try {
			if (doc-available($home || "/document-intelligence.xml")) then
				xmldb:remove($home, "document-intelligence.xml")
			else ()
		} catch * {
			<error>{$err:description}</error>
		}
	return
		<result>
			<Job stopped="{$stop}"/>
			<Marker removed="{empty($removed[self::error])}"/>
			{$removed[self::error]}
		</result>
};
