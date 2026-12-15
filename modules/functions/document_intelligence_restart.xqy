xquery version "3.1";

(:
Startet den Document-Intelligence-Job neu.
Aufruf aus REST …/document-intelligence/restart per util:eval, damit setuid gilt.
:)

import module namespace di = "http://bintellix.com/docman/document-intelligence" at "/db/apps/docman/modules/module_document-intelligence.xqm";

<restart woken="{di:reschedule()}"/>
